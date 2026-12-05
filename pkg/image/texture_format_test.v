module image

fn test_block_sizes() {
	assert TextureFormat.rgba8_unorm.surface_size(3, 5) == 60
	assert TextureFormat.rgba16_float.block_copy_size() == 8
	// BC1 is 8 bytes per 4×4 block, BC7 16; partial blocks count whole.
	assert TextureFormat.bc1_rgba_unorm.surface_size(8, 8) == 32
	assert TextureFormat.bc7_rgba_unorm_srgb.surface_size(5, 5) == 64
	assert TextureFormat.astc_4x4_unorm.surface_size(1, 1) == 16
	assert TextureFormat.bc7_rgba_unorm.bytes_per_pixel() == 0
	assert TextureFormat.bc7_rgba_unorm_srgb.is_srgb() && !TextureFormat.bc7_rgba_unorm.is_srgb()
	assert TextureFormat.bc6h_rgb_ufloat.is_bc() && TextureFormat.eac_rg11_snorm.is_etc2()
	assert TextureFormat.astc_4x4_unorm.is_astc() && !TextureFormat.rgba32_float.is_compressed()
}

fn test_compressed_image_formats() {
	c := CompressedImageFormats{
		bc: true
	}
	assert c.supports(.bc7_rgba_unorm) && c.supports(.rgba8_unorm)
	assert !c.supports(.astc_4x4_unorm) && !c.supports(.etc2_rgba8_unorm)
	assert CompressedImageFormats.all().supports(.eac_r11_unorm)
}

fn test_mips_and_layers() {
	// A BC7 256×256 image with its full chain: 256, 128, …, 1.
	mut img := Image{
		width:           256
		height:          256
		format:          .bc7_rgba_unorm
		mip_level_count: 9
	}
	assert img.mip_level_size(0) == 65536
	assert img.mip_level_size(8) == 16 // one block for 1×1
	assert img.expected_data_size() == 65536 + 16384 + 4096 + 1024 + 256 + 64 + 16 + 16 + 16
	w, h, _ := img.mip_size(3)
	assert w == 32 && h == 32

	// Layer-major data reorders to mip-major: two layers of 2×1 RGBA8
	// with two mips (2×1, then 1×1).
	mut arr := Image{
		width:           2
		height:          1
		depth:           2
		format:          .rgba8_unorm
		mip_level_count: 2
	}
	// layer 0: mip0 = A A, mip1 = B; layer 1: mip0 = C C, mip1 = D.
	a, b, c, d := [u8(1), 1, 1, 1], [u8(2), 2, 2, 2], [u8(3), 3, 3, 3], [u8(4), 4, 4, 4]
	arr.data << a
	arr.data << a
	arr.data << b
	arr.data << c
	arr.data << c
	arr.data << d
	mut want := []u8{}
	want << a
	want << a
	want << c
	want << c
	want << b
	want << d
	assert arr.mip_major_data()! == want
	arr.data_order = .mip_major
	assert arr.mip_major_data()! == arr.data
	assert arr.view_dimension() == .d2_array
	arr.data = [u8(0)]
	if _ := arr.mip_major_data() {
		assert false, 'a wrong data size must fail'
	}
}

fn test_reinterpret_stacked_2d_as_array() {
	mut img := Image.new(4, 12, .rgba8_unorm_srgb)
	img.reinterpret_stacked_2d_as_array(3)!
	assert img.width == 4 && img.height == 4 && img.depth == 3
	assert img.view_dimension() == .d2_array
	assert img.expected_data_size() == img.data.len
	mut odd := Image.new(4, 10, .rgba8_unorm_srgb)
	if _ := odd.reinterpret_stacked_2d_as_array(3) {
		assert false, 'a height that is not a multiple of the layers must fail'
	}
}
