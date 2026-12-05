module image

import volery.pkg.reflect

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

fn test_array_layouts() {
	// A 4×2 grid of 1×1 RGBA8 tiles, numbered row by row.
	mut grid := Image.new(4, 2, .rgba8_unorm)
	for i in 0 .. 8 {
		grid.data[i * 4] = u8(i)
	}
	arr := ImageArrayLayout{
		kind:    .grid_count
		columns: 4
		rows:    2
	}.apply(grid)!
	assert arr.width == 1 && arr.height == 1 && arr.depth == 8
	for i in 0 .. 8 {
		assert arr.data[i * 4] == u8(i)
	}
	sized := ImageArrayLayout{
		kind:        .grid_size
		tile_width:  2
		tile_height: 1
	}.apply(grid)!
	assert sized.width == 2 && sized.depth == 4 && sized.data[4] == 1 && sized.data[8] == 2
	stacked := ImageArrayLayout{
		kind:   .row_height
		pixels: 1
	}.apply(grid)!
	assert stacked.depth == 2 && stacked.width == 4

	// Bevy's `.meta` form round-trips.
	s := ImageLoaderSettings{
		array_layout: ImageArrayLayout{
			kind: .row_count
			rows: 4
		}
	}
	text := s.to_ron().to_ron_with('    ')
	assert text.contains('array_layout: Some(RowCount(')
	mut back := ImageLoaderSettings{}
	back.from_ron(s.to_ron())!
	l := back.array_layout?
	assert l.kind == .row_count && l.rows == 4
	assert ImageLoaderSettings{}.to_ron().to_ron_with('    ').contains('array_layout: None')
}

fn test_texture_format_setting() {
	assert TextureFormat.r8_unorm.wgpu_name() == 'r8unorm'
	assert TextureFormat.rgba8_unorm_srgb.wgpu_name() == 'rgba8unorm-srgb'
	assert TextureFormat.from_wgpu_name('bc7-rgba-unorm-srgb')! == .bc7_rgba_unorm_srgb
	assert TextureFormat.from_wgpu_name('r8unorm')! == .r8_unorm
	mut s := ImageLoaderSettings{}
	s.from_ron(reflect.parse_ron('(texture_format: Some("r8unorm"))')!)!
	assert s.texture_format? == .r8_unorm
	img := Image.new_fill(2, 1, [u8(9), 8, 7, 255], .rgba8_unorm)
	r8 := img.with_texture_format(.r8_unorm)!
	assert r8.data == [u8(9), 9] && r8.format == .r8_unorm
	assert img.with_texture_format(.rgba8_unorm_srgb)!.data == img.data
	if _ := img.with_texture_format(.rgba32_float) {
		assert false
	}
}
