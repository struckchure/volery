// Partial declarations of the sokol_gfx structs the engine uses. Fields
// that are left out are zero in V struct literals, and sokol reads zero as
// "use the default". The C header supplies the layout, so a misspelt or
// removed field is a C compile error, not an ABI bug (spec §4). Each V name
// is an alias of the C type: `sg.BufferDesc` is `C.sg_buffer_desc`.
module sokol_gfx

// Upper bounds from sokol_gfx.h (checked in bindings_test.v).
pub const max_color_attachments = 8
pub const max_vertex_attributes = 16
pub const max_vertexbuffer_bindslots = 8
pub const max_view_bindslots = 32
pub const max_sampler_bindslots = 12
pub const max_uniformblock_bindslots = 8
pub const num_inflight_frames = 2

// --- handles ---------------------------------------------------------------

@[typedef]
pub struct C.sg_buffer {
pub:
	id u32
}

@[typedef]
pub struct C.sg_image {
pub:
	id u32
}

@[typedef]
pub struct C.sg_sampler {
pub:
	id u32
}

@[typedef]
pub struct C.sg_shader {
pub:
	id u32
}

@[typedef]
pub struct C.sg_pipeline {
pub:
	id u32
}

@[typedef]
pub struct C.sg_view {
pub:
	id u32
}

// Buffer is a vertex, index or storage buffer handle.
pub type Buffer = C.sg_buffer

// Image is a texture or render target handle.
pub type Image = C.sg_image

// Sampler is a sampler handle.
pub type Sampler = C.sg_sampler

// Shader is a shader program handle.
pub type Shader = C.sg_shader

// Pipeline is a render or compute pipeline handle.
pub type Pipeline = C.sg_pipeline

// View is a texture, storage or attachment view of an image or buffer.
pub type View = C.sg_view

// --- plain data ------------------------------------------------------------

@[typedef]
pub struct C.sg_range {
pub mut:
	ptr  voidptr
	size uint
}

// Range is a pointer and a size in bytes.
pub type Range = C.sg_range

@[typedef]
pub struct C.sg_color {
pub mut:
	r f32
	g f32
	b f32
	a f32
}

// Color is a linear RGBA colour.
pub type Color = C.sg_color

// --- setup -----------------------------------------------------------------

@[typedef]
pub struct C.sg_logger {
pub mut:
	func      voidptr
	user_data voidptr
}

@[typedef]
pub struct C.sg_environment_defaults {
pub mut:
	color_format PixelFormat
	depth_format PixelFormat
	sample_count int
}

@[typedef]
pub struct C.sg_metal_environment {
pub mut:
	device voidptr // id<MTLDevice>
}

@[typedef]
pub struct C.sg_d3d11_environment {
pub mut:
	device         voidptr // ID3D11Device*
	device_context voidptr // ID3D11DeviceContext*
}

@[typedef]
pub struct C.sg_environment {
pub mut:
	defaults C.sg_environment_defaults
	metal    C.sg_metal_environment
	d3d11    C.sg_d3d11_environment
}

// Environment describes the default render target formats and the native
// device; the window glue fills it.
pub type Environment = C.sg_environment

@[typedef]
pub struct C.sg_desc {
pub mut:
	logger             C.sg_logger
	environment        C.sg_environment
	disable_validation bool
}

// Desc configures `setup`.
pub type Desc = C.sg_desc

// --- passes ----------------------------------------------------------------

@[typedef]
pub struct C.sg_metal_swapchain {
pub mut:
	current_drawable      voidptr // id<CAMetalDrawable>
	depth_stencil_texture voidptr // id<MTLTexture>
	msaa_color_texture    voidptr // id<MTLTexture>
}

@[typedef]
pub struct C.sg_d3d11_swapchain {
pub mut:
	render_view        voidptr // ID3D11RenderTargetView*
	resolve_view       voidptr // ID3D11RenderTargetView*
	depth_stencil_view voidptr // ID3D11DepthStencilView*
}

@[typedef]
pub struct C.sg_gl_swapchain {
pub mut:
	framebuffer u32
}

@[typedef]
pub struct C.sg_swapchain {
pub mut:
	width        int
	height       int
	sample_count int
	color_format PixelFormat
	depth_format PixelFormat
	metal        C.sg_metal_swapchain
	d3d11        C.sg_d3d11_swapchain
	gl           C.sg_gl_swapchain
}

// Swapchain is the window's current render target, filled by the glue each
// frame.
pub type Swapchain = C.sg_swapchain

@[typedef]
pub struct C.sg_color_attachment_action {
pub mut:
	load_action  LoadAction
	store_action StoreAction
	clear_value  C.sg_color
}

@[typedef]
pub struct C.sg_depth_attachment_action {
pub mut:
	load_action  LoadAction
	store_action StoreAction
	clear_value  f32
}

@[typedef]
pub struct C.sg_stencil_attachment_action {
pub mut:
	load_action  LoadAction
	store_action StoreAction
	clear_value  u8
}

@[typedef]
pub struct C.sg_pass_action {
pub mut:
	colors  [max_color_attachments]C.sg_color_attachment_action
	depth   C.sg_depth_attachment_action
	stencil C.sg_stencil_attachment_action
}

// PassAction says what happens to each attachment at the start and end of
// a pass.
pub type PassAction = C.sg_pass_action

@[typedef]
pub struct C.sg_attachments {
pub mut:
	colors        [max_color_attachments]C.sg_view
	resolves      [max_color_attachments]C.sg_view
	depth_stencil C.sg_view
}

// Attachments are the views an offscreen pass renders into.
pub type Attachments = C.sg_attachments

@[typedef]
pub struct C.sg_pass {
pub mut:
	compute     bool
	action      C.sg_pass_action
	attachments C.sg_attachments
	swapchain   C.sg_swapchain
	label       &char = unsafe { nil }
}

// Pass describes a render pass: into the swapchain, or into attachments.
pub type Pass = C.sg_pass

@[typedef]
pub struct C.sg_bindings {
pub mut:
	vertex_buffers        [max_vertexbuffer_bindslots]C.sg_buffer
	vertex_buffer_offsets [max_vertexbuffer_bindslots]int
	index_buffer          C.sg_buffer
	index_buffer_offset   int
	views                 [max_view_bindslots]C.sg_view
	samplers              [max_sampler_bindslots]C.sg_sampler
}

// Bindings are the buffers, views and samplers of one draw.
pub type Bindings = C.sg_bindings

// --- resources -------------------------------------------------------------

@[typedef]
pub struct C.sg_buffer_usage {
pub mut:
	vertex_buffer   bool
	index_buffer    bool
	storage_buffer  bool
	write_unsealed  bool
	write_transient bool
}

@[typedef]
pub struct C.sg_buffer_desc {
pub mut:
	size  uint
	usage C.sg_buffer_usage
	data  C.sg_range
	label &char = unsafe { nil }
}

// BufferDesc describes a buffer for `make_buffer`.
pub type BufferDesc = C.sg_buffer_desc

@[typedef]
pub struct C.sg_image_usage {
pub mut:
	storage_image            bool
	color_attachment         bool
	resolve_attachment       bool
	depth_stencil_attachment bool
	write_unsealed           bool
	write_transient          bool
}

@[typedef]
pub struct C.sg_image_desc {
pub mut:
	@type        ImageType
	usage        C.sg_image_usage
	width        int
	height       int
	num_slices   int
	num_mipmaps  int
	pixel_format PixelFormat
	sample_count int
	data         C.sg_range
	label        &char = unsafe { nil }
}

// ImageDesc describes an image for `make_image`.
pub type ImageDesc = C.sg_image_desc

@[typedef]
pub struct C.sg_texture_view_range {
pub mut:
	base  int
	count int
}

@[typedef]
pub struct C.sg_texture_view_desc {
pub mut:
	image C.sg_image
	// mip_levels and slices select a range; zero counts mean all.
	mip_levels C.sg_texture_view_range
	slices     C.sg_texture_view_range
}

@[typedef]
pub struct C.sg_image_view_desc {
pub mut:
	image     C.sg_image
	mip_level int
	slice     int
}

@[typedef]
pub struct C.sg_buffer_view_desc {
pub mut:
	buffer C.sg_buffer
	offset int
}

@[typedef]
pub struct C.sg_view_desc {
pub mut:
	texture                  C.sg_texture_view_desc
	storage_buffer           C.sg_buffer_view_desc
	storage_image            C.sg_image_view_desc
	color_attachment         C.sg_image_view_desc
	resolve_attachment       C.sg_image_view_desc
	depth_stencil_attachment C.sg_image_view_desc
	label                    &char = unsafe { nil }
}

// ViewDesc describes a view for `make_view`; set exactly one kind.
pub type ViewDesc = C.sg_view_desc

@[typedef]
pub struct C.sg_sampler_desc {
pub mut:
	min_filter     Filter
	mag_filter     Filter
	mipmap_filter  Filter
	wrap_u         Wrap
	wrap_v         Wrap
	wrap_w         Wrap
	min_lod        f32
	max_lod        f32
	border_color   BorderColor
	compare        CompareFunc
	max_anisotropy u32
	label          &char = unsafe { nil }
}

// SamplerDesc describes a sampler for `make_sampler`.
pub type SamplerDesc = C.sg_sampler_desc

@[typedef]
pub struct C.sg_shader_function {
pub mut:
	source       &char = unsafe { nil }
	entry        &char = unsafe { nil }
	d3d11_target &char = unsafe { nil }
}

@[typedef]
pub struct C.sg_shader_vertex_attr {
pub mut:
	base_type      ShaderAttrBaseType
	glsl_name      &char = unsafe { nil }
	hlsl_sem_name  &char = unsafe { nil }
	hlsl_sem_index u8
}

@[typedef]
pub struct C.sg_glsl_shader_uniform {
pub mut:
	@type       UniformType
	array_count u16
	glsl_name   &char = unsafe { nil }
}

// max_uniformblock_members is SG_MAX_UNIFORMBLOCK_MEMBERS.
pub const max_uniformblock_members = 16

// max_texture_sampler_pairs is SG_MAX_TEXTURE_SAMPLER_PAIRS.
pub const max_texture_sampler_pairs = 32

@[typedef]
pub struct C.sg_shader_uniform_block {
pub mut:
	stage             ShaderStage
	size              u32
	hlsl_register_b_n u8
	msl_buffer_n      u8
	layout            UniformLayout
	glsl_uniforms     [max_uniformblock_members]C.sg_glsl_shader_uniform
}

@[typedef]
pub struct C.sg_shader_texture_view {
pub mut:
	stage             ShaderStage
	image_type        ImageType
	sample_type       ImageSampleType
	multisampled      bool
	hlsl_register_t_n u8
	msl_texture_n     u8
}

@[typedef]
pub struct C.sg_shader_storage_buffer_view {
pub mut:
	stage             ShaderStage
	readonly          bool
	hlsl_register_t_n u8
	hlsl_register_u_n u8
	msl_buffer_n      u8
	glsl_binding_n    u8
}

@[typedef]
pub struct C.sg_shader_storage_image_view {
pub mut:
	stage             ShaderStage
	image_type        ImageType
	access_format     PixelFormat
	writeonly         bool
	hlsl_register_u_n u8
	msl_texture_n     u8
	glsl_binding_n    u8
}

@[typedef]
pub struct C.sg_shader_view {
pub mut:
	texture        C.sg_shader_texture_view
	storage_buffer C.sg_shader_storage_buffer_view
	storage_image  C.sg_shader_storage_image_view
}

@[typedef]
pub struct C.sg_mtl_shader_threads_per_threadgroup {
pub mut:
	x int
	y int
	z int
}

@[typedef]
pub struct C.sg_shader_sampler {
pub mut:
	stage             ShaderStage
	sampler_type      SamplerType
	hlsl_register_s_n u8
	msl_sampler_n     u8
}

@[typedef]
pub struct C.sg_shader_texture_sampler_pair {
pub mut:
	stage        ShaderStage
	view_slot    u8
	sampler_slot u8
	glsl_name    &char = unsafe { nil }
}

// C.sg_shader_desc describes a shader; render fills it from the shader
// variants the build generates (T10).
@[typedef]
pub struct C.sg_shader_desc {
pub mut:
	vertex_func           C.sg_shader_function
	fragment_func         C.sg_shader_function
	compute_func          C.sg_shader_function
	attrs                 [max_vertex_attributes]C.sg_shader_vertex_attr
	uniform_blocks        [max_uniformblock_bindslots]C.sg_shader_uniform_block
	views                 [max_view_bindslots]C.sg_shader_view
	samplers              [max_sampler_bindslots]C.sg_shader_sampler
	texture_sampler_pairs [max_texture_sampler_pairs]C.sg_shader_texture_sampler_pair
	// mtl_threads_per_threadgroup is a Metal compute shader's workgroup size.
	mtl_threads_per_threadgroup C.sg_mtl_shader_threads_per_threadgroup
	label                       &char = unsafe { nil }
}

// ShaderDesc describes a shader for `make_shader`.
pub type ShaderDesc = C.sg_shader_desc

@[typedef]
pub struct C.sg_vertex_buffer_layout_state {
pub mut:
	stride    int
	step_func VertexStep
	step_rate int
}

@[typedef]
pub struct C.sg_vertex_attr_state {
pub mut:
	buffer_index int
	offset       int
	format       VertexFormat
}

@[typedef]
pub struct C.sg_vertex_layout_state {
pub mut:
	buffers [max_vertexbuffer_bindslots]C.sg_vertex_buffer_layout_state
	attrs   [max_vertex_attributes]C.sg_vertex_attr_state
}

@[typedef]
pub struct C.sg_depth_state {
pub mut:
	pixel_format     PixelFormat
	compare          CompareFunc
	write_enabled    bool
	bias             f32
	bias_slope_scale f32
	bias_clamp       f32
}

@[typedef]
pub struct C.sg_stencil_face_state {
pub mut:
	compare       CompareFunc
	fail_op       StencilOp
	depth_fail_op StencilOp
	pass_op       StencilOp
}

@[typedef]
pub struct C.sg_stencil_state {
pub mut:
	enabled    bool
	front      C.sg_stencil_face_state
	back       C.sg_stencil_face_state
	read_mask  u8
	write_mask u8
	ref        u8
}

@[typedef]
pub struct C.sg_blend_state {
pub mut:
	enabled          bool
	src_factor_rgb   BlendFactor
	dst_factor_rgb   BlendFactor
	op_rgb           BlendOp
	src_factor_alpha BlendFactor
	dst_factor_alpha BlendFactor
	op_alpha         BlendOp
}

@[typedef]
pub struct C.sg_color_target_state {
pub mut:
	pixel_format PixelFormat
	write_mask   ColorMask
	blend        C.sg_blend_state
}

@[typedef]
pub struct C.sg_pipeline_desc {
pub mut:
	compute                   bool
	shader                    C.sg_shader
	layout                    C.sg_vertex_layout_state
	depth                     C.sg_depth_state
	stencil                   C.sg_stencil_state
	color_count               int
	colors                    [max_color_attachments]C.sg_color_target_state
	primitive_type            PrimitiveType
	index_type                IndexType
	cull_mode                 CullMode
	face_winding              FaceWinding
	sample_count              int
	blend_color               C.sg_color
	alpha_to_coverage_enabled bool
	label                     &char = unsafe { nil }
}

// PipelineDesc describes a pipeline for `make_pipeline`.
pub type PipelineDesc = C.sg_pipeline_desc

// --- queries ---------------------------------------------------------------

@[typedef]
pub struct C.sg_pixelformat_info {
pub:
	sample          bool
	filter          bool
	render          bool
	blend           bool
	msaa            bool
	depth           bool
	compressed      bool
	read            bool
	write           bool
	bytes_per_pixel int
}

// PixelformatInfo is what the device can do with a pixel format.
pub type PixelformatInfo = C.sg_pixelformat_info

@[typedef]
pub struct C.sg_features {
pub:
	origin_top_left                            bool
	image_clamp_to_border                      bool
	mrt_independent_blend_state                bool
	mrt_independent_write_mask                 bool
	compute                                    bool
	msaa_texture_bindings                      bool
	separate_buffer_types                      bool
	draw_base_vertex                           bool
	draw_base_instance                         bool
	dual_source_blending                       bool
	vertexformat_int10_n2                      bool
	copy_buffer_to_image_relaxed_buffer_type   bool
	copy_buffer_to_image_relaxed_bytes_per_row bool
	copy_image_to_image_relaxed_pixel_format   bool
	gl_texture_views                           bool
}

// Features are the capabilities of the active backend.
pub type Features = C.sg_features

@[typedef]
pub struct C.sg_limits {
pub:
	max_image_size_2d                      int
	max_image_size_cube                    int
	max_image_size_3d                      int
	max_image_size_array                   int
	max_image_array_layers                 int
	max_vertex_attrs                       int
	max_color_attachments                  int
	max_texture_bindings_per_stage         int
	max_storage_buffer_bindings_per_stage  int
	max_storage_image_bindings_per_stage   int
	gl_max_vertex_uniform_components       int
	gl_max_combined_texture_image_units    int
	d3d11_max_unordered_access_views       int
	vk_min_uniform_buffer_offset_alignment int
}

// Limits are the resource limits of the active backend.
pub type Limits = C.sg_limits

@[typedef]
pub struct C.sg_slot_info {
pub:
	state  ResourceState
	res_id u32
}

@[typedef]
pub struct C.sg_image_info {
pub:
	slot        C.sg_slot_info
	num_slots   int
	active_slot int
}

// ImageInfo is the backend-independent state of an image.
pub type ImageInfo = C.sg_image_info

@[typedef]
pub struct C.sg_buffer_info {
pub:
	slot        C.sg_slot_info
	num_slots   int
	active_slot int
}

// BufferInfo is the backend-independent state of a buffer.
pub type BufferInfo = C.sg_buffer_info

@[typedef]
pub struct C.sg_mtl_image_info {
pub:
	tex         [num_inflight_frames]voidptr // id<MTLTexture>
	active_slot int
}

// MtlImageInfo holds an image's Metal textures (readback, T14).
pub type MtlImageInfo = C.sg_mtl_image_info

@[typedef]
pub struct C.sg_d3d11_image_info {
pub:
	tex2d voidptr // ID3D11Texture2D*
	tex3d voidptr // ID3D11Texture3D*
	res   voidptr // ID3D11Resource*
}

// D3d11ImageInfo holds an image's D3D11 texture (readback, T14).
pub type D3d11ImageInfo = C.sg_d3d11_image_info

@[typedef]
pub struct C.sg_gl_image_info {
pub:
	tex         [num_inflight_frames]u32
	tex_target  u32
	active_slot int
}

// GlImageInfo holds an image's GL texture names (readback, T14).
pub type GlImageInfo = C.sg_gl_image_info

// --- writes ----------------------------------------------------------------

@[typedef]
pub struct C.sg_buffer_location {
pub mut:
	buffer C.sg_buffer
	offset uint
}

@[typedef]
pub struct C.sg_write_buffer_source {
pub mut:
	data   C.sg_range
	offset uint
}

@[typedef]
pub struct C.sg_write_buffer_desc {
pub mut:
	src  C.sg_write_buffer_source
	dst  C.sg_buffer_location
	size uint
}

// WriteBufferDesc describes a CPU write into a buffer.
pub type WriteBufferDesc = C.sg_write_buffer_desc

@[typedef]
pub struct C.sg_image_extent {
pub mut:
	width      int
	height     int
	num_slices int
}

@[typedef]
pub struct C.sg_image_location {
pub mut:
	image     C.sg_image
	mip_level int
	x         int
	y         int
	slice     int
}

@[typedef]
pub struct C.sg_write_image_source {
pub mut:
	data            C.sg_range
	offset          uint
	bytes_per_row   int
	bytes_per_slice int
}

@[typedef]
pub struct C.sg_write_image_desc {
pub mut:
	src  C.sg_write_image_source
	dst  C.sg_image_location
	size C.sg_image_extent
}

// WriteImageDesc describes a CPU write into an image region.
pub type WriteImageDesc = C.sg_write_image_desc
