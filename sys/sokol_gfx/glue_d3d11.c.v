// V side of glue_d3d11.c. Builds without the D3D11 backend link
// glue_d3d11_stub.c instead, whose functions abort with a message.
module sokol_gfx

fn C.volery_d3d11_setup(hwnd voidptr, width i32, height i32) bool
fn C.volery_d3d11_used_warp() bool
fn C.volery_d3d11_device() voidptr
fn C.volery_d3d11_device_context() voidptr
fn C.volery_d3d11_render_view() voidptr
fn C.volery_d3d11_depth_stencil_view() voidptr
fn C.volery_d3d11_resize(width i32, height i32) bool
fn C.volery_d3d11_present() bool
fn C.volery_d3d11_shutdown()

// d3d11_setup creates the device (WARP when no hardware device exists) and a
// flip-model swapchain on `hwnd`.
pub fn d3d11_setup(hwnd voidptr, width int, height int) bool {
	return C.volery_d3d11_setup(hwnd, i32(width), i32(height))
}

// d3d11_used_warp reports whether setup fell back to the WARP software device.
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

// d3d11_render_view returns the back buffer's render-target view.
pub fn d3d11_render_view() voidptr {
	return C.volery_d3d11_render_view()
}

// d3d11_depth_stencil_view returns the swapchain's depth-stencil view.
pub fn d3d11_depth_stencil_view() voidptr {
	return C.volery_d3d11_depth_stencil_view()
}

// d3d11_resize resizes the swapchain and recreates its views.
pub fn d3d11_resize(width int, height int) bool {
	return C.volery_d3d11_resize(i32(width), i32(height))
}

// d3d11_present shows the frame.
pub fn d3d11_present() bool {
	return C.volery_d3d11_present()
}

// d3d11_shutdown releases the swapchain, views and device.
pub fn d3d11_shutdown() {
	C.volery_d3d11_shutdown()
}
