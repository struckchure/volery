// Metal readback (spec §3.9): blit an offscreen texture into a shared
// buffer on sokol's command queue and wait. Queue order puts the copy after
// the frame sokol committed. Synchronous; fine for tests and screenshots.
#import <Metal/Metal.h>
#include <string.h>

void volery_timer_flush_held(void); // native_metal.m

bool volery_mtl_read_image(const void* texture, int width, int height, unsigned char* out) {
    id<MTLTexture> tex = (__bridge id<MTLTexture>)texture;
    id<MTLCommandQueue> queue = (__bridge id<MTLCommandQueue>)sg_mtl_command_queue();
    if (tex == nil || queue == nil || tex.pixelFormat != MTLPixelFormatRGBA8Unorm) {
        return false;
    }
    NSUInteger row_bytes = (NSUInteger)width * 4;
    id<MTLBuffer> buf = [tex.device newBufferWithLength:row_bytes * (NSUInteger)height
                                                options:MTLResourceStorageModeShared];
    volery_timer_flush_held();
    id<MTLCommandBuffer> cmd = [queue commandBuffer];
    id<MTLBlitCommandEncoder> blit = [cmd blitCommandEncoder];
    [blit copyFromTexture:tex sourceSlice:0 sourceLevel:0
             sourceOrigin:MTLOriginMake(0, 0, 0)
               sourceSize:MTLSizeMake((NSUInteger)width, (NSUInteger)height, 1)
                 toBuffer:buf destinationOffset:0
      destinationBytesPerRow:row_bytes destinationBytesPerImage:row_bytes * (NSUInteger)height];
    [blit endEncoding];
    [cmd commit];
    [cmd waitUntilCompleted];
    if (cmd.status != MTLCommandBufferStatusCompleted) {
        return false;
    }
    memcpy(out, buf.contents, row_bytes * (NSUInteger)height);
    return true;
}
