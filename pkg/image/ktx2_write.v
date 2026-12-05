module image

import encoding.binary
import volery.internal.zstd

// Writing KTX2 (the container of `CompressedImageSaver`, as Bevy's `ctt`
// writes it): the header, the level index, a basic data format descriptor
// and the levels, smallest first in the file, each zstd-compressed when
// `zstd_level` is not negative (0 is zstd's default level).

// ktx2_vk_of maps a format back to its Vulkan format (0 when none).
fn ktx2_vk_of(f TextureFormat) u32 {
	return match f {
		.r8_unorm { 9 }
		.r8_snorm { 10 }
		.r8_uint { 13 }
		.r8_sint { 14 }
		.rg8_unorm { 16 }
		.rg8_snorm { 17 }
		.rg8_uint { 20 }
		.rg8_sint { 21 }
		.rgba8_unorm { 37 }
		.rgba8_snorm { 38 }
		.rgba8_uint { 41 }
		.rgba8_sint { 42 }
		.rgba8_unorm_srgb { 43 }
		.bgra8_unorm { 44 }
		.bgra8_unorm_srgb { 50 }
		.rgb10a2_unorm { 64 }
		.r16_unorm { 70 }
		.r16_snorm { 71 }
		.r16_uint { 74 }
		.r16_sint { 75 }
		.r16_float { 76 }
		.rg16_unorm { 77 }
		.rg16_snorm { 78 }
		.rg16_uint { 81 }
		.rg16_sint { 82 }
		.rg16_float { 83 }
		.rgba16_unorm { 91 }
		.rgba16_snorm { 92 }
		.rgba16_uint { 95 }
		.rgba16_sint { 96 }
		.rgba16_float { 97 }
		.r32_uint { 98 }
		.r32_sint { 99 }
		.r32_float { 100 }
		.rg32_uint { 101 }
		.rg32_sint { 102 }
		.rg32_float { 103 }
		.rgba32_uint { 107 }
		.rgba32_sint { 108 }
		.rgba32_float { 109 }
		.rg11b10_ufloat { 122 }
		.rgb9e5_ufloat { 123 }
		.bc1_rgba_unorm { 133 }
		.bc2_rgba_unorm { 135 }
		.bc3_rgba_unorm { 137 }
		.bc3_rgba_unorm_srgb { 138 }
		.bc4_r_unorm { 139 }
		.bc4_r_snorm { 140 }
		.bc5_rg_unorm { 141 }
		.bc5_rg_snorm { 142 }
		.bc6h_rgb_ufloat { 143 }
		.bc6h_rgb_float { 144 }
		.bc7_rgba_unorm { 145 }
		.bc7_rgba_unorm_srgb { 146 }
		.etc2_rgb8_unorm { 147 }
		.etc2_rgb8_unorm_srgb { 148 }
		.etc2_rgb8a1_unorm { 149 }
		.etc2_rgba8_unorm { 151 }
		.etc2_rgba8_unorm_srgb { 152 }
		.eac_r11_unorm { 153 }
		.eac_r11_snorm { 154 }
		.eac_rg11_unorm { 155 }
		.eac_rg11_snorm { 156 }
		.astc_4x4_unorm { 157 }
		.astc_4x4_unorm_srgb { 158 }
	}
}

// ktx2_color_model returns the DFD colour model (Khronos Data Format):
// RGBSDA for uncompressed formats, the block model otherwise.
fn ktx2_color_model(f TextureFormat) u8 {
	return match f {
		.bc1_rgba_unorm { 128 }
		.bc2_rgba_unorm { 129 }
		.bc3_rgba_unorm, .bc3_rgba_unorm_srgb { 130 }
		.bc4_r_unorm, .bc4_r_snorm { 131 }
		.bc5_rg_unorm, .bc5_rg_snorm { 132 }
		.bc6h_rgb_ufloat, .bc6h_rgb_float { 133 }
		.bc7_rgba_unorm, .bc7_rgba_unorm_srgb { 134 }
		.etc2_rgb8_unorm, .etc2_rgb8_unorm_srgb, .etc2_rgb8a1_unorm, .etc2_rgba8_unorm,
		.etc2_rgba8_unorm_srgb, .eac_r11_unorm, .eac_r11_snorm, .eac_rg11_unorm, .eac_rg11_snorm {
			161
		}
		.astc_4x4_unorm, .astc_4x4_unorm_srgb { 162 }
		else { 1 }
	}
}

// ktx2_type_size is the header's `typeSize`: 1 for block formats, else the
// size of one component.
fn ktx2_type_size(f TextureFormat) u32 {
	if f.is_compressed() {
		return 1
	}
	return match f {
		.r16_unorm, .r16_snorm, .r16_uint, .r16_sint, .r16_float, .rg16_unorm, .rg16_snorm,
		.rg16_uint, .rg16_sint, .rg16_float, .rgba16_unorm, .rgba16_snorm, .rgba16_uint,
		.rgba16_sint, .rgba16_float {
			2
		}
		.r32_uint, .r32_sint, .r32_float, .rg32_uint, .rg32_sint, .rg32_float, .rgba32_uint,
		.rgba32_sint, .rgba32_float, .rgb10a2_unorm, .rg11b10_ufloat, .rgb9e5_ufloat {
			4
		}
		else {
			1
		}
	}
}

fn put32(mut b []u8, v u32) {
	mut w := []u8{len: 4}
	binary.little_endian_put_u32(mut w, v)
	b << w
}

fn put64(mut b []u8, v u64) {
	mut w := []u8{len: 8}
	binary.little_endian_put_u64(mut w, v)
	b << w
}

// ktx2_dfd returns the data format descriptor: the total size and one basic
// block with one sample covering the block (compressed formats) or the
// texel (uncompressed ones).
fn ktx2_dfd(f TextureFormat, premultiplied bool, supercompressed bool) []u8 {
	bw, bh := f.block_dimensions()
	size := f.block_copy_size()
	mut d := []u8{}
	put32(mut d, 0) // vendorId 0, descriptorType 0
	put32(mut d, 2 | u32(24 + 16) << 16) // versionNumber 2, descriptorBlockSize
	transfer := if f.is_srgb() { u32(2) } else { u32(1) }
	flags := if premultiplied { u32(1) } else { u32(0) }
	put32(mut d, u32(ktx2_color_model(f)) | 1 << 8 | transfer << 16 | flags << 24)
	put32(mut d, (bw - 1) | (bh - 1) << 8)
	// bytesPlane0 is 0 for supercompressed data (KTX2 spec).
	put32(mut d, if supercompressed { u32(0) } else { u32(size) })
	put32(mut d, 0)
	// One sample: all bits of the block or texel.
	bits := u32(size * 8)
	put32(mut d, (bits - 1) << 16)
	put32(mut d, 0)
	put32(mut d, 0)
	put32(mut d, 0xFFFFFFFF)
	mut out := []u8{}
	put32(mut out, u32(4 + d.len))
	out << d
	return out
}

// encode_ktx2 writes `img` as KTX2 (every mip level and layer; a cube view
// writes six faces per layer), zstd-supercompressed when `zstd_level >= 0`.
pub fn encode_ktx2(img &Image, zstd_level int, premultiplied bool) ![]u8 {
	vk := ktx2_vk_of(img.format)
	if vk == 0 {
		return error('KTX2 has no Vulkan format for ${img.format}')
	}
	data := img.mip_major_data()!
	cube := img.view_dimension() in [.cube, .cube_array]
	faces := if cube { u32(6) } else { u32(1) }
	layers := img.array_layers() / faces
	// Split the data into levels (each holds every layer, face and slice).
	mut levels := [][]u8{}
	mut offset := 0
	for level in 0 .. img.mip_level_count {
		n := img.mip_level_size(level)
		levels << data[offset..offset + n]
		offset += n
	}
	supercompressed := zstd_level >= 0
	mut stored := [][]u8{}
	for l in levels {
		stored << if supercompressed { zstd.compress(l, zstd_level)! } else { l }
	}
	dfd := ktx2_dfd(img.format, premultiplied, supercompressed)
	index_end := 80 + 24 * levels.len
	dfd_offset := index_end
	data_start := dfd_offset + dfd.len
	// Levels go smallest first; without supercompression each starts on a
	// multiple of lcm(block size, 4).
	align := if supercompressed {
		1
	} else {
		lcm(img.format.block_copy_size(), 4)
	}
	mut level_offsets := []u64{len: levels.len}
	mut body := []u8{}
	for i := levels.len - 1; i >= 0; i-- {
		for (data_start + body.len) % align != 0 {
			body << 0
		}
		level_offsets[i] = u64(data_start + body.len)
		body << stored[i]
	}
	mut out := ktx2_identifier.clone()
	put32(mut out, vk)
	put32(mut out, ktx2_type_size(img.format))
	put32(mut out, img.width)
	put32(mut out, img.height)
	put32(mut out, if img.dimension == .d3 { img.depth } else { u32(0) })
	put32(mut out, if layers > 1 { layers } else { u32(0) })
	put32(mut out, faces)
	put32(mut out, img.mip_level_count)
	put32(mut out, if supercompressed { ktx2_scheme_zstd } else { ktx2_scheme_none })
	put32(mut out, u32(dfd_offset))
	put32(mut out, u32(dfd.len))
	put32(mut out, 0) // no key/value data
	put32(mut out, 0)
	put64(mut out, 0) // no supercompression global data
	put64(mut out, 0)
	for i, l in levels {
		put64(mut out, level_offsets[i])
		put64(mut out, u64(stored[i].len))
		put64(mut out, u64(l.len))
	}
	out << dfd
	out << body
	return out
}

fn lcm(a int, b int) int {
	mut x, mut y := a, b
	for y != 0 {
		x, y = y, x % y
	}
	return a / x * b
}
