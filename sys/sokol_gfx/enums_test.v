module sokol_gfx

// Every mirrored enum value equals its C constant.

fn test_backend_matches_c() {
	assert int(Backend.glcore) == int(C.SG_BACKEND_GLCORE)
	assert int(Backend.gles3) == int(C.SG_BACKEND_GLES3)
	assert int(Backend.d3d11) == int(C.SG_BACKEND_D3D11)
	assert int(Backend.metal_ios) == int(C.SG_BACKEND_METAL_IOS)
	assert int(Backend.metal_macos) == int(C.SG_BACKEND_METAL_MACOS)
	assert int(Backend.metal_simulator) == int(C.SG_BACKEND_METAL_SIMULATOR)
	assert int(Backend.wgpu) == int(C.SG_BACKEND_WGPU)
	assert int(Backend.vulkan) == int(C.SG_BACKEND_VULKAN)
	assert int(Backend.dummy) == int(C.SG_BACKEND_DUMMY)
}

fn test_pixel_format_matches_c() {
	assert int(PixelFormat._default) == int(C._SG_PIXELFORMAT_DEFAULT)
	assert int(PixelFormat.none) == int(C.SG_PIXELFORMAT_NONE)
	assert int(PixelFormat.r8) == int(C.SG_PIXELFORMAT_R8)
	assert int(PixelFormat.r8sn) == int(C.SG_PIXELFORMAT_R8SN)
	assert int(PixelFormat.r8ui) == int(C.SG_PIXELFORMAT_R8UI)
	assert int(PixelFormat.r8si) == int(C.SG_PIXELFORMAT_R8SI)
	assert int(PixelFormat.r16) == int(C.SG_PIXELFORMAT_R16)
	assert int(PixelFormat.r16sn) == int(C.SG_PIXELFORMAT_R16SN)
	assert int(PixelFormat.r16ui) == int(C.SG_PIXELFORMAT_R16UI)
	assert int(PixelFormat.r16si) == int(C.SG_PIXELFORMAT_R16SI)
	assert int(PixelFormat.r16f) == int(C.SG_PIXELFORMAT_R16F)
	assert int(PixelFormat.rg8) == int(C.SG_PIXELFORMAT_RG8)
	assert int(PixelFormat.rg8sn) == int(C.SG_PIXELFORMAT_RG8SN)
	assert int(PixelFormat.rg8ui) == int(C.SG_PIXELFORMAT_RG8UI)
	assert int(PixelFormat.rg8si) == int(C.SG_PIXELFORMAT_RG8SI)
	assert int(PixelFormat.r32ui) == int(C.SG_PIXELFORMAT_R32UI)
	assert int(PixelFormat.r32si) == int(C.SG_PIXELFORMAT_R32SI)
	assert int(PixelFormat.r32f) == int(C.SG_PIXELFORMAT_R32F)
	assert int(PixelFormat.rg16) == int(C.SG_PIXELFORMAT_RG16)
	assert int(PixelFormat.rg16sn) == int(C.SG_PIXELFORMAT_RG16SN)
	assert int(PixelFormat.rg16ui) == int(C.SG_PIXELFORMAT_RG16UI)
	assert int(PixelFormat.rg16si) == int(C.SG_PIXELFORMAT_RG16SI)
	assert int(PixelFormat.rg16f) == int(C.SG_PIXELFORMAT_RG16F)
	assert int(PixelFormat.rgba8) == int(C.SG_PIXELFORMAT_RGBA8)
	assert int(PixelFormat.srgb8a8) == int(C.SG_PIXELFORMAT_SRGB8A8)
	assert int(PixelFormat.rgba8sn) == int(C.SG_PIXELFORMAT_RGBA8SN)
	assert int(PixelFormat.rgba8ui) == int(C.SG_PIXELFORMAT_RGBA8UI)
	assert int(PixelFormat.rgba8si) == int(C.SG_PIXELFORMAT_RGBA8SI)
	assert int(PixelFormat.bgra8) == int(C.SG_PIXELFORMAT_BGRA8)
	assert int(PixelFormat.sbgr8a8) == int(C.SG_PIXELFORMAT_SBGR8A8)
	assert int(PixelFormat.rgb10a2) == int(C.SG_PIXELFORMAT_RGB10A2)
	assert int(PixelFormat.rg11b10f) == int(C.SG_PIXELFORMAT_RG11B10F)
	assert int(PixelFormat.rgb9e5) == int(C.SG_PIXELFORMAT_RGB9E5)
	assert int(PixelFormat.rg32ui) == int(C.SG_PIXELFORMAT_RG32UI)
	assert int(PixelFormat.rg32si) == int(C.SG_PIXELFORMAT_RG32SI)
	assert int(PixelFormat.rg32f) == int(C.SG_PIXELFORMAT_RG32F)
	assert int(PixelFormat.rgba16) == int(C.SG_PIXELFORMAT_RGBA16)
	assert int(PixelFormat.rgba16sn) == int(C.SG_PIXELFORMAT_RGBA16SN)
	assert int(PixelFormat.rgba16ui) == int(C.SG_PIXELFORMAT_RGBA16UI)
	assert int(PixelFormat.rgba16si) == int(C.SG_PIXELFORMAT_RGBA16SI)
	assert int(PixelFormat.rgba16f) == int(C.SG_PIXELFORMAT_RGBA16F)
	assert int(PixelFormat.rgba32ui) == int(C.SG_PIXELFORMAT_RGBA32UI)
	assert int(PixelFormat.rgba32si) == int(C.SG_PIXELFORMAT_RGBA32SI)
	assert int(PixelFormat.rgba32f) == int(C.SG_PIXELFORMAT_RGBA32F)
	assert int(PixelFormat.depth) == int(C.SG_PIXELFORMAT_DEPTH)
	assert int(PixelFormat.depth_stencil) == int(C.SG_PIXELFORMAT_DEPTH_STENCIL)
	assert int(PixelFormat.bc1_rgba) == int(C.SG_PIXELFORMAT_BC1_RGBA)
	assert int(PixelFormat.bc2_rgba) == int(C.SG_PIXELFORMAT_BC2_RGBA)
	assert int(PixelFormat.bc3_rgba) == int(C.SG_PIXELFORMAT_BC3_RGBA)
	assert int(PixelFormat.bc3_srgba) == int(C.SG_PIXELFORMAT_BC3_SRGBA)
	assert int(PixelFormat.bc4_r) == int(C.SG_PIXELFORMAT_BC4_R)
	assert int(PixelFormat.bc4_rsn) == int(C.SG_PIXELFORMAT_BC4_RSN)
	assert int(PixelFormat.bc5_rg) == int(C.SG_PIXELFORMAT_BC5_RG)
	assert int(PixelFormat.bc5_rgsn) == int(C.SG_PIXELFORMAT_BC5_RGSN)
	assert int(PixelFormat.bc6h_rgbf) == int(C.SG_PIXELFORMAT_BC6H_RGBF)
	assert int(PixelFormat.bc6h_rgbuf) == int(C.SG_PIXELFORMAT_BC6H_RGBUF)
	assert int(PixelFormat.bc7_rgba) == int(C.SG_PIXELFORMAT_BC7_RGBA)
	assert int(PixelFormat.bc7_srgba) == int(C.SG_PIXELFORMAT_BC7_SRGBA)
	assert int(PixelFormat.etc2_rgb8) == int(C.SG_PIXELFORMAT_ETC2_RGB8)
	assert int(PixelFormat.etc2_srgb8) == int(C.SG_PIXELFORMAT_ETC2_SRGB8)
	assert int(PixelFormat.etc2_rgb8a1) == int(C.SG_PIXELFORMAT_ETC2_RGB8A1)
	assert int(PixelFormat.etc2_rgba8) == int(C.SG_PIXELFORMAT_ETC2_RGBA8)
	assert int(PixelFormat.etc2_srgb8a8) == int(C.SG_PIXELFORMAT_ETC2_SRGB8A8)
	assert int(PixelFormat.eac_r11) == int(C.SG_PIXELFORMAT_EAC_R11)
	assert int(PixelFormat.eac_r11sn) == int(C.SG_PIXELFORMAT_EAC_R11SN)
	assert int(PixelFormat.eac_rg11) == int(C.SG_PIXELFORMAT_EAC_RG11)
	assert int(PixelFormat.eac_rg11sn) == int(C.SG_PIXELFORMAT_EAC_RG11SN)
	assert int(PixelFormat.astc_4x4_rgba) == int(C.SG_PIXELFORMAT_ASTC_4x4_RGBA)
	assert int(PixelFormat.astc_4x4_srgba) == int(C.SG_PIXELFORMAT_ASTC_4x4_SRGBA)
}

fn test_resource_state_matches_c() {
	assert int(ResourceState.initial) == int(C.SG_RESOURCESTATE_INITIAL)
	assert int(ResourceState.alloc) == int(C.SG_RESOURCESTATE_ALLOC)
	assert int(ResourceState.unsealed) == int(C.SG_RESOURCESTATE_UNSEALED)
	assert int(ResourceState.valid) == int(C.SG_RESOURCESTATE_VALID)
	assert int(ResourceState.failed) == int(C.SG_RESOURCESTATE_FAILED)
	assert int(ResourceState.invalid) == int(C.SG_RESOURCESTATE_INVALID)
}

fn test_index_type_matches_c() {
	assert int(IndexType._default) == int(C._SG_INDEXTYPE_DEFAULT)
	assert int(IndexType.none) == int(C.SG_INDEXTYPE_NONE)
	assert int(IndexType.uint16) == int(C.SG_INDEXTYPE_UINT16)
	assert int(IndexType.uint32) == int(C.SG_INDEXTYPE_UINT32)
}

fn test_image_type_matches_c() {
	assert int(ImageType._default) == int(C._SG_IMAGETYPE_DEFAULT)
	assert int(ImageType._2d) == int(C.SG_IMAGETYPE_2D)
	assert int(ImageType.cube) == int(C.SG_IMAGETYPE_CUBE)
	assert int(ImageType._3d) == int(C.SG_IMAGETYPE_3D)
	assert int(ImageType.array) == int(C.SG_IMAGETYPE_ARRAY)
}

fn test_image_sample_type_matches_c() {
	assert int(ImageSampleType._default) == int(C._SG_IMAGESAMPLETYPE_DEFAULT)
	assert int(ImageSampleType.float) == int(C.SG_IMAGESAMPLETYPE_FLOAT)
	assert int(ImageSampleType.depth) == int(C.SG_IMAGESAMPLETYPE_DEPTH)
	assert int(ImageSampleType.sint) == int(C.SG_IMAGESAMPLETYPE_SINT)
	assert int(ImageSampleType.uint) == int(C.SG_IMAGESAMPLETYPE_UINT)
	assert int(ImageSampleType.unfilterable_float) == int(C.SG_IMAGESAMPLETYPE_UNFILTERABLE_FLOAT)
}

fn test_sampler_type_matches_c() {
	assert int(SamplerType._default) == int(C._SG_SAMPLERTYPE_DEFAULT)
	assert int(SamplerType.filtering) == int(C.SG_SAMPLERTYPE_FILTERING)
	assert int(SamplerType.nonfiltering) == int(C.SG_SAMPLERTYPE_NONFILTERING)
	assert int(SamplerType.comparison) == int(C.SG_SAMPLERTYPE_COMPARISON)
}

fn test_primitive_type_matches_c() {
	assert int(PrimitiveType._default) == int(C._SG_PRIMITIVETYPE_DEFAULT)
	assert int(PrimitiveType.points) == int(C.SG_PRIMITIVETYPE_POINTS)
	assert int(PrimitiveType.lines) == int(C.SG_PRIMITIVETYPE_LINES)
	assert int(PrimitiveType.line_strip) == int(C.SG_PRIMITIVETYPE_LINE_STRIP)
	assert int(PrimitiveType.triangles) == int(C.SG_PRIMITIVETYPE_TRIANGLES)
	assert int(PrimitiveType.triangle_strip) == int(C.SG_PRIMITIVETYPE_TRIANGLE_STRIP)
}

fn test_filter_matches_c() {
	assert int(Filter._default) == int(C._SG_FILTER_DEFAULT)
	assert int(Filter.nearest) == int(C.SG_FILTER_NEAREST)
	assert int(Filter.linear) == int(C.SG_FILTER_LINEAR)
}

fn test_wrap_matches_c() {
	assert int(Wrap._default) == int(C._SG_WRAP_DEFAULT)
	assert int(Wrap.repeat) == int(C.SG_WRAP_REPEAT)
	assert int(Wrap.clamp_to_edge) == int(C.SG_WRAP_CLAMP_TO_EDGE)
	assert int(Wrap.clamp_to_border) == int(C.SG_WRAP_CLAMP_TO_BORDER)
	assert int(Wrap.mirrored_repeat) == int(C.SG_WRAP_MIRRORED_REPEAT)
}

fn test_border_color_matches_c() {
	assert int(BorderColor._default) == int(C._SG_BORDERCOLOR_DEFAULT)
	assert int(BorderColor.transparent_black) == int(C.SG_BORDERCOLOR_TRANSPARENT_BLACK)
	assert int(BorderColor.opaque_black) == int(C.SG_BORDERCOLOR_OPAQUE_BLACK)
	assert int(BorderColor.opaque_white) == int(C.SG_BORDERCOLOR_OPAQUE_WHITE)
}

fn test_vertex_format_matches_c() {
	assert int(VertexFormat.invalid) == int(C.SG_VERTEXFORMAT_INVALID)
	assert int(VertexFormat.float) == int(C.SG_VERTEXFORMAT_FLOAT)
	assert int(VertexFormat.float2) == int(C.SG_VERTEXFORMAT_FLOAT2)
	assert int(VertexFormat.float3) == int(C.SG_VERTEXFORMAT_FLOAT3)
	assert int(VertexFormat.float4) == int(C.SG_VERTEXFORMAT_FLOAT4)
	assert int(VertexFormat.int) == int(C.SG_VERTEXFORMAT_INT)
	assert int(VertexFormat.int2) == int(C.SG_VERTEXFORMAT_INT2)
	assert int(VertexFormat.int3) == int(C.SG_VERTEXFORMAT_INT3)
	assert int(VertexFormat.int4) == int(C.SG_VERTEXFORMAT_INT4)
	assert int(VertexFormat.uint) == int(C.SG_VERTEXFORMAT_UINT)
	assert int(VertexFormat.uint2) == int(C.SG_VERTEXFORMAT_UINT2)
	assert int(VertexFormat.uint3) == int(C.SG_VERTEXFORMAT_UINT3)
	assert int(VertexFormat.uint4) == int(C.SG_VERTEXFORMAT_UINT4)
	assert int(VertexFormat.byte4) == int(C.SG_VERTEXFORMAT_BYTE4)
	assert int(VertexFormat.byte4n) == int(C.SG_VERTEXFORMAT_BYTE4N)
	assert int(VertexFormat.ubyte4) == int(C.SG_VERTEXFORMAT_UBYTE4)
	assert int(VertexFormat.ubyte4n) == int(C.SG_VERTEXFORMAT_UBYTE4N)
	assert int(VertexFormat.short2) == int(C.SG_VERTEXFORMAT_SHORT2)
	assert int(VertexFormat.short2n) == int(C.SG_VERTEXFORMAT_SHORT2N)
	assert int(VertexFormat.ushort2) == int(C.SG_VERTEXFORMAT_USHORT2)
	assert int(VertexFormat.ushort2n) == int(C.SG_VERTEXFORMAT_USHORT2N)
	assert int(VertexFormat.short4) == int(C.SG_VERTEXFORMAT_SHORT4)
	assert int(VertexFormat.short4n) == int(C.SG_VERTEXFORMAT_SHORT4N)
	assert int(VertexFormat.ushort4) == int(C.SG_VERTEXFORMAT_USHORT4)
	assert int(VertexFormat.ushort4n) == int(C.SG_VERTEXFORMAT_USHORT4N)
	assert int(VertexFormat.int10_n2) == int(C.SG_VERTEXFORMAT_INT10_N2)
	assert int(VertexFormat.uint10_n2) == int(C.SG_VERTEXFORMAT_UINT10_N2)
	assert int(VertexFormat.half2) == int(C.SG_VERTEXFORMAT_HALF2)
	assert int(VertexFormat.half4) == int(C.SG_VERTEXFORMAT_HALF4)
}

fn test_vertex_step_matches_c() {
	assert int(VertexStep._default) == int(C._SG_VERTEXSTEP_DEFAULT)
	assert int(VertexStep.vertex) == int(C.SG_VERTEXSTEP_PER_VERTEX)
	assert int(VertexStep.instance) == int(C.SG_VERTEXSTEP_PER_INSTANCE)
}

fn test_uniform_type_matches_c() {
	assert int(UniformType.invalid) == int(C.SG_UNIFORMTYPE_INVALID)
	assert int(UniformType.float) == int(C.SG_UNIFORMTYPE_FLOAT)
	assert int(UniformType.float2) == int(C.SG_UNIFORMTYPE_FLOAT2)
	assert int(UniformType.float3) == int(C.SG_UNIFORMTYPE_FLOAT3)
	assert int(UniformType.float4) == int(C.SG_UNIFORMTYPE_FLOAT4)
	assert int(UniformType.int) == int(C.SG_UNIFORMTYPE_INT)
	assert int(UniformType.int2) == int(C.SG_UNIFORMTYPE_INT2)
	assert int(UniformType.int3) == int(C.SG_UNIFORMTYPE_INT3)
	assert int(UniformType.int4) == int(C.SG_UNIFORMTYPE_INT4)
	assert int(UniformType.mat4) == int(C.SG_UNIFORMTYPE_MAT4)
}

fn test_uniform_layout_matches_c() {
	assert int(UniformLayout._default) == int(C._SG_UNIFORMLAYOUT_DEFAULT)
	assert int(UniformLayout.native) == int(C.SG_UNIFORMLAYOUT_NATIVE)
	assert int(UniformLayout.std140) == int(C.SG_UNIFORMLAYOUT_STD140)
}

fn test_cull_mode_matches_c() {
	assert int(CullMode._default) == int(C._SG_CULLMODE_DEFAULT)
	assert int(CullMode.none) == int(C.SG_CULLMODE_NONE)
	assert int(CullMode.front) == int(C.SG_CULLMODE_FRONT)
	assert int(CullMode.back) == int(C.SG_CULLMODE_BACK)
}

fn test_face_winding_matches_c() {
	assert int(FaceWinding._default) == int(C._SG_FACEWINDING_DEFAULT)
	assert int(FaceWinding.ccw) == int(C.SG_FACEWINDING_CCW)
	assert int(FaceWinding.cw) == int(C.SG_FACEWINDING_CW)
}

fn test_compare_func_matches_c() {
	assert int(CompareFunc._default) == int(C._SG_COMPAREFUNC_DEFAULT)
	assert int(CompareFunc.never) == int(C.SG_COMPAREFUNC_NEVER)
	assert int(CompareFunc.less) == int(C.SG_COMPAREFUNC_LESS)
	assert int(CompareFunc.equal) == int(C.SG_COMPAREFUNC_EQUAL)
	assert int(CompareFunc.less_equal) == int(C.SG_COMPAREFUNC_LESS_EQUAL)
	assert int(CompareFunc.greater) == int(C.SG_COMPAREFUNC_GREATER)
	assert int(CompareFunc.not_equal) == int(C.SG_COMPAREFUNC_NOT_EQUAL)
	assert int(CompareFunc.greater_equal) == int(C.SG_COMPAREFUNC_GREATER_EQUAL)
	assert int(CompareFunc.always) == int(C.SG_COMPAREFUNC_ALWAYS)
}

fn test_stencil_op_matches_c() {
	assert int(StencilOp._default) == int(C._SG_STENCILOP_DEFAULT)
	assert int(StencilOp.keep) == int(C.SG_STENCILOP_KEEP)
	assert int(StencilOp.zero) == int(C.SG_STENCILOP_ZERO)
	assert int(StencilOp.replace) == int(C.SG_STENCILOP_REPLACE)
	assert int(StencilOp.incr_clamp) == int(C.SG_STENCILOP_INCR_CLAMP)
	assert int(StencilOp.decr_clamp) == int(C.SG_STENCILOP_DECR_CLAMP)
	assert int(StencilOp.invert) == int(C.SG_STENCILOP_INVERT)
	assert int(StencilOp.incr_wrap) == int(C.SG_STENCILOP_INCR_WRAP)
	assert int(StencilOp.decr_wrap) == int(C.SG_STENCILOP_DECR_WRAP)
}

fn test_blend_factor_matches_c() {
	assert int(BlendFactor._default) == int(C._SG_BLENDFACTOR_DEFAULT)
	assert int(BlendFactor.zero) == int(C.SG_BLENDFACTOR_ZERO)
	assert int(BlendFactor.one) == int(C.SG_BLENDFACTOR_ONE)
	assert int(BlendFactor.src_color) == int(C.SG_BLENDFACTOR_SRC_COLOR)
	assert int(BlendFactor.one_minus_src_color) == int(C.SG_BLENDFACTOR_ONE_MINUS_SRC_COLOR)
	assert int(BlendFactor.src_alpha) == int(C.SG_BLENDFACTOR_SRC_ALPHA)
	assert int(BlendFactor.one_minus_src_alpha) == int(C.SG_BLENDFACTOR_ONE_MINUS_SRC_ALPHA)
	assert int(BlendFactor.dst_color) == int(C.SG_BLENDFACTOR_DST_COLOR)
	assert int(BlendFactor.one_minus_dst_color) == int(C.SG_BLENDFACTOR_ONE_MINUS_DST_COLOR)
	assert int(BlendFactor.dst_alpha) == int(C.SG_BLENDFACTOR_DST_ALPHA)
	assert int(BlendFactor.one_minus_dst_alpha) == int(C.SG_BLENDFACTOR_ONE_MINUS_DST_ALPHA)
	assert int(BlendFactor.src_alpha_saturated) == int(C.SG_BLENDFACTOR_SRC_ALPHA_SATURATED)
	assert int(BlendFactor.blend_color) == int(C.SG_BLENDFACTOR_BLEND_COLOR)
	assert int(BlendFactor.one_minus_blend_color) == int(C.SG_BLENDFACTOR_ONE_MINUS_BLEND_COLOR)
	assert int(BlendFactor.blend_alpha) == int(C.SG_BLENDFACTOR_BLEND_ALPHA)
	assert int(BlendFactor.one_minus_blend_alpha) == int(C.SG_BLENDFACTOR_ONE_MINUS_BLEND_ALPHA)
	assert int(BlendFactor.src1_color) == int(C.SG_BLENDFACTOR_SRC1_COLOR)
	assert int(BlendFactor.one_minus_src1_color) == int(C.SG_BLENDFACTOR_ONE_MINUS_SRC1_COLOR)
	assert int(BlendFactor.src1_alpha) == int(C.SG_BLENDFACTOR_SRC1_ALPHA)
	assert int(BlendFactor.one_minus_src1_alpha) == int(C.SG_BLENDFACTOR_ONE_MINUS_SRC1_ALPHA)
}

fn test_blend_op_matches_c() {
	assert int(BlendOp._default) == int(C._SG_BLENDOP_DEFAULT)
	assert int(BlendOp.add) == int(C.SG_BLENDOP_ADD)
	assert int(BlendOp.subtract) == int(C.SG_BLENDOP_SUBTRACT)
	assert int(BlendOp.reverse_subtract) == int(C.SG_BLENDOP_REVERSE_SUBTRACT)
	assert int(BlendOp.min) == int(C.SG_BLENDOP_MIN)
	assert int(BlendOp.max) == int(C.SG_BLENDOP_MAX)
}

fn test_color_mask_matches_c() {
	assert int(ColorMask._default) == int(C._SG_COLORMASK_DEFAULT)
	assert int(ColorMask.none) == int(C.SG_COLORMASK_NONE)
	assert int(ColorMask.r) == int(C.SG_COLORMASK_R)
	assert int(ColorMask.g) == int(C.SG_COLORMASK_G)
	assert int(ColorMask.rg) == int(C.SG_COLORMASK_RG)
	assert int(ColorMask.b) == int(C.SG_COLORMASK_B)
	assert int(ColorMask.rb) == int(C.SG_COLORMASK_RB)
	assert int(ColorMask.gb) == int(C.SG_COLORMASK_GB)
	assert int(ColorMask.rgb) == int(C.SG_COLORMASK_RGB)
	assert int(ColorMask.a) == int(C.SG_COLORMASK_A)
	assert int(ColorMask.ra) == int(C.SG_COLORMASK_RA)
	assert int(ColorMask.ga) == int(C.SG_COLORMASK_GA)
	assert int(ColorMask.rga) == int(C.SG_COLORMASK_RGA)
	assert int(ColorMask.ba) == int(C.SG_COLORMASK_BA)
	assert int(ColorMask.rba) == int(C.SG_COLORMASK_RBA)
	assert int(ColorMask.gba) == int(C.SG_COLORMASK_GBA)
	assert int(ColorMask.rgba) == int(C.SG_COLORMASK_RGBA)
}

fn test_load_action_matches_c() {
	assert int(LoadAction._default) == int(C._SG_LOADACTION_DEFAULT)
	assert int(LoadAction.clear) == int(C.SG_LOADACTION_CLEAR)
	assert int(LoadAction.load) == int(C.SG_LOADACTION_LOAD)
	assert int(LoadAction.dontcare) == int(C.SG_LOADACTION_DONTCARE)
}

fn test_store_action_matches_c() {
	assert int(StoreAction._default) == int(C._SG_STOREACTION_DEFAULT)
	assert int(StoreAction.store) == int(C.SG_STOREACTION_STORE)
	assert int(StoreAction.dontcare) == int(C.SG_STOREACTION_DONTCARE)
}

fn test_pass_state_matches_c() {
	assert int(PassState.none) == int(C.SG_PASSSTATE_NONE)
	assert int(PassState.render) == int(C.SG_PASSSTATE_RENDER)
	assert int(PassState.compute) == int(C.SG_PASSSTATE_COMPUTE)
}

fn test_view_type_matches_c() {
	assert int(ViewType.invalid) == int(C.SG_VIEWTYPE_INVALID)
	assert int(ViewType.storagebuffer) == int(C.SG_VIEWTYPE_STORAGEBUFFER)
	assert int(ViewType.storageimage) == int(C.SG_VIEWTYPE_STORAGEIMAGE)
	assert int(ViewType.texture) == int(C.SG_VIEWTYPE_TEXTURE)
	assert int(ViewType.colorattachment) == int(C.SG_VIEWTYPE_COLORATTACHMENT)
	assert int(ViewType.resolveattachment) == int(C.SG_VIEWTYPE_RESOLVEATTACHMENT)
	assert int(ViewType.depthstencilattachment) == int(C.SG_VIEWTYPE_DEPTHSTENCILATTACHMENT)
}

fn test_shader_stage_matches_c() {
	assert int(ShaderStage.none) == int(C.SG_SHADERSTAGE_NONE)
	assert int(ShaderStage.vertex) == int(C.SG_SHADERSTAGE_VERTEX)
	assert int(ShaderStage.fragment) == int(C.SG_SHADERSTAGE_FRAGMENT)
	assert int(ShaderStage.compute) == int(C.SG_SHADERSTAGE_COMPUTE)
}

fn test_shader_attr_base_type_matches_c() {
	assert int(ShaderAttrBaseType.undefined) == int(C.SG_SHADERATTRBASETYPE_UNDEFINED)
	assert int(ShaderAttrBaseType.float) == int(C.SG_SHADERATTRBASETYPE_FLOAT)
	assert int(ShaderAttrBaseType.sint) == int(C.SG_SHADERATTRBASETYPE_SINT)
	assert int(ShaderAttrBaseType.uint) == int(C.SG_SHADERATTRBASETYPE_UINT)
}
