module image

import compress.zlib
import encoding.binary
import volery.internal.zstd

// ktx2_file writes a KTX2 file: `levels` largest first, each already
// supercompressed with `scheme`; `sizes` are the uncompressed sizes.
fn ktx2_file(vk u32, w u32, h u32, layers u32, faces u32, scheme u32, levels [][]u8, sizes []int) []u8 {
	mut out := ktx2_identifier.clone()
	for v in [vk, 1, w, h, 0, layers, faces, u32(levels.len), scheme, 0, 0, 0, 0] {
		mut b := []u8{len: 4}
		binary.little_endian_put_u32(mut b, v)
		out << b
	}
	out << []u8{len: 16} // sgd offset and length
	mut offset := u64(80 + 24 * levels.len)
	for i, l in levels {
		for v in [offset, u64(l.len), u64(sizes[i])] {
			mut b := []u8{len: 8}
			binary.little_endian_put_u64(mut b, v)
			out << b
		}
		offset += u64(l.len)
	}
	for l in levels {
		out << l
	}
	return out
}

fn fill(n int, v u8) []u8 {
	return []u8{len: n, init: v}
}

fn test_ktx2_bc7_mips_and_zstd() {
	// 8×8 BC7 sRGB (vk 146) with mips 8, 4, 2, 1: 4, 1, 1, 1 blocks.
	raw := [fill(64, 1), fill(16, 2), fill(16, 3), fill(16, 4)]
	mut packed := [][]u8{}
	for l in raw {
		packed << zstd.compress(l, 3)!
	}
	file := ktx2_file(146, 8, 8, 0, 1, ktx2_scheme_zstd, packed, raw.map(it.len))
	img := ktx2_buffer_to_image(file, CompressedImageFormats.all(), true)!
	assert img.format == .bc7_rgba_unorm_srgb
	assert img.width == 8 && img.height == 8 && img.mip_level_count == 4
	assert img.data_order == .mip_major && img.data.len == img.expected_data_size()
	assert img.data[0] == 1 && img.data[64] == 2 && img.data[96] == 4
	// is_srgb false picks the linear form.
	assert ktx2_buffer_to_image(file, CompressedImageFormats.all(), false)!.format == .bc7_rgba_unorm
	// Without BC on the device: Bevy's error.
	ktx2_buffer_to_image(file, CompressedImageFormats{}, true) or {
		assert err.msg() == 'Format not supported by this GPU: bc7_rgba_unorm_srgb'
		return
	}
	assert false
}

fn test_ktx2_array_cube_zlib_and_rgb8() {
	// A 2×2 RGBA8 array of 3 layers, zlib.
	layer := fill(2 * 2 * 4 * 3, 9)
	file := ktx2_file(43, 2, 2, 3, 1, ktx2_scheme_zlib, [zlib.compress(layer)!], [layer.len])
	arr := ktx2_buffer_to_image(file, CompressedImageFormats.all(), true)!
	assert arr.depth == 3 && arr.view_dimension() == .d2_array && arr.data == layer
	// A cube map of RGB8, transcoded to RGBA8.
	rgb := fill(1 * 1 * 3 * 6, 7)
	cube := ktx2_buffer_to_image(ktx2_file(29, 1, 1, 0, 6, ktx2_scheme_none, [rgb], [rgb.len]),
		CompressedImageFormats.all(), false)!
	assert cube.depth == 6 && cube.view_dimension() == .cube && cube.format == .rgba8_unorm
	assert cube.data.len == 24 && cube.data[3] == 255 && cube.data[4] == 7
	// R8 sRGB is decoded to linear R8 (Bevy's transcode).
	r8 := ktx2_buffer_to_image(ktx2_file(15, 1, 1, 0, 1, 0, [[u8(188)]], [1]), CompressedImageFormats.all(),
		true)!
	assert r8.format == .r8_unorm && r8.data[0] == 128
	// Basis needs the transcoder.
	if _ := ktx2_buffer_to_image(ktx2_file(0, 4, 4, 0, 1, ktx2_scheme_basis_lz, [[u8(0)]],
		[1]), CompressedImageFormats.all(), true)
	{
		assert false
	}
	if _ := ktx2_buffer_to_image([u8(1), 2, 3], CompressedImageFormats.all(), true) {
		assert false
	}
}

// Bevy's `dds_skybox` test: a 4×4 DXT5 cube map.
fn test_dds_skybox() {
	buffer := [u8(0x44), 0x44, 0x53, 0x20, 0x7c, 0, 0, 0, 7, 0x10, 0x08, 0, 4, 0, 0, 0, 4, 0, 0,
		0, 0x10, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0x47, 0x49, 0x4d, 0x50, 0x2d, 0x44, 0x44, 0x53,
		0x5c, 0x09, 3, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
		0, 0, 0, 0, 0, 0, 0, 0, 0, 0x20, 0, 0, 0, 4, 0, 0, 0, 0x44, 0x58, 0x54, 0x35, 0, 0, 0,
		0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0x08, 0x10, 0, 0, 0, 0xfe, 0, 0, 0,
		0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0xff, 0xff, 0x49, 0x92, 0x24, 0x49, 0x92, 0x24, 0xda,
		0xd6, 0x2f, 0x5b, 0x8a, 0, 0xff, 0x55, 0xff, 0xff, 0x49, 0x92, 0x24, 0x49, 0x92, 0x24,
		0xd5, 0x84, 0x8e, 0x3a, 0xb7, 0, 0xaa, 0x55, 0xff, 0xff, 0x49, 0x92, 0x24, 0x49, 0x92,
		0x24, 0xf5, 0x94, 0x6f, 0x32, 0x57, 0xb7, 0x8b, 0, 0xff, 0xff, 0x49, 0x92, 0x24, 0x49,
		0x92, 0x24, 0x2c, 0x3a, 0x49, 0x19, 0x28, 0xf7, 0xd7, 0xbe, 0xff, 0xff, 0x49, 0x92, 0x24,
		0x49, 0x92, 0x24, 0x16, 0x95, 0xae, 0x42, 0xfc, 0, 0xaa, 0x55, 0xff, 0xff, 0x49, 0x92,
		0x24, 0x49, 0x92, 0x24, 0xd8, 0xad, 0xae, 0x42, 0xaf, 0x0a, 0xaa, 0x55]
	assert buffer.len == 224
	img := dds_buffer_to_image(buffer, CompressedImageFormats{ bc: true }, true)!
	assert img.format == .bc3_rgba_unorm_srgb
	assert img.width == 4 && img.height == 4 && img.depth == 6 && img.mip_level_count == 1
	assert img.view_dimension() == .cube
	assert img.data.len == img.expected_data_size()
}

fn dds_header(w u32, h u32, mips u32, fourcc_code u32, caps2 u32) []u8 {
	mut out := []u8{len: 128}
	put := fn [mut out] (o int, v u32) {
		binary.little_endian_put_u32_at(mut out, v, o)
	}
	put(0, dds_magic)
	put(4, 124)
	put(12, h)
	put(16, w)
	put(28, mips)
	put(76, 32)
	put(80, ddpf_fourcc)
	put(84, fourcc_code)
	put(112, caps2)
	return out
}

fn test_dds_dx10_array_and_srgb_bc1() {
	// DX10 header: BC7 unorm (98), a 2-layer array of 4×4 with one mip.
	mut file := dds_header(4, 4, 1, fourcc_dx10, 0)
	mut dx10 := []u8{len: 20}
	binary.little_endian_put_u32_at(mut dx10, 98, 0)
	binary.little_endian_put_u32_at(mut dx10, 3, 4)
	binary.little_endian_put_u32_at(mut dx10, 2, 12)
	file << dx10
	file << fill(32, 5)
	img := dds_buffer_to_image(file, CompressedImageFormats.all(), false)!
	assert img.format == .bc7_rgba_unorm && img.depth == 2 && img.view_dimension() == .d2_array

	// DXT1 loaded as sRGB: decoded to sRGB RGBA8 on the CPU. One solid red
	// block (565 red, both endpoints) with all indices 0.
	mut dxt1 := dds_header(4, 4, 1, fourcc_dxt1, 0)
	dxt1 << [u8(0x00), 0xF8, 0x00, 0xF8, 0, 0, 0, 0]
	red := dds_buffer_to_image(dxt1, CompressedImageFormats.all(), true)!
	assert red.format == .rgba8_unorm_srgb && red.data.len == 64
	assert red.data[0..4] == [u8(255), 0, 0, 255]
	assert dds_buffer_to_image(dxt1, CompressedImageFormats.all(), false)!.format == .bc1_rgba_unorm
}

fn test_bc2_decode() {
	// One BC2 block: alpha nibbles 0..15, colour white/black, indices 0.
	mut block := []u8{}
	for i in 0 .. 8 {
		block << u8((2 * i) | (2 * i + 1) << 4)
	}
	block << [u8(0xFF), 0xFF, 0x00, 0x00, 0, 0, 0, 0]
	img := decode_bc_image(Image{
		width:  4
		height: 4
		format: .bc2_rgba_unorm
		data:   block
	}, .rgba8_unorm_srgb)!
	assert img.data[3] == 0 && img.data[7] == 17 && img.data[63] == 255
	assert img.data[0..3] == [u8(255), 255, 255]
}

// A KTX2 file without a Vulkan format, its DFD giving the colour model.
fn ktx2_dfd_file(model u8, w u32, h u32, level []u8) []u8 {
	mut out := ktx2_file(0, w, h, 0, 1, ktx2_scheme_none, [level], [level.len])
	// Append a DFD (total size, then a basic block) and point the header at it.
	dfd_offset := out.len
	mut dfd := []u8{len: 4 + 24}
	binary.little_endian_put_u32_at(mut dfd, u32(dfd.len), 0)
	dfd[4 + 8] = model
	out << dfd
	binary.little_endian_put_u32_at(mut out, u32(dfd_offset), 48)
	binary.little_endian_put_u32_at(mut out, u32(dfd.len), 52)
	return out
}

fn test_ktx2_dfd_formats() {
	// ETC1S data is kept as ETC2 RGB8 where the device has ETC2.
	etc1s := ktx2_dfd_file(ktx2_color_model_etc1s, 4, 4, []u8{len: 8})
	img := ktx2_buffer_to_image(etc1s, CompressedImageFormats.all(), true)!
	assert img.format == .etc2_rgb8_unorm_srgb
	if _ := ktx2_buffer_to_image(etc1s, CompressedImageFormats{ bc: true }, true) {
		assert false, 'ETC1S without ETC2 must fail'
	}
	// UASTC goes through the transcoder (one 4×4 block).
	uastc := ktx2_dfd_file(ktx2_color_model_uastc, 4, 4, []u8{len: 16})
	$if volery_basis_universal ? {
		if u := ktx2_buffer_to_image(uastc, CompressedImageFormats{ bc: true }, false) {
			assert u.format == .bc7_rgba_unorm && u.data.len == 16
		}
	} $else {
		ktx2_buffer_to_image(uastc, CompressedImageFormats.all(), true) or {
			assert err.msg().contains('volery_basis_universal')
			return
		}
		assert false
	}
}
