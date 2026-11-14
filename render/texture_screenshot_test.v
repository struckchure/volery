module render

fn test_raw_numeric_capture_requires_unencoded_resolved_rgba8() ! {
	mut ctx := RenderContext{}
	texture := Texture{
		descriptor: TextureDescriptor{ width: 64, height: 32, format: .rgba8_unorm }
	}
	ctx.request_texture_screenshot(texture, 'numeric.png')!
	assert ctx.pending_texture_screenshots.len == 1
	assert ctx.pending_texture_screenshots[0].texture.descriptor.format == .rgba8_unorm
	for bad in [
		TextureDescriptor{ width: 64, height: 32, format: .rgba8_unorm_srgb },
		TextureDescriptor{ width: 64, height: 32, format: .rgba16_float },
		TextureDescriptor{ width: 64, height: 32, format: .rgba8_unorm, sample_count: 4 },
		TextureDescriptor{ width: 0, height: 0 },
	] {
		if _ := ctx.request_texture_screenshot(Texture{ descriptor: bad }, 'bad.png') {
			assert false
		}
	}
	assert ctx.pending_texture_screenshots.len == 1
}
