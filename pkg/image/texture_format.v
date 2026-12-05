module image

// TextureFormat is an image's texel format (wgpu's `TextureFormat`, the
// names Bevy serialises): the formats sokol can sample on some backend.
// The first four keep their old order. Block-compressed formats store
// 4×4 blocks; `bytes_per_pixel` is 0 for them, use `surface_size`.
//
// Gaps against wgpu: no sRGB BC1, BC2 or ETC2 RGB8A1, no ASTC block sizes
// other than 4×4 and no ASTC HDR (sokol has none of them); depth formats
// are render targets, not images.
pub enum TextureFormat {
	rgba8_unorm_srgb
	rgba8_unorm
	rgba32_float
	r8_unorm
	r8_snorm
	r8_uint
	r8_sint
	r16_unorm
	r16_snorm
	r16_uint
	r16_sint
	r16_float
	rg8_unorm
	rg8_snorm
	rg8_uint
	rg8_sint
	r32_uint
	r32_sint
	r32_float
	rg16_unorm
	rg16_snorm
	rg16_uint
	rg16_sint
	rg16_float
	rgba8_snorm
	rgba8_uint
	rgba8_sint
	bgra8_unorm
	bgra8_unorm_srgb
	rgb10a2_unorm
	rg11b10_ufloat
	rgb9e5_ufloat
	rg32_uint
	rg32_sint
	rg32_float
	rgba16_unorm
	rgba16_snorm
	rgba16_uint
	rgba16_sint
	rgba16_float
	rgba32_uint
	rgba32_sint
	bc1_rgba_unorm
	bc2_rgba_unorm
	bc3_rgba_unorm
	bc3_rgba_unorm_srgb
	bc4_r_unorm
	bc4_r_snorm
	bc5_rg_unorm
	bc5_rg_snorm
	bc6h_rgb_ufloat
	bc6h_rgb_float
	bc7_rgba_unorm
	bc7_rgba_unorm_srgb
	etc2_rgb8_unorm
	etc2_rgb8_unorm_srgb
	etc2_rgb8a1_unorm
	etc2_rgba8_unorm
	etc2_rgba8_unorm_srgb
	eac_r11_unorm
	eac_r11_snorm
	eac_rg11_unorm
	eac_rg11_snorm
	astc_4x4_unorm
	astc_4x4_unorm_srgb
}

// is_compressed reports whether the format stores blocks of texels.
pub fn (f TextureFormat) is_compressed() bool {
	return int(f) >= int(TextureFormat.bc1_rgba_unorm)
}

// is_bc, is_etc2 and is_astc name the compressed families (Bevy's
// `CompressedImageFormats` flags).
pub fn (f TextureFormat) is_bc() bool {
	return int(f) >= int(TextureFormat.bc1_rgba_unorm)
		&& int(f) <= int(TextureFormat.bc7_rgba_unorm_srgb)
}

pub fn (f TextureFormat) is_etc2() bool {
	return int(f) >= int(TextureFormat.etc2_rgb8_unorm)
		&& int(f) <= int(TextureFormat.eac_rg11_snorm)
}

pub fn (f TextureFormat) is_astc() bool {
	return f in [.astc_4x4_unorm, .astc_4x4_unorm_srgb]
}

// is_srgb reports whether the format decodes sRGB.
pub fn (f TextureFormat) is_srgb() bool {
	return f in [.rgba8_unorm_srgb, .bgra8_unorm_srgb, .bc3_rgba_unorm_srgb, .bc7_rgba_unorm_srgb,
		.etc2_rgb8_unorm_srgb, .etc2_rgba8_unorm_srgb, .astc_4x4_unorm_srgb]
}

// block_dimensions returns the texel block's width and height (wgpu's
// `block_dimensions`): 4×4 for the compressed formats, 1×1 otherwise.
pub fn (f TextureFormat) block_dimensions() (u32, u32) {
	return if f.is_compressed() { u32(4), u32(4) } else { u32(1), u32(1) }
}

// block_copy_size returns the bytes of one block (wgpu's
// `block_copy_size`): the texel size for uncompressed formats.
pub fn (f TextureFormat) block_copy_size() int {
	return match f {
		.r8_unorm, .r8_snorm, .r8_uint, .r8_sint {
			1
		}
		.r16_unorm, .r16_snorm, .r16_uint, .r16_sint, .r16_float, .rg8_unorm, .rg8_snorm,
		.rg8_uint, .rg8_sint {
			2
		}
		.r32_uint, .r32_sint, .r32_float, .rg16_unorm, .rg16_snorm, .rg16_uint, .rg16_sint,
		.rg16_float, .rgba8_unorm, .rgba8_unorm_srgb, .rgba8_snorm, .rgba8_uint, .rgba8_sint,
		.bgra8_unorm, .bgra8_unorm_srgb, .rgb10a2_unorm, .rg11b10_ufloat, .rgb9e5_ufloat {
			4
		}
		.rg32_uint, .rg32_sint, .rg32_float, .rgba16_unorm, .rgba16_snorm, .rgba16_uint,
		.rgba16_sint, .rgba16_float {
			8
		}
		.rgba32_uint, .rgba32_sint, .rgba32_float {
			16
		}
		.bc1_rgba_unorm, .bc4_r_unorm, .bc4_r_snorm, .etc2_rgb8_unorm, .etc2_rgb8_unorm_srgb,
		.etc2_rgb8a1_unorm, .eac_r11_unorm, .eac_r11_snorm {
			8
		}
		.bc2_rgba_unorm, .bc3_rgba_unorm, .bc3_rgba_unorm_srgb, .bc5_rg_unorm, .bc5_rg_snorm,
		.bc6h_rgb_ufloat, .bc6h_rgb_float, .bc7_rgba_unorm, .bc7_rgba_unorm_srgb,
		.etc2_rgba8_unorm, .etc2_rgba8_unorm_srgb, .eac_rg11_unorm, .eac_rg11_snorm,
		.astc_4x4_unorm, .astc_4x4_unorm_srgb {
			16
		}
	}
}

// bytes_per_pixel returns the texel size of an uncompressed format, 0 for
// a compressed one.
pub fn (f TextureFormat) bytes_per_pixel() int {
	return if f.is_compressed() { 0 } else { f.block_copy_size() }
}

// surface_size returns the bytes of one `width` × `height` surface (one
// layer of one mip level), whole blocks for compressed formats.
pub fn (f TextureFormat) surface_size(width u32, height u32) int {
	bw, bh := f.block_dimensions()
	return int((width + bw - 1) / bw) * int((height + bh - 1) / bh) * f.block_copy_size()
}

// CompressedImageFormats are the compressed families a device samples
// (Bevy's bitflags); loaders transcode or reject the others.
pub struct CompressedImageFormats {
pub:
	bc       bool
	astc_ldr bool
	etc2     bool
}

// CompressedImageFormats.all assumes every family (Bevy uses it when there
// is no render device to ask).
pub fn CompressedImageFormats.all() CompressedImageFormats {
	return CompressedImageFormats{true, true, true}
}

// supports reports whether `f` can be used as it is.
pub fn (c CompressedImageFormats) supports(f TextureFormat) bool {
	return if f.is_bc() {
		c.bc
	} else if f.is_etc2() {
		c.etc2
	} else if f.is_astc() {
		c.astc_ldr
	} else {
		true
	}
}

// TextureDataOrder is how `Image.data` orders layers and mips (wgpu's
// `TextureDataOrder`): every mip of layer 0 first (`layer_major`, the
// default), or every layer of mip 0 first (`mip_major`, as KTX2 stores
// them).
pub enum TextureDataOrder {
	layer_major
	mip_major
}

// TextureViewDimension is how a texture is sampled (wgpu's enum).
// `cube_array` is a gap: sokol has no cube-array images.
pub enum TextureViewDimension {
	d1
	d2
	d2_array
	cube
	cube_array
	d3
}

// TextureViewDescriptor is the part of wgpu's view descriptor images set
// (Bevy's `Image::texture_view_descriptor`).
pub struct TextureViewDescriptor {
pub:
	dimension TextureViewDimension = .d2
}

// The compressed formats loaders may keep, set by `render` once the device
// is up (Bevy hands them to `ImageLoader` from `ImagePlugin::finish`, which
// has the render device; Volery's device starts later, with the window).
// Until then, and without a renderer, every family is assumed.
struct SupportedFormats {
mut:
	set     bool
	formats CompressedImageFormats
}

const supported_formats = &SupportedFormats{}

// set_supported_compressed_formats records the device's formats.
pub fn set_supported_compressed_formats(f CompressedImageFormats) {
	mut s := unsafe { supported_formats }
	s.formats = f
	s.set = true
}

// supported_compressed_formats returns the device's formats, or all of them
// before a device exists.
pub fn supported_compressed_formats() CompressedImageFormats {
	return if supported_formats.set {
		supported_formats.formats
	} else {
		CompressedImageFormats.all()
	}
}

// wgpu_name returns wgpu's serialised name (`r8unorm`, `rgba8unorm-srgb`,
// `bc7-rgba-unorm-srgb`), as Bevy's `.meta` files write formats.
pub fn (f TextureFormat) wgpu_name() string {
	n := f.str()
	if f.is_compressed() {
		return n.replace('_', '-')
	}
	base := n.replace('_srgb', '').replace('_', '')
	return if f.is_srgb() { base + '-srgb' } else { base }
}

// TextureFormat.from_wgpu_name reads a wgpu name (also Volery's own).
pub fn TextureFormat.from_wgpu_name(name string) !TextureFormat {
	$for v in TextureFormat.values {
		if v.value.wgpu_name() == name || v.name == name {
			return v.value
		}
	}
	return error('unknown texture format `${name}`')
}
