// Metal side of the window/render split (spec §3.8). The window side hands
// over a CAMetalLayer; this glue owns the MTLDevice, the per-frame drawable
// and the depth texture, and sokol renders into them. Compiled with ARC
// (#flag -fobjc-arc). Objects live in file statics because ARC does not
// allow object pointers in C structs: one surface per process, enough for
// the spike; Phase 5 keys them by window.
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>

// Exported by libobjc; not in the public headers. Every frame runs inside a
// pool so autoreleased drawables are freed even without an NSApplication
// run loop.
extern void* objc_autoreleasePoolPush(void);
extern void objc_autoreleasePoolPop(void* pool);

static id<MTLDevice> volery_mtl_device_;
static CAMetalLayer* volery_mtl_layer_;
static id<CAMetalDrawable> volery_mtl_drawable_;
static id<MTLTexture> volery_mtl_depth_;

const void* volery_mtl_setup(void* layer) {
    volery_mtl_layer_ = (__bridge CAMetalLayer*)layer;
    volery_mtl_device_ = MTLCreateSystemDefaultDevice();
    volery_mtl_layer_.device = volery_mtl_device_;
    volery_mtl_layer_.pixelFormat = MTLPixelFormatBGRA8Unorm;
    return (__bridge const void*)volery_mtl_device_;
}

// volery_mtl_resize sets the drawable size and recreates the depth texture
// (sokol's SG_PIXELFORMAT_DEPTH_STENCIL is Depth32Float_Stencil8 on Metal).
void volery_mtl_resize(int width, int height) {
    if (width < 1) { width = 1; }
    if (height < 1) { height = 1; }
    volery_mtl_layer_.drawableSize = CGSizeMake(width, height);
    MTLTextureDescriptor* d = [MTLTextureDescriptor
        texture2DDescriptorWithPixelFormat:MTLPixelFormatDepth32Float_Stencil8
        width:(NSUInteger)width height:(NSUInteger)height mipmapped:NO];
    d.usage = MTLTextureUsageRenderTarget;
    d.storageMode = MTLStorageModePrivate;
    volery_mtl_depth_ = [volery_mtl_device_ newTextureWithDescriptor:d];
}

// volery_mtl_next_drawable blocks until the layer has a free drawable. The
// glue keeps it alive until the next call; sokol presents it at the end of
// the swapchain pass.
const void* volery_mtl_next_drawable(void) {
    volery_mtl_drawable_ = [volery_mtl_layer_ nextDrawable];
    return (__bridge const void*)volery_mtl_drawable_;
}

const void* volery_mtl_depth_texture(void) {
    return (__bridge const void*)volery_mtl_depth_;
}

void* volery_mtl_pool_push(void) {
    return objc_autoreleasePoolPush();
}

void volery_mtl_pool_pop(void* pool) {
    objc_autoreleasePoolPop(pool);
}

void volery_mtl_shutdown(void) {
    volery_mtl_drawable_ = nil;
    volery_mtl_depth_ = nil;
    volery_mtl_layer_ = nil;
    volery_mtl_device_ = nil;
}
