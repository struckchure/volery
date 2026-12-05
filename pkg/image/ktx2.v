module image

import compress.zlib
import encoding.binary
import math
import volery.internal.zstd

// KTX2 (Bevy's `ktx2.rs`, which uses the `ktx2` crate; the container is
// read here): the header, the level index, Zstandard and zlib
// supercompression, and the Vulkan formats Volery's `TextureFormat` has.
// Levels are stored largest first, each with every layer, face and slice,
// so the data is mip-major. Basis Universal (BasisLZ/ETC1S and UASTC) needs
// the transcoder (T13q).

const ktx2_identifier = [u8(0xAB), 0x4B, 0x54, 0x58, 0x20, 0x32, 0x30, 0xBB, 0x0D, 0x0A, 0x1A,
	0x0A]

// Ktx2Header is the fixed part of a KTX2 file.
pub struct Ktx2Header {
pub:
	vk_format               u32
	type_size               u32
	pixel_width             u32
	pixel_height            u32
	pixel_depth             u32
	layer_count             u32
	face_count              u32
	level_count             u32
	supercompression_scheme u32
	dfd_offset              u32
	dfd_length              u32
}

// Ktx2Level is one entry of the level index.
struct Ktx2Level {
	offset            u64
	length            u64
	uncompressed_size u64
}

// KTX2 supercompression schemes.
const ktx2_scheme_none = u32(0)
const ktx2_scheme_basis_lz = u32(1)
const ktx2_scheme_zstd = u32(2)
const ktx2_scheme_zlib = u32(3)

// parse_ktx2_header reads the header and level index.
fn parse_ktx2(buf []u8) !(Ktx2Header, []Ktx2Level) {
	if buf.len < 80 || buf[..12] != ktx2_identifier {
		return error('Failed to parse ktx2 file: not a KTX2 file')
	}
	u := fn [buf] (o int) u32 {
		return binary.little_endian_u32(buf[o..o + 4])
	}
	h := Ktx2Header{
		vk_format:               u(12)
		type_size:               u(16)
		pixel_width:             u(20)
		pixel_height:            u(24)
		pixel_depth:             u(28)
		layer_count:             u(32)
		face_count:              u(36)
		level_count:             u(40)
		supercompression_scheme: u(44)
		dfd_offset:              u(48)
		dfd_length:              u(52)
	}
	n := if h.level_count == 0 { 1 } else { int(h.level_count) }
	if buf.len < 80 + n * 24 {
		return error('Failed to parse ktx2 file: truncated level index')
	}
	mut levels := []Ktx2Level{cap: n}
	for i in 0 .. n {
		o := 80 + i * 24
		l := Ktx2Level{
			offset:            binary.little_endian_u64(buf[o..o + 8])
			length:            binary.little_endian_u64(buf[o + 8..o + 16])
			uncompressed_size: binary.little_endian_u64(buf[o + 16..o + 24])
		}
		if l.offset + l.length > u64(buf.len) {
			return error('Failed to parse ktx2 file: level ${i} is outside the file')
		}
		levels << l
	}
	return h, levels
}

// ktx2_buffer_to_image decodes a KTX2 file (Bevy's function).
pub fn ktx2_buffer_to_image(buf []u8, supported CompressedImageFormats, is_srgb bool) !Image {
	h, index := parse_ktx2(buf)!
	width := h.pixel_width
	height := if h.pixel_height > 0 { h.pixel_height } else { u32(1) }
	depth := if h.pixel_depth > 0 { h.pixel_depth } else { u32(1) }
	layer_count := if h.layer_count > 0 { h.layer_count } else { u32(1) }
	face_count := if h.face_count > 0 { h.face_count } else { u32(1) }

	// Supercompression.
	mut levels := [][]u8{cap: index.len}
	for i, l in index {
		data := buf[int(l.offset)..int(l.offset + l.length)]
		levels << match h.supercompression_scheme {
			ktx2_scheme_none {
				data.clone()
			}
			ktx2_scheme_zstd {
				zstd.decompress(data, int(l.uncompressed_size)) or {
					return error('Failed to decompress Zstandard for mip ${i}: ${err.msg()}')
				}
			}
			ktx2_scheme_zlib {
				zlib.decompress(data) or {
					return error('Failed to decompress ZLIB for mip ${i}: ${err.msg()}')
				}
			}
			ktx2_scheme_basis_lz {
				// Bevy does not read BasisLZ either.
				return error('Unsupported supercompression scheme: BasisLZ')
			}
			else {
				return error('Unsupported supercompression scheme: ${h.supercompression_scheme}')
			}
		}
	}

	// Format, transcoding the ones wgpu has no format for.
	mut format := TextureFormat.rgba8_unorm
	if h.vk_format == 0 {
		// Basis Universal: UASTC or ETC1S, described by the DFD.
		levels, format = ktx2_basis_levels(h, buf, levels, layer_count * face_count, supported,
			is_srgb)!
	} else {
		picked := ktx2_vk_format(h.vk_format, is_srgb)!
		match picked {
			Ktx2Transcode {
				t := picked
				match t {
					.r8_unorm_srgb, .rg8_unorm_srgb {
						// Bevy decodes sRGB to linear and keeps the unorm format.
						for mut level in levels {
							for k, v in level {
								level[k] = u8(srgb_to_linear_u8(v))
							}
						}
						format = if t == .r8_unorm_srgb { .r8_unorm } else { .rg8_unorm }
					}
					.rgb8 {
						for i, level in levels {
							levels[i] = rgb8_to_rgba8(level)
						}
						format = if is_srgb { .rgba8_unorm_srgb } else { .rgba8_unorm }
					}
				}
			}
			TextureFormat {
				format = picked
			}
		}
	}
	mut img := Image{
		width:           width
		height:          height
		format:          format
		mip_level_count: u32(levels.len)
		data_order:      .mip_major
	}
	if layer_count > 1 || face_count > 1 {
		img.depth = layer_count * face_count
	} else if depth > 1 {
		img.depth = depth
		img.dimension = .d3
	}
	if face_count == 6 {
		img.texture_view_descriptor = TextureViewDescriptor{
			dimension: if layer_count > 1 { .cube_array } else { .cube }
		}
	} else if layer_count > 1 {
		img.texture_view_descriptor = TextureViewDescriptor{
			dimension: .d2_array
		}
	}
	for level in levels {
		img.data << level
	}
	return finish_compressed(img, supported, is_srgb)
}

// finish_compressed decodes sRGB BC1 and BC2 (no sokol format) to sRGB
// RGBA8 on the CPU, and rejects compressed formats the device cannot
// sample (Bevy's "Format not supported by this GPU").
fn finish_compressed(img Image, supported CompressedImageFormats, is_srgb bool) !Image {
	if is_srgb && img.format in [.bc1_rgba_unorm, .bc2_rgba_unorm] {
		return decode_bc_image(img, .rgba8_unorm_srgb)
	}
	if !supported.supports(img.format) {
		return error('Format not supported by this GPU: ${img.format}')
	}
	return img
}

// Ktx2Transcode names the formats Bevy converts while loading.
enum Ktx2Transcode {
	r8_unorm_srgb
	rg8_unorm_srgb
	rgb8
}

type Ktx2Format = Ktx2Transcode | TextureFormat

fn pick(is_srgb bool, srgb TextureFormat, linear TextureFormat) TextureFormat {
	return if is_srgb { srgb } else { linear }
}

// ktx2_vk_format maps a Vulkan format (Bevy's
// `ktx2_format_to_texture_format`); `is_srgb` picks the sRGB or linear form
// of formats that have both, whatever the file says.
fn ktx2_vk_format(vk u32, is_srgb bool) !Ktx2Format {
	return match vk {
		9, 15 {
			if is_srgb { Ktx2Format(Ktx2Transcode.r8_unorm_srgb) } else { TextureFormat.r8_unorm }
		}
		10 { TextureFormat.r8_snorm }
		13 { TextureFormat.r8_uint }
		14 { TextureFormat.r8_sint }
		16, 22 {
			if is_srgb { Ktx2Format(Ktx2Transcode.rg8_unorm_srgb) } else { TextureFormat.rg8_unorm }
		}
		17 { TextureFormat.rg8_snorm }
		20 { TextureFormat.rg8_uint }
		21 { TextureFormat.rg8_sint }
		23, 29 { Ktx2Transcode.rgb8 }
		37, 43 { pick(is_srgb, .rgba8_unorm_srgb, .rgba8_unorm) }
		38 { TextureFormat.rgba8_snorm }
		41 { TextureFormat.rgba8_uint }
		42 { TextureFormat.rgba8_sint }
		44, 50 { pick(is_srgb, .bgra8_unorm_srgb, .bgra8_unorm) }
		58, 64 { TextureFormat.rgb10a2_unorm }
		70 { TextureFormat.r16_unorm }
		71 { TextureFormat.r16_snorm }
		74 { TextureFormat.r16_uint }
		75 { TextureFormat.r16_sint }
		76 { TextureFormat.r16_float }
		77 { TextureFormat.rg16_unorm }
		78 { TextureFormat.rg16_snorm }
		81 { TextureFormat.rg16_uint }
		82 { TextureFormat.rg16_sint }
		83 { TextureFormat.rg16_float }
		91 { TextureFormat.rgba16_unorm }
		92 { TextureFormat.rgba16_snorm }
		95 { TextureFormat.rgba16_uint }
		96 { TextureFormat.rgba16_sint }
		97 { TextureFormat.rgba16_float }
		98 { TextureFormat.r32_uint }
		99 { TextureFormat.r32_sint }
		100 { TextureFormat.r32_float }
		101 { TextureFormat.rg32_uint }
		102 { TextureFormat.rg32_sint }
		103 { TextureFormat.rg32_float }
		107 { TextureFormat.rgba32_uint }
		108 { TextureFormat.rgba32_sint }
		109 { TextureFormat.rgba32_float }
		122 { TextureFormat.rg11b10_ufloat }
		123 { TextureFormat.rgb9e5_ufloat }
		// sRGB BC1 and BC2 are decoded after loading (finish_compressed).
		131, 132, 133, 134 { TextureFormat.bc1_rgba_unorm }
		135, 136 { TextureFormat.bc2_rgba_unorm }
		137, 138 { pick(is_srgb, .bc3_rgba_unorm_srgb, .bc3_rgba_unorm) }
		139 { TextureFormat.bc4_r_unorm }
		140 { TextureFormat.bc4_r_snorm }
		141 { TextureFormat.bc5_rg_unorm }
		142 { TextureFormat.bc5_rg_snorm }
		143 { TextureFormat.bc6h_rgb_ufloat }
		144 { TextureFormat.bc6h_rgb_float }
		145, 146 { pick(is_srgb, .bc7_rgba_unorm_srgb, .bc7_rgba_unorm) }
		147, 148 { pick(is_srgb, .etc2_rgb8_unorm_srgb, .etc2_rgb8_unorm) }
		149, 150 { etc2_rgb8a1_format(is_srgb)! }
		151, 152 { pick(is_srgb, .etc2_rgba8_unorm_srgb, .etc2_rgba8_unorm) }
		153 { TextureFormat.eac_r11_unorm }
		154 { TextureFormat.eac_r11_snorm }
		155 { TextureFormat.eac_rg11_unorm }
		156 { TextureFormat.eac_rg11_snorm }
		157, 158 { pick(is_srgb, .astc_4x4_unorm_srgb, .astc_4x4_unorm) }
		else { return error('Unsupported texture format: Vulkan format ${vk}') }
	}
}

fn etc2_rgb8a1_format(is_srgb bool) !TextureFormat {
	if is_srgb {
		return error('Unsupported texture format: sRGB ETC2 RGB8A1 (sokol has none)')
	}
	return .etc2_rgb8a1_unorm
}

fn srgb_to_linear_u8(v u8) int {
	c := f32(v) / 255
	l := if c <= 0.04045 {
		c / 12.92
	} else {
		f32(math.powf((c + 0.055) / 1.055, 2.4))
	}
	return int(l * 255)
}

fn rgb8_to_rgba8(src []u8) []u8 {
	mut out := []u8{cap: src.len / 3 * 4}
	for i := 0; i + 2 < src.len; i += 3 {
		out << src[i]
		out << src[i + 1]
		out << src[i + 2]
		out << 255
	}
	return out
}
