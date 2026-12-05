// V side of glue_d3d11.c. Builds without the D3D11 backend link
// glue_d3d11_stub.c instead, whose functions abort with a message.
module sokol_gfx

fn C.volery_d3d11_device_create() bool
fn C.volery_d3d11_surface_create(hwnd voidptr, width i32, height i32) voidptr
fn C.volery_d3d11_used_warp() bool
fn C.volery_d3d11_device() voidptr
fn C.volery_d3d11_device_context() voidptr
fn C.volery_d3d11_surface_render_view(surface voidptr) voidptr
fn C.volery_d3d11_surface_depth_stencil_view(surface voidptr) voidptr
fn C.volery_d3d11_surface_resize(surface voidptr, width i32, height i32) bool
fn C.volery_d3d11_surface_present(surface voidptr, interval i32) bool
fn C.volery_d3d11_surface_destroy(surface voidptr)
fn C.volery_d3d11_shutdown()

// d3d11_device_create creates the device shared by every window (WARP when
// no hardware device exists); true if it exists afterwards.
pub fn d3d11_device_create() bool {
	return C.volery_d3d11_device_create()
}

// d3d11_surface_create builds a flip-model swapchain and its views on
// `hwnd`; nil on failure.
pub fn d3d11_surface_create(hwnd voidptr, width int, height int) voidptr {
	return C.volery_d3d11_surface_create(hwnd, i32(width), i32(height))
}

// d3d11_used_warp reports whether the device is the WARP software device.
pub fn d3d11_used_warp() bool {
	return C.volery_d3d11_used_warp()
}

// d3d11_glue_device returns the glue's `ID3D11Device*` for `Environment.d3d11`.
pub fn d3d11_glue_device() voidptr {
	return C.volery_d3d11_device()
}

// d3d11_glue_device_context returns the glue's `ID3D11DeviceContext*`.
pub fn d3d11_glue_device_context() voidptr {
	return C.volery_d3d11_device_context()
}

// d3d11_surface_render_view returns a surface's back-buffer render-target view.
pub fn d3d11_surface_render_view(surface voidptr) voidptr {
	return C.volery_d3d11_surface_render_view(surface)
}

// d3d11_surface_depth_stencil_view returns a surface's depth-stencil view.
pub fn d3d11_surface_depth_stencil_view(surface voidptr) voidptr {
	return C.volery_d3d11_surface_depth_stencil_view(surface)
}

// d3d11_surface_resize resizes a surface's swapchain and recreates its views.
pub fn d3d11_surface_resize(surface voidptr, width int, height int) bool {
	return C.volery_d3d11_surface_resize(surface, i32(width), i32(height))
}

// d3d11_surface_present shows a surface's frame, waiting for vsync when
// `vsync` is set.
pub fn d3d11_surface_present(surface voidptr, vsync bool) bool {
	return C.volery_d3d11_surface_present(surface, if vsync { i32(1) } else { i32(0) })
}

// d3d11_surface_destroy releases a surface's swapchain and views.
pub fn d3d11_surface_destroy(surface voidptr) {
	C.volery_d3d11_surface_destroy(surface)
}

// d3d11_shutdown releases the device; destroy every surface first.
pub fn d3d11_shutdown() {
	C.volery_d3d11_shutdown()
}
