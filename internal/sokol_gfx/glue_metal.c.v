// V side of glue_metal.m. Builds without the Metal backend link
// glue_metal_stub.c instead, whose functions abort with a message.
module sokol_gfx

fn C.volery_mtl_device() voidptr
fn C.volery_mtl_surface_create(layer voidptr) voidptr
fn C.volery_mtl_surface_resize(surface voidptr, width i32, height i32)
fn C.volery_mtl_surface_next_drawable(surface voidptr) voidptr
fn C.volery_mtl_surface_depth_texture(surface voidptr) voidptr
fn C.volery_mtl_surface_destroy(surface voidptr)
fn C.volery_mtl_pool_push() voidptr
fn C.volery_mtl_pool_pop(pool voidptr)
fn C.volery_mtl_shutdown()
fn C.volery_mtl_bench_frame_wait()
fn C.volery_mtl_bench_track_gpu()
fn C.volery_mtl_bench_gpu(frames &u64) u64

// metal_device returns the MTLDevice shared by every window, creating it on
// first use, for `Environment.metal.device`.
pub fn metal_device() voidptr {
	return C.volery_mtl_device()
}

// metal_surface_create attaches the shared device to `layer` (a window's
// CAMetalLayer) and returns the window's surface handle.
pub fn metal_surface_create(layer voidptr) voidptr {
	return C.volery_mtl_surface_create(layer)
}

// metal_surface_resize sets the surface's drawable size and recreates its
// depth texture.
pub fn metal_surface_resize(surface voidptr, width int, height int) {
	C.volery_mtl_surface_resize(surface, i32(width), i32(height))
}

// metal_surface_next_drawable waits for the surface's next CAMetalDrawable.
pub fn metal_surface_next_drawable(surface voidptr) voidptr {
	return C.volery_mtl_surface_next_drawable(surface)
}

// metal_surface_depth_texture returns the surface's depth-stencil texture.
pub fn metal_surface_depth_texture(surface voidptr) voidptr {
	return C.volery_mtl_surface_depth_texture(surface)
}

// metal_surface_destroy releases a surface; the layer stays the window's.
pub fn metal_surface_destroy(surface voidptr) {
	C.volery_mtl_surface_destroy(surface)
}

// metal_pool_push opens an autorelease pool; one per frame.
pub fn metal_pool_push() voidptr {
	return C.volery_mtl_pool_push()
}

// metal_pool_pop drains the pool from `metal_pool_push`.
pub fn metal_pool_pop(pool voidptr) {
	C.volery_mtl_pool_pop(pool)
}

// metal_shutdown releases the shared device; destroy every surface first.
pub fn metal_shutdown() {
	C.volery_mtl_shutdown()
}

// metal_bench_frame_wait blocks until sokol may start another frame: fewer
// than SG_NUM_INFLIGHT_FRAMES frames are still running on the GPU. sokol
// does the same wait in the frame's first pass; the bench mode calls this
// first to time the wait by itself.
pub fn metal_bench_frame_wait() {
	C.volery_mtl_bench_frame_wait()
}

// metal_bench_track_gpu makes the frame being recorded report its GPU
// execution time when it completes. Call it before `commit`.
pub fn metal_bench_track_gpu() {
	C.volery_mtl_bench_track_gpu()
}

// metal_bench_gpu returns the summed GPU time, in nanoseconds, and the
// number of tracked frames that have completed so far.
pub fn metal_bench_gpu() (u64, u64) {
	frames := u64(0)
	ns := C.volery_mtl_bench_gpu(&frames)
	return ns, frames
}
