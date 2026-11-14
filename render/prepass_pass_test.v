module render

fn test_prepass_facade_accepts_matching_hdr_normal_and_depth_targets() ! {
	mut ctx := RenderContext{}
	ctx.init_headless()!
	defer { ctx.shutdown() }
	depth := create_texture(TextureDescriptor{
		width:  16
		height: 8
		format: .depth32_float
		usage:  TextureUsages{ render_attachment: true }
	}, [])!
	defer { depth.destroy() }
	normal := create_texture(TextureDescriptor{
		width:  16
		height: 8
		format: .rgba16_float
		usage:  TextureUsages{ render_attachment: true }
	}, [])!
	defer { normal.destroy() }
	mut depth_only := begin_prepass_pass(depth, none)!
	depth_only.end()
	mut with_normal := begin_prepass_pass(depth, normal)!
	with_normal.end()
	// Distinct depth-copy target proves attachment/sampling identities differ.
	depth_copy := create_texture(TextureDescriptor{
		width:  16
		height: 8
		format: .depth32_float
		usage:  TextureUsages{ render_attachment: true }
	}, [])!
	defer { depth_copy.destroy() }
	assert depth_copy.image.id != depth.image.id
	assert depth_copy.view.id != depth.view.id
}

fn test_prepass_facade_rejects_color_as_depth_and_mismatched_extents() ! {
	mut ctx := RenderContext{}
	ctx.init_headless()!
	defer { ctx.shutdown() }
	color := create_texture(TextureDescriptor{
		width:  8
		height: 8
		format: .rgba16_float
		usage:  TextureUsages{ render_attachment: true }
	}, [])!
	defer { color.destroy() }
	if _ := begin_prepass_pass(color, none) {
		assert false
	}
	depth := create_texture(TextureDescriptor{
		width:  16
		height: 8
		format: .depth32_float
		usage:  TextureUsages{ render_attachment: true }
	}, [])!
	defer { depth.destroy() }
	if _ := begin_prepass_pass(depth, color) {
		assert false
	}
}
