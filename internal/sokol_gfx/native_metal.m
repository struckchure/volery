// Native-API escape hatch, Metal side (Phase 14 T14a). Bevy reaches the
// backend through wgpu's `as_hal`; we reach it through sokol's native
// getters (sg_mtl_*) without patching sokol (D14).
//
// Ordering: sokol enqueues its frame command buffer at the frame's first
// pass (_sg_mtl_acquire_cmd_buffer). A command buffer submitted here before
// that runs before the frame; one submitted after it runs after the whole
// frame. Work inside a sokol pass uses sokol's open encoder and must end
// with sg_reset_state_cache().
//
// Objects handed to V (libraries, pipelines, buffers, counter buffers) are
// retained with CFBridgingRetain and released by volery_native_release.
#import <Metal/Metal.h>
#include <string.h>
#include <stdlib.h>

enum {
    VOLERY_NATIVE_TIMESTAMPS = 1,
    VOLERY_NATIVE_RAY_QUERY = 2,
    VOLERY_NATIVE_MESH_SHADER = 4,
    VOLERY_NATIVE_ATOMIC64 = 8,
    VOLERY_NATIVE_ARGUMENT_BUFFERS = 16,
};

// Timer start marks are enqueued before sokol's frame but committed after
// it (see volery_timer_mark). Anything that waits for the GPU mid-frame
// commits them first, or the wait would block on the uncommitted marker.
static NSMutableArray<id<MTLCommandBuffer>>* volery_held_;

void volery_timer_flush_held(void) {
    for (id<MTLCommandBuffer> c in volery_held_) {
        [c commit];
    }
    [volery_held_ removeAllObjects];
}

static id<MTLDevice> volery_native_dev(void) {
    return (__bridge id<MTLDevice>)sg_mtl_device();
}

static char* volery_native_strdup(NSString* s) {
    const char* u = s != nil ? [s UTF8String] : "";
    size_t n = strlen(u);
    char* p = (char*)malloc(n + 1);
    memcpy(p, u, n + 1);
    return p;
}

static id<MTLCounterSet> volery_native_timestamp_set(id<MTLDevice> dev) {
    for (id<MTLCounterSet> s in dev.counterSets) {
        if ([s.name isEqualToString:MTLCommonCounterSetTimestamp]) {
            return s;
        }
    }
    return nil;
}

// volery_native_features probes the device; 0 before sg_setup.
int volery_native_features(void) {
    id<MTLDevice> dev = volery_native_dev();
    if (dev == nil) {
        return 0;
    }
    int f = 0;
    if (volery_native_timestamp_set(dev) != nil &&
        [dev supportsCounterSampling:MTLCounterSamplingPointAtStageBoundary]) {
        f |= VOLERY_NATIVE_TIMESTAMPS;
    }
    if (dev.supportsRaytracing) {
        f |= VOLERY_NATIVE_RAY_QUERY;
    }
    if ([dev supportsFamily:MTLGPUFamilyMetal3]) {
        f |= VOLERY_NATIVE_MESH_SHADER;
    }
    // 64-bit atomic min/max on buffers (Bevy's meshlet raster needs them).
    if ([dev supportsFamily:MTLGPUFamilyApple9]) {
        f |= VOLERY_NATIVE_ATOMIC64;
    }
    if (dev.argumentBuffersSupport == MTLArgumentBuffersTier2) {
        f |= VOLERY_NATIVE_ARGUMENT_BUFFERS;
    }
    return f;
}

typedef void (*volery_native_cmd_fn)(void* cmd, void* user);

// volery_native_submit runs `f` on a new command buffer on sokol's queue
// and commits it; with `wait`, blocks until the GPU is done. Returns false
// when there is no queue or the buffer failed.
bool volery_native_submit(volery_native_cmd_fn f, void* user, bool wait) {
    id<MTLCommandQueue> queue = (__bridge id<MTLCommandQueue>)sg_mtl_command_queue();
    if (queue == nil) {
        return false;
    }
    if (wait) {
        volery_timer_flush_held();
    }
    id<MTLCommandBuffer> cmd = [queue commandBuffer];
    f((__bridge void*)cmd, user);
    [cmd commit];
    if (wait) {
        [cmd waitUntilCompleted];
        return cmd.status == MTLCommandBufferStatusCompleted;
    }
    return true;
}

const void* volery_native_buffer(sg_buffer buf) {
    sg_mtl_buffer_info i = sg_mtl_query_buffer_info(buf);
    return i.buf[i.active_slot];
}

const void* volery_native_image(sg_image img) {
    sg_mtl_image_info i = sg_mtl_query_image_info(img);
    return i.tex[i.active_slot];
}

void volery_native_release(void* obj) {
    if (obj != NULL) {
        CFBridgingRelease(obj);
    }
}

// volery_native_library compiles MSL source; on failure returns NULL and
// sets *err (free with free()).
void* volery_native_library(const char* msl, char** err) {
    MTLCompileOptions* o = [[MTLCompileOptions alloc] init];
    o.languageVersion = MTLLanguageVersion3_1;
    NSError* e = nil;
    id<MTLLibrary> lib = [volery_native_dev() newLibraryWithSource:[NSString stringWithUTF8String:msl]
                                                           options:o error:&e];
    if (lib == nil) {
        *err = volery_native_strdup(e.localizedDescription);
        return NULL;
    }
    return (void*)CFBridgingRetain(lib);
}

void* volery_native_compute_pipeline(void* lib, const char* entry, char** err) {
    id<MTLLibrary> l = (__bridge id<MTLLibrary>)lib;
    id<MTLFunction> fn = [l newFunctionWithName:[NSString stringWithUTF8String:entry]];
    if (fn == nil) {
        *err = volery_native_strdup([NSString stringWithFormat:@"no function `%s` in the library", entry]);
        return NULL;
    }
    NSError* e = nil;
    id<MTLComputePipelineState> p = [volery_native_dev() newComputePipelineStateWithFunction:fn error:&e];
    if (p == nil) {
        *err = volery_native_strdup(e.localizedDescription);
        return NULL;
    }
    return (void*)CFBridgingRetain(p);
}

// volery_native_new_buffer makes a shared (CPU-visible) buffer, filled from
// `data` when not NULL.
void* volery_native_new_buffer(size_t size, const void* data) {
    id<MTLBuffer> b = data != NULL
        ? [volery_native_dev() newBufferWithBytes:data length:size options:MTLResourceStorageModeShared]
        : [volery_native_dev() newBufferWithLength:size options:MTLResourceStorageModeShared];
    return b != nil ? (void*)CFBridgingRetain(b) : NULL;
}

void* volery_native_buffer_contents(void* buf) {
    return [(__bridge id<MTLBuffer>)buf contents];
}

// volery_native_dispatch encodes one compute dispatch on `cmd` (a command
// buffer from volery_native_submit) with `buffers[i]` at buffer index i.
void volery_native_dispatch(void* cmd, void* pipeline, void** buffers, int n, int gx, int gy, int gz,
                            int tx, int ty, int tz) {
    id<MTLCommandBuffer> c = (__bridge id<MTLCommandBuffer>)cmd;
    id<MTLComputeCommandEncoder> enc = [c computeCommandEncoder];
    [enc setComputePipelineState:(__bridge id<MTLComputePipelineState>)pipeline];
    for (int i = 0; i < n; i++) {
        [enc setBuffer:(__bridge id<MTLBuffer>)buffers[i] offset:0 atIndex:(NSUInteger)i];
    }
    [enc dispatchThreadgroups:MTLSizeMake(gx, gy, gz) threadsPerThreadgroup:MTLSizeMake(tx, ty, tz)];
    [enc endEncoding];
}

// volery_native_copy_buffer encodes a blit of `size` bytes from `src` to `dst`.
void volery_native_copy_buffer(void* cmd, const void* src, void* dst, size_t size) {
    id<MTLCommandBuffer> c = (__bridge id<MTLCommandBuffer>)cmd;
    id<MTLBlitCommandEncoder> blit = [c blitCommandEncoder];
    [blit copyFromBuffer:(__bridge id<MTLBuffer>)src sourceOffset:0
                toBuffer:(__bridge id<MTLBuffer>)dst destinationOffset:0 size:size];
    [blit endEncoding];
}

// GPU timer (T14b). Apple GPUs sample counters only at stage boundaries,
// and sokol builds its own pass descriptors, so marks go in their own
// command buffers between sokol's: each is a one-word blit whose encoder
// start is sampled into the slot. Frame marks only (no spans inside sokol's
// frame); see volery_timer_spans.
//
// Metal overlaps command buffers that share no resources, so a mark would
// not wait for the frame before it (probed on the M4: 0.15 ms of marks
// around 9 ms of compute). A mark with `after` (an id<MTLTexture> or
// id<MTLBuffer> the preceding work wrote) copies a few bytes from it, and
// hazard tracking orders the mark after that work.
@interface VoleryGpuTimer : NSObject
@property (nonatomic, strong) id<MTLCounterSampleBuffer> samples;
@property (nonatomic, strong) id<MTLBuffer> scratch;
@property (nonatomic) MTLTimestamp cpu0;
@property (nonatomic) MTLTimestamp gpu0;
@end

@implementation VoleryGpuTimer
@end

static volatile int* volery_timer_ready_;
static int volery_timer_slots_;

void* volery_timer_create(int slots) {
    id<MTLDevice> dev = volery_native_dev();
    id<MTLCounterSet> set = dev != nil ? volery_native_timestamp_set(dev) : nil;
    if (set == nil || ![dev supportsCounterSampling:MTLCounterSamplingPointAtStageBoundary]) {
        return NULL;
    }
    MTLCounterSampleBufferDescriptor* d = [[MTLCounterSampleBufferDescriptor alloc] init];
    d.counterSet = set;
    d.storageMode = MTLStorageModeShared;
    d.sampleCount = (NSUInteger)slots;
    NSError* e = nil;
    VoleryGpuTimer* t = [[VoleryGpuTimer alloc] init];
    t.samples = [dev newCounterSampleBufferWithDescriptor:d error:&e];
    if (t.samples == nil) {
        return NULL;
    }
    t.scratch = [dev newBufferWithLength:16 options:MTLResourceStorageModePrivate];
    MTLTimestamp cpu = 0, gpu = 0;
    [dev sampleTimestamps:&cpu gpuTimestamp:&gpu];
    t.cpu0 = cpu;
    t.gpu0 = gpu;
    free((void*)volery_timer_ready_);
    volery_timer_ready_ = (volatile int*)calloc((size_t)slots, sizeof(int));
    volery_timer_slots_ = slots;
    return (void*)CFBridgingRetain(t);
}

void volery_timer_destroy(void* timer) {
    volery_timer_flush_held();
    if (timer != NULL) {
        CFBridgingRelease(timer);
    }
}

int volery_timer_spans(void) { return 0; }

// volery_timer_now is the GPU clock now, in volery_timer_read's nanoseconds.
uint64_t volery_timer_now(void* timer) {
    VoleryGpuTimer* t = (__bridge VoleryGpuTimer*)timer;
    MTLTimestamp cpu = 0, gpu = 0;
    [volery_native_dev() sampleTimestamps:&cpu gpuTimestamp:&gpu];
    double scale = gpu > t.gpu0 ? (double)(cpu - t.cpu0) / (double)(gpu - t.gpu0) : 1.0;
    return (uint64_t)((double)gpu * scale);
}
void volery_timer_frame_begin(void* timer, int frame) { (void)timer; (void)frame; }
void volery_timer_frame_end(void* timer, int frame) { (void)timer; (void)frame; }

// volery_timer_mark samples a timestamp into `slot` from its own command
// buffer. With `hold` the buffer is enqueued now but committed only by
// volery_timer_flush_held: the frame's start mark goes in the queue before
// sokol's frame and runs when the frame is committed, so the GPU time does
// not include the CPU time spent encoding the frame.
bool volery_timer_mark(void* timer, int slot, const void* after, bool hold) {
    VoleryGpuTimer* t = (__bridge VoleryGpuTimer*)timer;
    id<MTLCommandQueue> queue = (__bridge id<MTLCommandQueue>)sg_mtl_command_queue();
    if (queue == nil || slot < 0 || slot >= volery_timer_slots_) {
        return false;
    }
    volery_timer_ready_[slot] = 0;
    MTLBlitPassDescriptor* pd = [MTLBlitPassDescriptor blitPassDescriptor];
    pd.sampleBufferAttachments[0].sampleBuffer = t.samples;
    pd.sampleBufferAttachments[0].startOfEncoderSampleIndex = (NSUInteger)slot;
    pd.sampleBufferAttachments[0].endOfEncoderSampleIndex = MTLCounterDontSample;
    id<MTLCommandBuffer> cmd = [queue commandBuffer];
    id<MTLBlitCommandEncoder> blit = [cmd blitCommandEncoderWithDescriptor:pd];
    id dep = (__bridge id)after;
    if (dep != nil && [dep conformsToProtocol:@protocol(MTLBuffer)]) {
        [blit copyFromBuffer:(id<MTLBuffer>)dep sourceOffset:0 toBuffer:t.scratch destinationOffset:0 size:4];
    } else if (dep != nil && [dep conformsToProtocol:@protocol(MTLTexture)]) {
        id<MTLTexture> tex = (id<MTLTexture>)dep;
        MTLBlitOption opt = MTLBlitOptionNone;
        if (tex.pixelFormat == MTLPixelFormatDepth32Float_Stencil8) {
            opt = MTLBlitOptionDepthFromDepthStencil;
        }
        [blit copyFromTexture:tex sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0)
                   sourceSize:MTLSizeMake(1, 1, 1) toBuffer:t.scratch destinationOffset:0
          destinationBytesPerRow:4 destinationBytesPerImage:4 options:opt];
    } else {
        [blit fillBuffer:t.scratch range:NSMakeRange(0, 4) value:0];
    }
    [blit endEncoding];
    volatile int* ready = volery_timer_ready_;
    [cmd addCompletedHandler:^(id<MTLCommandBuffer> c) {
        ready[slot] = c.status == MTLCommandBufferStatusCompleted ? 1 : -1;
    }];
    if (hold) {
        if (volery_held_ == nil) {
            volery_held_ = [NSMutableArray array];
        }
        [cmd enqueue];
        [volery_held_ addObject:cmd];
    } else {
        [cmd commit];
    }
    return true;
}

// volery_timer_read: 1 with *ns set (nanoseconds, any origin), 0 while
// the mark is pending, -1 if it failed.
int volery_timer_read(void* timer, int slot, int frame, uint64_t* ns) {
    (void)frame;
    VoleryGpuTimer* t = (__bridge VoleryGpuTimer*)timer;
    if (slot < 0 || slot >= volery_timer_slots_) {
        return -1;
    }
    int r = volery_timer_ready_[slot];
    if (r <= 0) {
        return r;
    }
    NSData* data = [t.samples resolveCounterRange:NSMakeRange((NSUInteger)slot, 1)];
    if (data == nil || data.length < sizeof(MTLCounterResultTimestamp)) {
        return -1;
    }
    uint64_t ticks = ((const MTLCounterResultTimestamp*)data.bytes)[0].timestamp;
    if (ticks == MTLCounterErrorValue || ticks == 0) {
        return -1;
    }
    // GPU ticks to CPU nanoseconds, calibrated between creation and now.
    MTLTimestamp cpu = 0, gpu = 0;
    [volery_native_dev() sampleTimestamps:&cpu gpuTimestamp:&gpu];
    double scale = gpu > t.gpu0 ? (double)(cpu - t.cpu0) / (double)(gpu - t.gpu0) : 1.0;
    *ns = (uint64_t)((double)ticks * scale);
    return 1;
}

// Mesh shaders (T14e, Bevy's `MeshPipelineDescriptor` / `draw_mesh_tasks`):
// a Metal mesh render pipeline (object, mesh and fragment functions) for a
// pass's formats, drawn through sokol's open render encoder.
@interface VoleryMeshPipeline : NSObject
@property (nonatomic, strong) id<MTLRenderPipelineState> pso;
@property (nonatomic, strong) id<MTLDepthStencilState> depth;
@end

@implementation VoleryMeshPipeline
@end

static id<MTLFunction> volery_native_fn(void* lib, const char* entry, char** err) {
    if (lib == NULL) {
        return nil;
    }
    id<MTLFunction> f = [(__bridge id<MTLLibrary>)lib newFunctionWithName:[NSString stringWithUTF8String:entry]];
    if (f == nil) {
        *err = volery_native_strdup([NSString stringWithFormat:@"no function `%s` in the library", entry]);
    }
    return f;
}

// volery_native_mesh_pipeline: `object_lib` may be NULL (no task shader).
// Formats are sg_pixel_format values; depth SG_PIXELFORMAT_NONE for none.
// Depth testing is reverse-Z (greater-equal, writes on), as Bevy's.
void* volery_native_mesh_pipeline(void* object_lib, const char* object_entry, void* mesh_lib,
                                  const char* mesh_entry, void* frag_lib, const char* frag_entry,
                                  int color_format, int depth_format, int samples, int payload_bytes,
                                  int max_mesh_groups, char** err) {
    *err = NULL;
    MTLMeshRenderPipelineDescriptor* d = [[MTLMeshRenderPipelineDescriptor alloc] init];
    if (object_lib != NULL) {
        d.objectFunction = volery_native_fn(object_lib, object_entry, err);
        if (d.objectFunction == nil) {
            return NULL;
        }
        d.payloadMemoryLength = (NSUInteger)payload_bytes;
        d.maxTotalThreadgroupsPerMeshGrid = (NSUInteger)max_mesh_groups;
    }
    d.meshFunction = volery_native_fn(mesh_lib, mesh_entry, err);
    d.fragmentFunction = volery_native_fn(frag_lib, frag_entry, err);
    if (d.meshFunction == nil || d.fragmentFunction == nil) {
        return NULL;
    }
    d.colorAttachments[0].pixelFormat = _sg_mtl_pixel_format((sg_pixel_format)color_format);
    if (depth_format != SG_PIXELFORMAT_NONE) {
        MTLPixelFormat df = _sg_mtl_pixel_format((sg_pixel_format)depth_format);
        d.depthAttachmentPixelFormat = df;
        if (df == MTLPixelFormatDepth32Float_Stencil8) {
            d.stencilAttachmentPixelFormat = df;
        }
    }
    d.rasterSampleCount = (NSUInteger)(samples > 0 ? samples : 1);
    NSError* e = nil;
    VoleryMeshPipeline* p = [[VoleryMeshPipeline alloc] init];
    p.pso = [volery_native_dev() newRenderPipelineStateWithMeshDescriptor:d
                                                                  options:MTLPipelineOptionNone
                                                               reflection:nil
                                                                    error:&e];
    if (p.pso == nil) {
        *err = volery_native_strdup(e.localizedDescription);
        return NULL;
    }
    MTLDepthStencilDescriptor* ds = [[MTLDepthStencilDescriptor alloc] init];
    ds.depthCompareFunction = depth_format != SG_PIXELFORMAT_NONE ? MTLCompareFunctionGreaterEqual
                                                                  : MTLCompareFunctionAlways;
    ds.depthWriteEnabled = depth_format != SG_PIXELFORMAT_NONE;
    p.depth = [volery_native_dev() newDepthStencilStateWithDescriptor:ds];
    return (void*)CFBridgingRetain(p);
}

// volery_native_draw_mesh dispatches `gx*gy*gz` object (or mesh, without a
// task shader) threadgroups inside the open sokol render pass, with `bytes`
// at buffer 0 of every stage, then resets sokol's state cache.
bool volery_native_draw_mesh(void* pipeline, const void* bytes, int len, int gx, int gy, int gz,
                             int object_threads, int mesh_threads) {
    id<MTLRenderCommandEncoder> enc = (__bridge id<MTLRenderCommandEncoder>)sg_mtl_render_command_encoder();
    if (enc == nil || pipeline == NULL) {
        return false;
    }
    VoleryMeshPipeline* p = (__bridge VoleryMeshPipeline*)pipeline;
    [enc setRenderPipelineState:p.pso];
    [enc setDepthStencilState:p.depth];
    [enc setFrontFacingWinding:MTLWindingCounterClockwise];
    [enc setCullMode:MTLCullModeBack];
    if (len > 0) {
        [enc setObjectBytes:bytes length:(NSUInteger)len atIndex:0];
        [enc setMeshBytes:bytes length:(NSUInteger)len atIndex:0];
        [enc setFragmentBytes:bytes length:(NSUInteger)len atIndex:0];
    }
    [enc drawMeshThreadgroups:MTLSizeMake((NSUInteger)gx, (NSUInteger)gy, (NSUInteger)gz)
       threadsPerObjectThreadgroup:MTLSizeMake((NSUInteger)object_threads, 1, 1)
         threadsPerMeshThreadgroup:MTLSizeMake((NSUInteger)mesh_threads, 1, 1)];
    sg_reset_state_cache();
    return true;
}

// Ray tracing (T14f): acceleration structures for ray queries (Bevy's
// Solari `BlasManager` and TLAS). Builds run on their own command buffer
// and wait, so they finish before any frame that uses them.
@interface VoleryAccel : NSObject
@property (nonatomic, strong) id<MTLAccelerationStructure> accel;
@property (nonatomic, strong) NSArray<id<MTLAccelerationStructure>>* blases; // a TLAS's instances
@end

@implementation VoleryAccel
@end

static id<MTLAccelerationStructure> volery_native_build_accel(MTLAccelerationStructureDescriptor* d, char** err) {
    id<MTLDevice> dev = volery_native_dev();
    id<MTLCommandQueue> queue = (__bridge id<MTLCommandQueue>)sg_mtl_command_queue();
    if (dev == nil || queue == nil) {
        *err = volery_native_strdup(@"no Metal device");
        return nil;
    }
    MTLAccelerationStructureSizes sizes = [dev accelerationStructureSizesWithDescriptor:d];
    id<MTLAccelerationStructure> accel = [dev newAccelerationStructureWithSize:sizes.accelerationStructureSize];
    id<MTLBuffer> scratch = [dev newBufferWithLength:(sizes.buildScratchBufferSize > 0 ? sizes.buildScratchBufferSize : 16)
                                             options:MTLResourceStorageModePrivate];
    if (accel == nil || scratch == nil) {
        *err = volery_native_strdup(@"cannot allocate the acceleration structure");
        return nil;
    }
    volery_timer_flush_held();
    id<MTLCommandBuffer> cmd = [queue commandBuffer];
    id<MTLAccelerationStructureCommandEncoder> enc = [cmd accelerationStructureCommandEncoder];
    [enc buildAccelerationStructure:accel descriptor:d scratchBuffer:scratch scratchBufferOffset:0];
    [enc endEncoding];
    [cmd commit];
    [cmd waitUntilCompleted];
    if (cmd.status != MTLCommandBufferStatusCompleted) {
        *err = volery_native_strdup(cmd.error.localizedDescription);
        return nil;
    }
    return accel;
}

// volery_native_blas builds a bottom-level structure over indexed triangles
// (float3 positions, u32 indices), opaque.
void* volery_native_blas(const float* positions, int vertex_count, const uint32_t* indices, int index_count,
                         char** err) {
    *err = NULL;
    id<MTLDevice> dev = volery_native_dev();
    if (dev == nil || vertex_count <= 0 || index_count < 3) {
        *err = volery_native_strdup(@"no device or no triangles");
        return NULL;
    }
    id<MTLBuffer> vb = [dev newBufferWithBytes:positions length:(NSUInteger)vertex_count * 12
                                       options:MTLResourceStorageModeShared];
    id<MTLBuffer> ib = [dev newBufferWithBytes:indices length:(NSUInteger)index_count * 4
                                       options:MTLResourceStorageModeShared];
    MTLAccelerationStructureTriangleGeometryDescriptor* g = [MTLAccelerationStructureTriangleGeometryDescriptor descriptor];
    g.vertexBuffer = vb;
    g.vertexStride = 12;
    g.vertexFormat = MTLAttributeFormatFloat3;
    g.indexBuffer = ib;
    g.indexType = MTLIndexTypeUInt32;
    g.triangleCount = (NSUInteger)(index_count / 3);
    g.opaque = YES;
    MTLPrimitiveAccelerationStructureDescriptor* d = [MTLPrimitiveAccelerationStructureDescriptor descriptor];
    d.geometryDescriptors = @[ g ];
    VoleryAccel* a = [[VoleryAccel alloc] init];
    a.accel = volery_native_build_accel(d, err);
    if (a.accel == nil) {
        return NULL;
    }
    return (void*)CFBridgingRetain(a);
}

// volery_native_tlas builds a top-level structure over `count` instances:
// blas[i] (VoleryAccel handles), transforms[i] (12 floats: 3x3 columns then
// translation, MTLPackedFloat4x3), user ids and masks.
void* volery_native_tlas(void** blas, const float* transforms, const uint32_t* user_ids, const uint8_t* masks,
                         int count, char** err) {
    *err = NULL;
    id<MTLDevice> dev = volery_native_dev();
    if (dev == nil || count <= 0) {
        *err = volery_native_strdup(@"no device or no instances");
        return NULL;
    }
    NSMutableArray<id<MTLAccelerationStructure>>* list = [NSMutableArray array];
    id<MTLBuffer> ib = [dev newBufferWithLength:sizeof(MTLAccelerationStructureUserIDInstanceDescriptor) * (NSUInteger)count
                                        options:MTLResourceStorageModeShared];
    MTLAccelerationStructureUserIDInstanceDescriptor* inst = (MTLAccelerationStructureUserIDInstanceDescriptor*)ib.contents;
    for (int i = 0; i < count; i++) {
        id<MTLAccelerationStructure> b = ((__bridge VoleryAccel*)blas[i]).accel;
        NSUInteger idx = [list indexOfObject:b];
        if (idx == NSNotFound) {
            idx = list.count;
            [list addObject:b];
        }
        memcpy(&inst[i].transformationMatrix, transforms + i * 12, 48);
        inst[i].options = MTLAccelerationStructureInstanceOptionOpaque;
        inst[i].mask = masks[i];
        inst[i].intersectionFunctionTableOffset = 0;
        inst[i].accelerationStructureIndex = (uint32_t)idx;
        inst[i].userID = user_ids[i];
    }
    MTLInstanceAccelerationStructureDescriptor* d = [MTLInstanceAccelerationStructureDescriptor descriptor];
    d.instancedAccelerationStructures = list;
    d.instanceCount = (NSUInteger)count;
    d.instanceDescriptorBuffer = ib;
    d.instanceDescriptorType = MTLAccelerationStructureInstanceDescriptorTypeUserID;
    VoleryAccel* a = [[VoleryAccel alloc] init];
    a.accel = volery_native_build_accel(d, err);
    if (a.accel == nil) {
        return NULL;
    }
    a.blases = list;
    return (void*)CFBridgingRetain(a);
}

// volery_native_dispatch_tlas is volery_native_dispatch with a TLAS bound at
// buffer `tlas_index` (its instances made resident with useResource).
void volery_native_dispatch_tlas(void* cmd, void* pipeline, void** buffers, int n, void* tlas, int tlas_index,
                                 int gx, int gy, int gz, int tx, int ty, int tz) {
    id<MTLCommandBuffer> c = (__bridge id<MTLCommandBuffer>)cmd;
    id<MTLComputeCommandEncoder> enc = [c computeCommandEncoder];
    [enc setComputePipelineState:(__bridge id<MTLComputePipelineState>)pipeline];
    for (int i = 0; i < n; i++) {
        if (buffers[i] != NULL) {
            [enc setBuffer:(__bridge id<MTLBuffer>)buffers[i] offset:0 atIndex:(NSUInteger)i];
        }
    }
    VoleryAccel* t = (__bridge VoleryAccel*)tlas;
    [enc setAccelerationStructure:t.accel atBufferIndex:(NSUInteger)tlas_index];
    for (id<MTLAccelerationStructure> b in t.blases) {
        [enc useResource:b usage:MTLResourceUsageRead];
    }
    [enc dispatchThreadgroups:MTLSizeMake(gx, gy, gz) threadsPerThreadgroup:MTLSizeMake(tx, ty, tz)];
    [enc endEncoding];
}

// volery_native_dispatch_in_pass dispatches a native compute pipeline on
// sokol's open compute encoder (inside the frame, ordered with sokol's
// passes; T14g): buffers[i] at buffer i (NULL skips), textures[i] at texture
// i (NULL skips), one linear/repeat sampler at sampler `sampler_index` (or
// -1), `bytes` at buffer `bytes_index` (or -1), the TLAS at `tlas_index`
// (or NULL). Resets sokol's state cache. False outside a compute pass.
static id<MTLSamplerState> volery_native_linear_sampler_;

bool volery_native_dispatch_in_pass(void* pipeline, void** buffers, int nbuf, void** textures, int ntex,
                                    int sampler_index, const void* bytes, int bytes_len, int bytes_index,
                                    void* tlas, int tlas_index, int gx, int gy, int gz, int tx, int ty, int tz) {
    id<MTLComputeCommandEncoder> enc = (__bridge id<MTLComputeCommandEncoder>)sg_mtl_compute_command_encoder();
    if (enc == nil || pipeline == NULL) {
        return false;
    }
    [enc setComputePipelineState:(__bridge id<MTLComputePipelineState>)pipeline];
    for (int i = 0; i < nbuf; i++) {
        if (buffers[i] != NULL) {
            [enc setBuffer:(__bridge id<MTLBuffer>)buffers[i] offset:0 atIndex:(NSUInteger)i];
        }
    }
    for (int i = 0; i < ntex; i++) {
        if (textures[i] != NULL) {
            [enc setTexture:(__bridge id<MTLTexture>)textures[i] atIndex:(NSUInteger)i];
        }
    }
    if (sampler_index >= 0) {
        if (volery_native_linear_sampler_ == nil) {
            MTLSamplerDescriptor* sd = [[MTLSamplerDescriptor alloc] init];
            sd.minFilter = MTLSamplerMinMagFilterLinear;
            sd.magFilter = MTLSamplerMinMagFilterLinear;
            sd.sAddressMode = MTLSamplerAddressModeRepeat;
            sd.tAddressMode = MTLSamplerAddressModeRepeat;
            volery_native_linear_sampler_ = [volery_native_dev() newSamplerStateWithDescriptor:sd];
        }
        [enc setSamplerState:volery_native_linear_sampler_ atIndex:(NSUInteger)sampler_index];
    }
    if (bytes_index >= 0 && bytes_len > 0) {
        [enc setBytes:bytes length:(NSUInteger)bytes_len atIndex:(NSUInteger)bytes_index];
    }
    if (tlas != NULL) {
        VoleryAccel* t = (__bridge VoleryAccel*)tlas;
        [enc setAccelerationStructure:t.accel atBufferIndex:(NSUInteger)tlas_index];
        for (id<MTLAccelerationStructure> b in t.blases) {
            [enc useResource:b usage:MTLResourceUsageRead];
        }
    }
    [enc dispatchThreadgroups:MTLSizeMake(gx, gy, gz) threadsPerThreadgroup:MTLSizeMake(tx, ty, tz)];
    sg_reset_state_cache();
    return true;
}
