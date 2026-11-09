// Mirrors of the sokol_gfx.h enums at the pinned commit (thirdparty/sokol/PIN).
// `enums_test.v` checks every value against its C constant, so a re-pin
// that changes an enum fails there. `_default` is sokol's zero value,
// meaning "use the default". Names drop the C prefix (`SG_PIXELFORMAT_`).
module sokol_gfx

// Backend is C.sg_backend.
pub enum Backend {
	glcore
	gles3
	d3d11
	metal_ios
	metal_macos
	metal_simulator
	wgpu
	vulkan
	dummy
}

// PixelFormat is C.sg_pixel_format.
pub enum PixelFormat {
	_default
	none
	r8
	r8sn
	r8ui
	r8si
	r16
	r16sn
	r16ui
	r16si
	r16f
	rg8
	rg8sn
	rg8ui
	rg8si
	r32ui
	r32si
	r32f
	rg16
	rg16sn
	rg16ui
	rg16si
	rg16f
	rgba8
	srgb8a8
	rgba8sn
	rgba8ui
	rgba8si
	bgra8
	sbgr8a8
	rgb10a2
	rg11b10f
	rgb9e5
	rg32ui
	rg32si
	rg32f
	rgba16
	rgba16sn
	rgba16ui
	rgba16si
	rgba16f
	rgba32ui
	rgba32si
	rgba32f
	depth
	depth_stencil
	bc1_rgba
	bc2_rgba
	bc3_rgba
	bc3_srgba
	bc4_r
	bc4_rsn
	bc5_rg
	bc5_rgsn
	bc6h_rgbf
	bc6h_rgbuf
	bc7_rgba
	bc7_srgba
	etc2_rgb8
	etc2_srgb8
	etc2_rgb8a1
	etc2_rgba8
	etc2_srgb8a8
	eac_r11
	eac_r11sn
	eac_rg11
	eac_rg11sn
	astc_4x4_rgba
	astc_4x4_srgba
}

// ResourceState is C.sg_resource_state.
pub enum ResourceState {
	initial
	alloc
	unsealed
	valid
	failed
	invalid
}

// IndexType is C.sg_index_type.
pub enum IndexType {
	_default
	none
	uint16
	uint32
}

// ImageType is C.sg_image_type.
pub enum ImageType {
	_default
	_2d
	cube
	_3d
	array
}

// ImageSampleType is C.sg_image_sample_type.
pub enum ImageSampleType {
	_default
	float
	depth
	sint
	uint
	unfilterable_float
}

// SamplerType is C.sg_sampler_type.
pub enum SamplerType {
	_default
	filtering
	nonfiltering
	comparison
}

// PrimitiveType is C.sg_primitive_type.
pub enum PrimitiveType {
	_default
	points
	lines
	line_strip
	triangles
	triangle_strip
}

// Filter is C.sg_filter.
pub enum Filter {
	_default
	nearest
	linear
}

// Wrap is C.sg_wrap.
pub enum Wrap {
	_default
	repeat
	clamp_to_edge
	clamp_to_border
	mirrored_repeat
}

// BorderColor is C.sg_border_color.
pub enum BorderColor {
	_default
	transparent_black
	opaque_black
	opaque_white
}

// VertexFormat is C.sg_vertex_format.
pub enum VertexFormat {
	invalid
	float
	float2
	float3
	float4
	int
	int2
	int3
	int4
	uint
	uint2
	uint3
	uint4
	byte4
	byte4n
	ubyte4
	ubyte4n
	short2
	short2n
	ushort2
	ushort2n
	short4
	short4n
	ushort4
	ushort4n
	int10_n2
	uint10_n2
	half2
	half4
}

// VertexStep is C.sg_vertex_step.
pub enum VertexStep {
	_default
	vertex
	instance
}

// UniformType is C.sg_uniform_type.
pub enum UniformType {
	invalid
	float
	float2
	float3
	float4
	int
	int2
	int3
	int4
	mat4
}

// UniformLayout is C.sg_uniform_layout.
pub enum UniformLayout {
	_default
	native
	std140
}

// CullMode is C.sg_cull_mode.
pub enum CullMode {
	_default
	none
	front
	back
}

// FaceWinding is C.sg_face_winding.
pub enum FaceWinding {
	_default
	ccw
	cw
}

// CompareFunc is C.sg_compare_func.
pub enum CompareFunc {
	_default
	never
	less
	equal
	less_equal
	greater
	not_equal
	greater_equal
	always
}

// StencilOp is C.sg_stencil_op.
pub enum StencilOp {
	_default
	keep
	zero
	replace
	incr_clamp
	decr_clamp
	invert
	incr_wrap
	decr_wrap
}

// BlendFactor is C.sg_blend_factor.
pub enum BlendFactor {
	_default
	zero
	one
	src_color
	one_minus_src_color
	src_alpha
	one_minus_src_alpha
	dst_color
	one_minus_dst_color
	dst_alpha
	one_minus_dst_alpha
	src_alpha_saturated
	blend_color
	one_minus_blend_color
	blend_alpha
	one_minus_blend_alpha
	src1_color
	one_minus_src1_color
	src1_alpha
	one_minus_src1_alpha
}

// BlendOp is C.sg_blend_op.
pub enum BlendOp {
	_default
	add
	subtract
	reverse_subtract
	min
	max
}

// ColorMask is C.sg_color_mask.
pub enum ColorMask {
	_default
	none = 16
	r    = 1
	g
	rg
	b
	rb
	gb
	rgb
	a
	ra
	ga
	rga
	ba
	rba
	gba
	rgba
}

// LoadAction is C.sg_load_action.
pub enum LoadAction {
	_default
	clear
	load
	dontcare
}

// StoreAction is C.sg_store_action.
pub enum StoreAction {
	_default
	store
	dontcare
}

// PassState is C.sg_pass_state.
pub enum PassState {
	none
	render
	compute
}

// ViewType is C.sg_view_type.
pub enum ViewType {
	invalid
	storagebuffer
	storageimage
	texture
	colorattachment
	resolveattachment
	depthstencilattachment
}

// ShaderStage is C.sg_shader_stage.
pub enum ShaderStage {
	none
	vertex
	fragment
	compute
}

// ShaderAttrBaseType is C.sg_shader_attr_base_type.
pub enum ShaderAttrBaseType {
	undefined
	float
	sint
	uint
}
