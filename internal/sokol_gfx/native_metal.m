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
