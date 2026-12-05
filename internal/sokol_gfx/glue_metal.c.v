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
