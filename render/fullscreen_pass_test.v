module render

fn test_color_only_pass_accepts_cached_attachment_and_rejects_invalid_targets() {
	mut ctx := &RenderContext{}
	ctx.init_headless() or { panic(err) }
	defer { ctx.shutdown() }
	target := ctx.texture_cache.get(TextureDescriptor{
		width:  7
		height: 3
		format: .rgba16_float
		usage:  TextureUsages{ render_attachment: true }
	}) or { panic(err) }
	mut pass := begin_color_pass(target) or { panic(err) }
	pass.end()
	for descriptor in [
		TextureDescriptor{ width: 7, height: 3, sample_count: 4, usage: TextureUsages{ render_attachment: true } },
		TextureDescriptor{ width: 7, height: 3, format: .depth32_float, usage: TextureUsages{ render_attachment: true } },
		TextureDescriptor{ width: 7, height: 3 },
	] {
		if _ := begin_color_pass(Texture{ attachment_view: target.attachment_view, descriptor: descriptor }) {
			assert false, 'invalid color-only target accepted'
		}
	}
}
