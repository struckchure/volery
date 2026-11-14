module image

fn test_atlas_shelves_padding_pixels_and_determinism() {
	// Unequal heights force a second shelf and leave unused zero-filled space.
	images := [
		Image{ width: 2, height: 2, format: .r8_unorm, data: [u8(1), 2, 3, 4] },
		Image{ width: 1, height: 1, format: .r8_unorm, data: [u8(5)] },
		Image{ width: 2, height: 1, format: .r8_unorm, data: [u8(6), 7] },
	]
	b := TextureAtlasBuilder{ max_size: [u32(7), 8]!, padding: [u32(1), 1]!, format: .r8_unorm }
	out, layout := b.build(images)!
	again, again_layout := b.build(images)!
	assert out == again
	assert layout == again_layout
	assert layout.size == [u32(7), 7]!
	assert out.width == 7 && out.height == 7
	assert layout.textures == [[u32(1), 1, 3, 3]!, [u32(5), 1, 6, 2]!, [u32(1), 5, 3, 6]!]
	mut expected := []u8{len: 49}
	expected[8] = 1
	expected[9] = 2
	expected[15] = 3
	expected[16] = 4
	expected[12] = 5
	expected[36] = 6
	expected[37] = 7
	assert out.data == expected
	for i, r in layout.textures {
		assert r[0] < r[2] && r[1] < r[3]
		assert r[2] <= out.width && r[3] <= out.height
		for other in layout.textures[i + 1..] {
			assert r[2] <= other[0] || other[2] <= r[0] || r[3] <= other[1] || other[3] <= r[1]
		}
	}
}

fn test_atlas_copies_all_formats_without_conversion() {
	for format in [TextureFormat.r8_unorm, .rgba8_unorm, .rgba8_unorm_srgb, .rgba32_float] {
		pixels := []u8{len: 2 * format.bytes_per_pixel(), init: u8(index + 1)}
		im := Image{ width: 1, height: 2, format: format, data: pixels }
		out, l := (TextureAtlasBuilder{ format: format }).build([im])!
		assert out.data == pixels
		assert out.format == format
		assert l.textures == [[u32(0), 0, 1, 2]!]
		assert im.data == pixels
	}
}

fn test_atlas_rejects_invalid_buffers_formats_bounds_and_overflow() {
	b := TextureAtlasBuilder{ max_size: [u32(4), 4]!, format: .r8_unorm }
	for inputs in [[]Image{}, [Image{}], [Image.new(1, 1, .rgba8_unorm)],
		[Image{ width: 2, height: 2, format: .r8_unorm, data: [u8(1)] }],
		[Image{ width: 1, height: 1, format: .r8_unorm, data: [u8(1), 2] }],
		[Image.new(5, 1, .r8_unorm)], [Image.new(4, 3, .r8_unorm), Image.new(1, 2, .r8_unorm)],
		[Image{ width: 0xffffffff, height: 0xffffffff, format: .r8_unorm }]] {
		if _, _ := b.build(inputs) {
			assert false, 'invalid atlas input must fail'
		}
	}
	for builder in [
		TextureAtlasBuilder{ max_size: [u32(0), 4]!, format: .r8_unorm },
		TextureAtlasBuilder{ padding: [u32(0xffffffff), 0]!, format: .r8_unorm },
		TextureAtlasBuilder{ max_size: [u32(0xffffffff), 0xffffffff]!, padding: [u32(100000), 100000]!, format: .r8_unorm },
	] {
		if _, _ := builder.build([Image.new(1, 1, .r8_unorm)]) {
			assert false, 'invalid canvas or padding must fail'
		}
	}
}
