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
