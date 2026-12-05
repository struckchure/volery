// Metal side of the window/render split. The window side hands over one
// CAMetalLayer per window; this glue owns the MTLDevice shared by all of
// them and, per window, a surface object holding the layer, its current
// drawable and its depth texture. sokol renders into them, one swapchain
// pass per window. Compiled with ARC (#flag -fobjc-arc): surfaces are
// Objective-C objects handed to V as retained opaque pointers
// (CFBridgingRetain), released by volery_mtl_surface_destroy.
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>

// Exported by libobjc; not in the public headers. Every frame runs inside a
// pool so autoreleased drawables are freed even without an NSApplication
// run loop.
extern void* objc_autoreleasePoolPush(void);
extern void objc_autoreleasePoolPop(void* pool);

@interface VoleryMtlSurface : NSObject
@property (nonatomic, strong) CAMetalLayer* layer;
@property (nonatomic, strong) id<CAMetalDrawable> drawable;
@property (nonatomic, strong) id<MTLTexture> depth;
@end

@implementation VoleryMtlSurface
@end

static id<MTLDevice> volery_mtl_device_;

// volery_mtl_device returns the shared MTLDevice, creating it on first use,
// for `Environment.metal.device`.
const void* volery_mtl_device(void) {
    if (volery_mtl_device_ == nil) {
        volery_mtl_device_ = MTLCreateSystemDefaultDevice();
    }
    return (__bridge const void*)volery_mtl_device_;
}

// volery_mtl_surface_create attaches the shared device to `layer` and
// returns a retained surface handle.
void* volery_mtl_surface_create(void* layer) {
    volery_mtl_device();
    VoleryMtlSurface* s = [[VoleryMtlSurface alloc] init];
    s.layer = (__bridge CAMetalLayer*)layer;
    s.layer.device = volery_mtl_device_;
    s.layer.pixelFormat = MTLPixelFormatBGRA8Unorm;
    return (void*)CFBridgingRetain(s);
}

// volery_mtl_surface_resize sets the drawable size and recreates the depth
// texture (sokol's SG_PIXELFORMAT_DEPTH_STENCIL is Depth32Float_Stencil8
// on Metal).
void volery_mtl_surface_resize(void* handle, int width, int height) {
    VoleryMtlSurface* s = (__bridge VoleryMtlSurface*)handle;
    if (width < 1) { width = 1; }
    if (height < 1) { height = 1; }
    s.layer.drawableSize = CGSizeMake(width, height);
    MTLTextureDescriptor* d = [MTLTextureDescriptor
        texture2DDescriptorWithPixelFormat:MTLPixelFormatDepth32Float_Stencil8
        width:(NSUInteger)width height:(NSUInteger)height mipmapped:NO];
    d.usage = MTLTextureUsageRenderTarget;
    d.storageMode = MTLStorageModePrivate;
    s.depth = [volery_mtl_device_ newTextureWithDescriptor:d];
}

// volery_mtl_surface_next_drawable blocks until the layer has a free
// drawable. The surface keeps it alive until the next call; sokol presents
// it at the end of the swapchain pass.
const void* volery_mtl_surface_next_drawable(void* handle) {
    VoleryMtlSurface* s = (__bridge VoleryMtlSurface*)handle;
    s.drawable = [s.layer nextDrawable];
    return (__bridge const void*)s.drawable;
}

const void* volery_mtl_surface_depth_texture(void* handle) {
    VoleryMtlSurface* s = (__bridge VoleryMtlSurface*)handle;
    return (__bridge const void*)s.depth;
}

// volery_mtl_surface_destroy releases a surface from
// volery_mtl_surface_create; the layer itself belongs to the window side.
void volery_mtl_surface_destroy(void* handle) {
    if (handle == NULL) { return; }
    VoleryMtlSurface* s = (VoleryMtlSurface*)CFBridgingRelease(handle);
    s.drawable = nil;
    s.depth = nil;
    s.layer = nil;
}

void* volery_mtl_pool_push(void) {
    return objc_autoreleasePoolPush();
}

void volery_mtl_pool_pop(void* pool) {
    objc_autoreleasePoolPop(pool);
}

// volery_mtl_shutdown releases the shared device; destroy every surface
// first.
void volery_mtl_shutdown(void) {
    volery_mtl_device_ = nil;
}
