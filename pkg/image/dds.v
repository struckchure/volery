module image

import encoding.binary

// DDS (Bevy's `dds.rs`, which uses the `ddsfile` crate; the container is
// read here): the legacy header with D3D formats from the pixel format,
// and the DX10 header with DXGI formats. DDS stores every mip of a layer
// (or cube face) before the next layer: layer-major, as wgpu expects.

const dds_magic = u32(0x20534444) // "DDS "
const ddpf_alpha_pixels = u32(0x1)
const ddpf_alpha = u32(0x2)
const ddpf_fourcc = u32(0x4)
const ddpf_rgb = u32(0x40)
const ddpf_luminance = u32(0x20000)
const dds_caps2_cubemap = u32(0x200)
const dds_caps2_all_faces = u32(0xFC00)
const dds_caps2_volume = u32(0x200000)
const dxgi_misc_texturecube = u32(0x4)

// FourCC codes, little-endian.
const fourcc_dx10 = u32(0x30315844)
const fourcc_dxt1 = u32(0x31545844)
const fourcc_dxt2 = u32(0x32545844)
const fourcc_dxt3 = u32(0x33545844)
const fourcc_dxt4 = u32(0x34545844)
const fourcc_dxt5 = u32(0x35545844)
const fourcc_ati1 = u32(0x31495441)
const fourcc_ati2 = u32(0x32495441)
const fourcc_bc4u = u32(0x55344342)
const fourcc_bc4s = u32(0x53344342)
const fourcc_bc5u = u32(0x55354342)
const fourcc_bc5s = u32(0x53354342)

// DdsPixelFormat is the header's pixel format.
struct DdsPixelFormat {
	flags     u32
	fourcc    u32
	bit_count u32
	r_mask    u32
	g_mask    u32
	b_mask    u32
	a_mask    u32
}

// DdsFormat is how a DDS format loads: as it is, or RGB8 to RGBA8.
struct DdsFormat {
	format TextureFormat
	rgb8   bool
}

// dds_buffer_to_image decodes a DDS file (Bevy's function).
pub fn dds_buffer_to_image(buf []u8, supported CompressedImageFormats, is_srgb bool) !Image {
	if buf.len < 128 || binary.little_endian_u32(buf[0..4]) != dds_magic {
		return error('Failed to parse DDS file: not a DDS file')
	}
	u := fn [buf] (o int) u32 {
		return binary.little_endian_u32(buf[o..o + 4])
	}
	height := u(12)
	width := u(16)
	depth := u(24)
	mip_count := u(28)
	pf := DdsPixelFormat{
		flags:     u(80)
		fourcc:    u(84)
		bit_count: u(88)
		r_mask:    u(92)
		g_mask:    u(96)
		b_mask:    u(100)
		a_mask:    u(104)
	}
	caps2 := u(112)
	mut data_start := 128
	mut array_layers := u32(1)
	mut cube := caps2 & dds_caps2_cubemap != 0
	mut fmt := DdsFormat{}
	if pf.flags & ddpf_fourcc != 0 && pf.fourcc == fourcc_dx10 {
		if buf.len < 148 {
			return error('Failed to parse DDS file: truncated DX10 header')
		}
		fmt = DdsFormat{dds_dxgi_format(u(128), is_srgb)!, false}
		if u(136) & dxgi_misc_texturecube != 0 {
			cube = true
		}
		array_layers = if u(140) > 0 { u(140) } else { 1 }
		data_start = 148
	} else {
		fmt = dds_d3d_format(pf, is_srgb)!
	}
	if cube && caps2 & dds_caps2_all_faces != dds_caps2_all_faces && data_start == 128 {
		return error('IncompleteCubemap')
	}
	faces := if cube { u32(6) } else { u32(1) }
	layers := array_layers * faces
	mut img := Image{
		width:           width
		height:          if height > 0 { height } else { u32(1) }
		format:          if fmt.rgb8 {
			pick(is_srgb, .rgba8_unorm_srgb, .rgba8_unorm)
		} else {
			fmt.format
		}
		mip_level_count: if mip_count > 0 { mip_count } else { u32(1) }
		data_order:      .layer_major
	}
	if depth > 1 && caps2 & dds_caps2_volume != 0 {
		img.depth = depth
		img.dimension = .d3
	} else {
		img.depth = layers
	}
	if cube {
		img.texture_view_descriptor = TextureViewDescriptor{
			dimension: if layers > 6 { .cube_array } else { .cube }
		}
	} else if layers > 1 {
		img.texture_view_descriptor = TextureViewDescriptor{
			dimension: .d2_array
		}
	}
	data := buf[data_start..]
	if fmt.rgb8 {
		img.data = rgb8_to_rgba8(data)
	} else {
		// Some writers pad the end; keep what the layout needs.
		need := img.expected_data_size()
		if data.len < need {
			return error('Failed to parse DDS file: ${data.len} bytes of data, expected ${need}')
		}
		img.data = data[..need].clone()
	}
	return finish_compressed(img, supported, is_srgb)
}

// dds_d3d_format maps a legacy pixel format (Bevy's D3D arm, through
// ddsfile's `get_d3d_format`).
fn dds_d3d_format(pf DdsPixelFormat, is_srgb bool) !DdsFormat {
	if pf.flags & ddpf_fourcc != 0 {
		f := match pf.fourcc {
			fourcc_dxt1 { TextureFormat.bc1_rgba_unorm }
			fourcc_dxt2, fourcc_dxt3 { TextureFormat.bc2_rgba_unorm }
			fourcc_dxt4, fourcc_dxt5 { pick(is_srgb, .bc3_rgba_unorm_srgb, .bc3_rgba_unorm) }
			fourcc_ati1, fourcc_bc4u { TextureFormat.bc4_r_unorm }
			fourcc_bc4s { TextureFormat.bc4_r_snorm }
			fourcc_ati2, fourcc_bc5u { TextureFormat.bc5_rg_unorm }
			fourcc_bc5s { TextureFormat.bc5_rg_snorm }
			36 { TextureFormat.rgba16_unorm }
			110 { TextureFormat.rgba16_sint }
			111 { TextureFormat.r16_float }
			112 { TextureFormat.rg16_float }
			113 { TextureFormat.rgba16_float }
			114 { TextureFormat.r32_float }
			115 { TextureFormat.rg32_float }
			116 { TextureFormat.rgba32_float }
			else { return error('Unsupported texture format: FourCC ${pf.fourcc:08x}') }
		}
		return DdsFormat{f, false}
	}
	rgb := pf.flags & ddpf_rgb != 0
	lum := pf.flags & ddpf_luminance != 0
	alpha := pf.flags & (ddpf_alpha_pixels | ddpf_alpha) != 0
	if rgb && pf.bit_count == 32 {
		if pf.r_mask == 0xff && pf.g_mask == 0xff00 && pf.b_mask == 0xff0000 {
			return DdsFormat{pick(is_srgb, .rgba8_unorm_srgb, .rgba8_unorm), false}
		}
		if pf.r_mask == 0xff0000 && pf.g_mask == 0xff00 && pf.b_mask == 0xff && alpha {
			return DdsFormat{pick(is_srgb, .bgra8_unorm_srgb, .bgra8_unorm), false}
		}
		if pf.r_mask == 0xffff && pf.g_mask == 0xffff0000 {
			return DdsFormat{.rg16_uint, false}
		}
		if pf.r_mask == 0x3ff && pf.g_mask == 0xffc00 && pf.b_mask == 0x3ff00000 {
			return DdsFormat{.rgb10a2_unorm, false}
		}
	}
	if rgb && pf.bit_count == 24 && pf.r_mask == 0xff0000 && pf.g_mask == 0xff00
		&& pf.b_mask == 0xff {
		return DdsFormat{
			rgb8: true
		}
	}
	if pf.flags & ddpf_alpha != 0 && pf.bit_count == 8 {
		return DdsFormat{.r8_unorm, false}
	}
	if lum {
		match pf.bit_count {
			8 { return DdsFormat{.r8_uint, false} }
			16 {
				return DdsFormat{if alpha { TextureFormat.rg8_uint } else { TextureFormat.r16_uint }, false}
			}
			else {}
		}
	}
	return error('Unsupported texture format: DDS pixel format with flags ${pf.flags:x}, ${pf.bit_count} bits')
}

// dds_dxgi_format maps a DXGI format (Bevy's DXGI arm).
fn dds_dxgi_format(f u32, is_srgb bool) !TextureFormat {
	return match f {
		1, 2 { TextureFormat.rgba32_float }
		3 { TextureFormat.rgba32_uint }
		4 { TextureFormat.rgba32_sint }
		9, 10 { TextureFormat.rgba16_float }
		11 { TextureFormat.rgba16_unorm }
		12 { TextureFormat.rgba16_uint }
		13 { TextureFormat.rgba16_snorm }
		14 { TextureFormat.rgba16_sint }
		15, 16 { TextureFormat.rg32_float }
		17 { TextureFormat.rg32_uint }
		18 { TextureFormat.rg32_sint }
		23, 24 { TextureFormat.rgb10a2_unorm }
		26 { TextureFormat.rg11b10_ufloat }
		27, 28, 29 { pick(is_srgb, .rgba8_unorm_srgb, .rgba8_unorm) }
		30 { TextureFormat.rgba8_uint }
		31 { TextureFormat.rgba8_snorm }
		32 { TextureFormat.rgba8_sint }
		33, 34 { TextureFormat.rg16_float }
		35 { TextureFormat.rg16_unorm }
		36 { TextureFormat.rg16_uint }
		37 { TextureFormat.rg16_snorm }
		38 { TextureFormat.rg16_sint }
		39, 41 { TextureFormat.r32_float }
		42 { TextureFormat.r32_uint }
		43 { TextureFormat.r32_sint }
		48, 49 { TextureFormat.rg8_unorm }
		50 { TextureFormat.rg8_uint }
		51 { TextureFormat.rg8_snorm }
		52 { TextureFormat.rg8_sint }
		53, 54 { TextureFormat.r16_float }
		56 { TextureFormat.r16_unorm }
		57 { TextureFormat.r16_uint }
		58 { TextureFormat.r16_snorm }
		59 { TextureFormat.r16_sint }
		60, 61 { TextureFormat.r8_unorm }
		62 { TextureFormat.r8_uint }
		63 { TextureFormat.r8_snorm }
		64 { TextureFormat.r8_sint }
		67 { TextureFormat.rgb9e5_ufloat }
		// sRGB BC1 and BC2 are decoded after loading (finish_compressed).
		70, 71, 72 { TextureFormat.bc1_rgba_unorm }
		73, 74, 75 { TextureFormat.bc2_rgba_unorm }
		76, 77, 78 { pick(is_srgb, .bc3_rgba_unorm_srgb, .bc3_rgba_unorm) }
		79, 80 { TextureFormat.bc4_r_unorm }
		81 { TextureFormat.bc4_r_snorm }
		82, 83 { TextureFormat.bc5_rg_unorm }
		84 { TextureFormat.bc5_rg_snorm }
		87, 90, 91 { pick(is_srgb, .bgra8_unorm_srgb, .bgra8_unorm) }
		94, 95 { TextureFormat.bc6h_rgb_ufloat }
		96 { TextureFormat.bc6h_rgb_float }
		97, 98, 99 { pick(is_srgb, .bc7_rgba_unorm_srgb, .bc7_rgba_unorm) }
		40, 44, 45, 46, 55 { return error('Unsupported texture format: DXGI depth format ${f}') }
		else { return error('Unsupported texture format: DXGI format ${f}') }
	}
}
