module image

// Image tests (adapted from Bevy's `bevy_image` image.rs and own codec
// fixtures).

fn test_new_fill_and_pixel() {
	img := Image.new_fill(2, 2, [u8(1), 2, 3, 4], .rgba8_unorm_srgb)
	assert img.pixel_rgba8(1, 1) == [u8(1), 2, 3, 4]!
	assert img.aspect_ratio() == 1
}

fn test_png_round_trip() {
	mut img := Image.new(3, 2, .rgba8_unorm)
	for i in 0 .. img.data.len {
		img.data[i] = u8(i * 7)
	}
	bytes := encode_png(&img)!
	back := decode(bytes, .png, false)!
	assert back.width == 3 && back.height == 2
	assert back.data == img.data
}

fn test_tga_uncompressed_bottom_up() {
	// 2x1, 24-bit, bottom-left origin: pixels stored BGR.
	mut b := []u8{len: 18}
	b[2] = 2
	b[12] = 2
	b[14] = 1
	b[16] = 24
	b << [u8(3), 2, 1, 6, 5, 4]
	img := decode_tga(b)!
	assert img.data == [u8(1), 2, 3, 255, 4, 5, 6, 255]
}

fn test_qoi() {
	// 2x1: one QOI_OP_RGB pixel, then a run of 1.
	mut b := 'qoif'.bytes()
	b << [u8(0), 0, 0, 2, 0, 0, 0, 1, 4, 0]
	b << [u8(0xfe), 10, 20, 30]
	b << [u8(0xc0)]
	b << [u8(0), 0, 0, 0, 0, 0, 0, 1]
	img := decode_qoi(b)!
	assert img.data == [u8(10), 20, 30, 255, 10, 20, 30, 255]
}

fn test_hdr_flat() {
	mut b := '#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y 1 +X 1\n'.bytes()
	b << [u8(128), 64, 0, 129]
	img := decode_hdr(b)!
	assert img.format == .rgba32_float
	assert img.data.len == 16
}

fn test_format_from_extension() {
	assert ImageFormat.from_extension('JPG')? == .jpeg
	assert ImageFormat.from_extension('xyz') == none
}

fn test_atlas_grid() {
	l := TextureAtlasLayout.from_grid([u32(16), 16]!, 4, 2, none, none)
	assert l.len() == 8
	assert l.size == [u32(64), 32]!
}
