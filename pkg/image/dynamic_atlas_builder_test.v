module image

fn filled(w u32, h u32, px [4]u8) Image {
	return Image.new_fill(w, h, px[..], .rgba8_unorm_srgb)
}

fn test_dynamic_atlas_places_padded_textures_and_copies_pixels() {
	mut atlas := filled(64, 64, [u8(0), 0, 0, 0]!)
	mut layout := TextureAtlasLayout{
		size: [u32(64), 64]!
	}
	mut b := DynamicTextureAtlasBuilder.new([u32(64), 64]!, 2)
	i0 := b.add_texture(mut layout, filled(10, 8, [u8(255), 0, 0, 255]!), mut atlas)!
	i1 := b.add_texture(mut layout, filled(10, 8, [u8(0), 255, 0, 255]!), mut atlas)!
	assert i0 == 0 && i1 == 1
	assert layout.textures[0] == [u32(2), 2, 12, 10]!
	assert layout.textures[1] == [u32(14), 2, 24, 10]!
	assert atlas.pixel_rgba8(2, 2) == [u8(255), 0, 0, 255]!
	assert atlas.pixel_rgba8(11, 9) == [u8(255), 0, 0, 255]!
	assert atlas.pixel_rgba8(12, 2) == [u8(0), 0, 0, 0]!
	assert atlas.pixel_rgba8(14, 2) == [u8(0), 255, 0, 255]!
	// A taller texture opens a new shelf below.
	b.add_texture(mut layout, filled(30, 20, [u8(0), 0, 255, 255]!), mut atlas)!
	assert layout.textures[2] == [u32(2), 12, 32, 32]!
}

fn test_dynamic_atlas_rejects_what_does_not_fit_or_mismatches() {
	mut atlas := filled(16, 16, [u8(0), 0, 0, 0]!)
	mut layout := TextureAtlasLayout{}
	mut b := DynamicTextureAtlasBuilder.new([u32(16), 16]!, 2)
	// 13 + 2 padding exceeds the 14-pixel allocation area.
	if _ := b.add_texture(mut layout, filled(13, 2, [u8(1), 1, 1, 1]!), mut atlas) {
		assert false
	}
	b.add_texture(mut layout, filled(12, 12, [u8(1), 1, 1, 1]!), mut atlas)!
	if _ := b.add_texture(mut layout, filled(1, 1, [u8(1), 1, 1, 1]!), mut atlas) {
		assert false
	}
	mut b2 := DynamicTextureAtlasBuilder.new([u32(16), 16]!, 0)
	if _ := b2.add_texture(mut layout, Image.new(2, 2, .r8_unorm), mut atlas) {
		assert false
	}
}
