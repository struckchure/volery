// V side of glue_metal.m. Builds without the Metal backend link
// glue_metal_stub.c instead, whose functions abort with a message.
module sokol_gfx

fn C.volery_mtl_setup(layer voidptr) voidptr
fn C.volery_mtl_resize(width i32, height i32)
fn C.volery_mtl_next_drawable() voidptr
fn C.volery_mtl_depth_texture() voidptr
fn C.volery_mtl_pool_push() voidptr
fn C.volery_mtl_pool_pop(pool voidptr)
fn C.volery_mtl_shutdown()

// metal_setup creates the MTLDevice, attaches it to `layer` (a CAMetalLayer)
// and returns it for `Environment.metal.device`.
pub fn metal_setup(layer voidptr) voidptr {
	return C.volery_mtl_setup(layer)
}

// metal_resize sets the layer's drawable size and recreates the depth texture.
pub fn metal_resize(width int, height int) {
	C.volery_mtl_resize(i32(width), i32(height))
}

// metal_next_drawable waits for the layer's next CAMetalDrawable.
pub fn metal_next_drawable() voidptr {
	return C.volery_mtl_next_drawable()
}

// metal_depth_texture returns the depth-stencil texture for the swapchain.
pub fn metal_depth_texture() voidptr {
	return C.volery_mtl_depth_texture()
}

// metal_pool_push opens an autorelease pool; one per frame.
pub fn metal_pool_push() voidptr {
	return C.volery_mtl_pool_push()
}

// metal_pool_pop drains the pool from `metal_pool_push`.
pub fn metal_pool_pop(pool voidptr) {
	C.volery_mtl_pool_pop(pool)
}

// metal_shutdown releases the device, layer, drawable and depth texture.
pub fn metal_shutdown() {
	C.volery_mtl_shutdown()
}
