// sokol_gfx functions: C declarations and thin V wrappers with sokol's
// names minus the `sg_` prefix. Wrappers add no checks; sokol validates in
// debug builds.
module sokol_gfx

fn C.slog_func(tag &char, log_level u32, log_item u32, message &char, line_nr u32, filename &char, user_data voidptr)
fn C.sg_setup(desc &C.sg_desc)
fn C.sg_shutdown()
fn C.sg_isvalid() bool
fn C.sg_commit()
fn C.sg_begin_pass(pass &C.sg_pass)
fn C.sg_end_pass()
fn C.sg_dispatch(num_groups_x int, num_groups_y int, num_groups_z int)
fn C.sg_apply_viewport(x int, y int, width int, height int, origin_top_left bool)
fn C.sg_apply_scissor_rect(x int, y int, width int, height int, origin_top_left bool)
fn C.sg_apply_pipeline(pip C.sg_pipeline)
fn C.sg_apply_bindings(bindings &C.sg_bindings)
fn C.sg_apply_uniforms(ub_slot int, data &C.sg_range)
fn C.sg_draw(base_element int, num_elements int, num_instances int)
fn C.sg_draw_ex(base_element int, num_elements int, num_instances int, base_vertex int, base_instance int)
fn C.sg_query_backend() Backend
fn C.sg_query_features() C.sg_features
fn C.sg_query_pixelformat(fmt PixelFormat) C.sg_pixelformat_info
fn C.sg_query_limits() C.sg_limits
fn C.sg_query_buffer_info(buf C.sg_buffer) C.sg_buffer_info
fn C.sg_query_image_info(img C.sg_image) C.sg_image_info
fn C.sg_mtl_device() voidptr
fn C.sg_mtl_command_queue() voidptr
fn C.sg_mtl_render_command_encoder() voidptr
fn C.sg_mtl_query_image_info(img C.sg_image) C.sg_mtl_image_info
fn C.sg_d3d11_device() voidptr
fn C.sg_d3d11_device_context() voidptr
fn C.sg_d3d11_query_image_info(img C.sg_image) C.sg_d3d11_image_info
fn C.sg_gl_query_image_info(img C.sg_image) C.sg_gl_image_info
fn C.sg_make_buffer(desc &C.sg_buffer_desc) C.sg_buffer
fn C.sg_write_buffer_transient(desc &C.sg_write_buffer_desc)
fn C.sg_write_image_transient(desc &C.sg_write_image_desc)
fn C.sg_write_buffer_unsealed(desc &C.sg_write_buffer_desc)
fn C.sg_write_image_unsealed(desc &C.sg_write_image_desc)
fn C.sg_seal_buffer(buf C.sg_buffer)
fn C.sg_seal_image(img C.sg_image)
fn C.sg_destroy_buffer(h C.sg_buffer)
fn C.sg_query_buffer_state(h C.sg_buffer) ResourceState
fn C.sg_make_image(desc &C.sg_image_desc) C.sg_image
fn C.sg_destroy_image(h C.sg_image)
fn C.sg_query_image_state(h C.sg_image) ResourceState
fn C.sg_make_sampler(desc &C.sg_sampler_desc) C.sg_sampler
fn C.sg_destroy_sampler(h C.sg_sampler)
fn C.sg_query_sampler_state(h C.sg_sampler) ResourceState
fn C.sg_make_shader(desc &C.sg_shader_desc) C.sg_shader
fn C.sg_destroy_shader(h C.sg_shader)
fn C.sg_query_shader_state(h C.sg_shader) ResourceState
fn C.sg_make_pipeline(desc &C.sg_pipeline_desc) C.sg_pipeline
fn C.sg_destroy_pipeline(h C.sg_pipeline)
fn C.sg_query_pipeline_state(h C.sg_pipeline) ResourceState
fn C.sg_make_view(desc &C.sg_view_desc) C.sg_view
fn C.sg_destroy_view(h C.sg_view)
fn C.sg_query_view_state(h C.sg_view) ResourceState

// array_range returns the bytes of `a` as a Range. The array must outlive
// the call that reads the range.
pub fn array_range[T](a []T) Range {
	return Range{
		ptr:  a.data
		size: uint(a.len) * uint(sizeof(T))
	}
}

// default_desc returns a setup description that logs through sokol_log.
pub fn default_desc() Desc {
	return Desc{
		logger: C.sg_logger{
			func: voidptr(C.slog_func)
		}
	}
}

// setup initialises sokol_gfx.
@[inline]
pub fn setup(desc &Desc) {
	C.sg_setup(desc)
}

// shutdown releases every sokol_gfx resource.
@[inline]
pub fn shutdown() {
	C.sg_shutdown()
}

// is_valid reports whether sokol_gfx is set up.
@[inline]
pub fn is_valid() bool {
	return C.sg_isvalid()
}

// query_backend returns the compiled-in backend.
@[inline]
pub fn query_backend() Backend {
	return C.sg_query_backend()
}

// compiled_gl reports whether this build uses the GL backend (the same
// compile-time choice as the includes in sokol_gfx.c.v). Unlike
// `query_backend` it needs no `setup`, so code that only builds
// descriptors (and its tests) can use it.
pub fn compiled_gl() bool {
	$if test || volery_sokol_dummy ? {
		return false
	} $else $if volery_gl ?|| linux || android || wasm32_emscripten {
		return true
	} $else {
		return false
	}
}

// query_features returns what the active backend supports.
@[inline]
pub fn query_features() Features {
	return C.sg_query_features()
}

// query_pixelformat returns what the device can do with a pixel format.
pub fn query_pixelformat(fmt PixelFormat) PixelformatInfo {
	return C.sg_query_pixelformat(fmt)
}

// query_limits returns the active backend's resource limits.
@[inline]
pub fn query_limits() Limits {
	return C.sg_query_limits()
}

// make_buffer creates a buffer; check it with `query_buffer_state`.
@[inline]
pub fn make_buffer(desc &BufferDesc) Buffer {
	return C.sg_make_buffer(desc)
}

// destroy_buffer releases a buffer.
@[inline]
pub fn destroy_buffer(h Buffer) {
	C.sg_destroy_buffer(h)
}

// query_buffer_state returns whether a buffer is valid, failed or freed.
@[inline]
pub fn query_buffer_state(h Buffer) ResourceState {
	return C.sg_query_buffer_state(h)
}

// make_image creates a image; check it with `query_image_state`.
@[inline]
pub fn make_image(desc &ImageDesc) Image {
	return C.sg_make_image(desc)
}

// destroy_image releases a image.
@[inline]
pub fn destroy_image(h Image) {
	C.sg_destroy_image(h)
}

// query_image_state returns whether a image is valid, failed or freed.
@[inline]
pub fn query_image_state(h Image) ResourceState {
	return C.sg_query_image_state(h)
}

// make_sampler creates a sampler; check it with `query_sampler_state`.
@[inline]
pub fn make_sampler(desc &SamplerDesc) Sampler {
	return C.sg_make_sampler(desc)
}

// destroy_sampler releases a sampler.
@[inline]
pub fn destroy_sampler(h Sampler) {
	C.sg_destroy_sampler(h)
}

// query_sampler_state returns whether a sampler is valid, failed or freed.
@[inline]
pub fn query_sampler_state(h Sampler) ResourceState {
	return C.sg_query_sampler_state(h)
}

// make_shader creates a shader; check it with `query_shader_state`.
@[inline]
pub fn make_shader(desc &ShaderDesc) Shader {
	return C.sg_make_shader(desc)
}

// destroy_shader releases a shader.
@[inline]
pub fn destroy_shader(h Shader) {
	C.sg_destroy_shader(h)
}

// query_shader_state returns whether a shader is valid, failed or freed.
@[inline]
pub fn query_shader_state(h Shader) ResourceState {
	return C.sg_query_shader_state(h)
}

// make_pipeline creates a pipeline; check it with `query_pipeline_state`.
@[inline]
pub fn make_pipeline(desc &PipelineDesc) Pipeline {
	return C.sg_make_pipeline(desc)
}

// destroy_pipeline releases a pipeline.
@[inline]
pub fn destroy_pipeline(h Pipeline) {
	C.sg_destroy_pipeline(h)
}

// query_pipeline_state returns whether a pipeline is valid, failed or freed.
@[inline]
pub fn query_pipeline_state(h Pipeline) ResourceState {
	return C.sg_query_pipeline_state(h)
}

// make_view creates a view; check it with `query_view_state`.
@[inline]
pub fn make_view(desc &ViewDesc) View {
	return C.sg_make_view(desc)
}

// destroy_view releases a view.
@[inline]
pub fn destroy_view(h View) {
	C.sg_destroy_view(h)
}

// query_view_state returns whether a view is valid, failed or freed.
@[inline]
pub fn query_view_state(h View) ResourceState {
	return C.sg_query_view_state(h)
}

// begin_pass starts a render pass.
@[inline]
pub fn begin_pass(pass &Pass) {
	C.sg_begin_pass(pass)
}

// dispatch runs the applied compute pipeline over a grid of workgroups;
// only inside a compute pass (`Pass.compute`).
@[inline]
pub fn dispatch(num_groups_x int, num_groups_y int, num_groups_z int) {
	C.sg_dispatch(num_groups_x, num_groups_y, num_groups_z)
}

// end_pass ends the current pass.
@[inline]
pub fn end_pass() {
	C.sg_end_pass()
}

// apply_viewport sets the viewport of the current pass.
@[inline]
pub fn apply_viewport(x int, y int, width int, height int, origin_top_left bool) {
	C.sg_apply_viewport(x, y, width, height, origin_top_left)
}

// apply_scissor_rect sets the scissor rectangle of the current pass.
@[inline]
pub fn apply_scissor_rect(x int, y int, width int, height int, origin_top_left bool) {
	C.sg_apply_scissor_rect(x, y, width, height, origin_top_left)
}

// apply_pipeline selects the pipeline for the next draws.
@[inline]
pub fn apply_pipeline(pip Pipeline) {
	C.sg_apply_pipeline(pip)
}

// apply_bindings selects buffers, views and samplers for the next draws.
@[inline]
pub fn apply_bindings(b &Bindings) {
	C.sg_apply_bindings(b)
}

// apply_uniforms copies one uniform block into the given slot.
@[inline]
pub fn apply_uniforms(slot int, data &Range) {
	C.sg_apply_uniforms(slot, data)
}

// draw issues a draw call.
@[inline]
pub fn draw(base_element int, num_elements int, num_instances int) {
	C.sg_draw(base_element, num_elements, num_instances)
}

// draw_ex issues a draw call with a base vertex and base instance; check
// `Features.draw_base_vertex` / `draw_base_instance` first.
@[inline]
pub fn draw_ex(base_element int, num_elements int, num_instances int, base_vertex int, base_instance int) {
	C.sg_draw_ex(base_element, num_elements, num_instances, base_vertex, base_instance)
}

// commit ends the frame.
@[inline]
pub fn commit() {
	C.sg_commit()
}

// query_buffer_info returns a buffer's backend-independent state.
@[inline]
pub fn query_buffer_info(buf Buffer) BufferInfo {
	return C.sg_query_buffer_info(buf)
}

// query_image_info returns an image's backend-independent state.
@[inline]
pub fn query_image_info(img Image) ImageInfo {
	return C.sg_query_image_info(img)
}

// mtl_device returns the `id<MTLDevice>` (Metal backend only, else nil).
@[inline]
pub fn mtl_device() voidptr {
	return C.sg_mtl_device()
}

// mtl_command_queue returns the `id<MTLCommandQueue>` (Metal only).
@[inline]
pub fn mtl_command_queue() voidptr {
	return C.sg_mtl_command_queue()
}

// mtl_render_command_encoder returns the current `id<MTLRenderCommandEncoder>` (Metal only).
@[inline]
pub fn mtl_render_command_encoder() voidptr {
	return C.sg_mtl_render_command_encoder()
}

// mtl_query_image_info returns an image's Metal textures (Metal only).
@[inline]
pub fn mtl_query_image_info(img Image) MtlImageInfo {
	return C.sg_mtl_query_image_info(img)
}

// d3d11_device returns the `ID3D11Device*` (D3D11 only, else nil).
@[inline]
pub fn d3d11_device() voidptr {
	return C.sg_d3d11_device()
}

// d3d11_device_context returns the `ID3D11DeviceContext*` (D3D11 only).
@[inline]
pub fn d3d11_device_context() voidptr {
	return C.sg_d3d11_device_context()
}

// d3d11_query_image_info returns an image's D3D11 texture (D3D11 only).
@[inline]
pub fn d3d11_query_image_info(img Image) D3d11ImageInfo {
	return C.sg_d3d11_query_image_info(img)
}

// gl_query_image_info returns an image's GL texture names (GL only).
@[inline]
pub fn gl_query_image_info(img Image) GlImageInfo {
	return C.sg_gl_query_image_info(img)
}

// write_buffer_transient writes data consumed by the GPU this frame into a
// buffer made with `usage.write_transient`.
pub fn write_buffer_transient(desc &WriteBufferDesc) {
	C.sg_write_buffer_transient(desc)
}

// write_image_transient writes this frame's data into an image made with
// `usage.write_transient`.
pub fn write_image_transient(desc &WriteImageDesc) {
	C.sg_write_image_transient(desc)
}

// write_buffer_unsealed fills a buffer made with `usage.write_unsealed`.
pub fn write_buffer_unsealed(desc &WriteBufferDesc) {
	C.sg_write_buffer_unsealed(desc)
}

// write_image_unsealed fills an image made with `usage.write_unsealed`.
pub fn write_image_unsealed(desc &WriteImageDesc) {
	C.sg_write_image_unsealed(desc)
}

// seal_buffer makes an unsealed buffer usable (and immutable).
pub fn seal_buffer(buf Buffer) {
	C.sg_seal_buffer(buf)
}

// seal_image makes an unsealed image usable (and immutable).
pub fn seal_image(img Image) {
	C.sg_seal_image(img)
}
