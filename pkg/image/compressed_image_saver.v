module image

import os
import volery.pkg.asset
import volery.pkg.reflect
import volery.internal.texcomp

// CompressedImageSaver (Bevy's, with its `ctt` backend): block-compresses
// an image with mipmaps and writes it as KTX2 + zstd, read back by
// `ImageLoader`. BC formats by default; ASTC when
// `VOLERY_COMPRESSED_IMAGE_SAVER_ASTC` is set (Bevy's
// `BEVY_COMPRESSED_IMAGE_SAVER_ASTC`). The encoders need
// `-d volery_compressed_image_saver` (`v run tools/deps.vsh --texcomp`).
//
// Gaps (decision 1 of the Phase 13 spec): no BC6H or HDR ASTC encoder, so
// HDR images are written uncompressed; sokol samples only 4×4 ASTC, so other
// ASTC block sizes fail; signed 8-bit formats and formats this saver cannot
// filter stay uncompressed (mipmaps only for the formats `can_filter` takes).
pub struct CompressedImageSaver {}

// ImageCompressorAlphaMode is Bevy's enum.
pub enum ImageCompressorAlphaMode {
	straight
	premultiplied
	opaque
}

// CompressedImageSaverSettings are Bevy's settings.
pub struct CompressedImageSaverSettings {
pub mut:
	is_normal_map     bool
	input_alpha_mode  ImageCompressorAlphaMode = .straight
	output_alpha_mode ImageCompressorAlphaMode = .premultiplied
	generate_mipmaps  bool                     = true
}

// to_ron and from_ron use Bevy's field and variant names.
pub fn (s CompressedImageSaverSettings) to_ron() reflect.Value {
	mode := fn (m ImageCompressorAlphaMode) reflect.Value {
		return reflect.ident(pascal(m.str()))
	}
	return reflect.struct_value('', [
		reflect.Field{'is_normal_map', reflect.boolean(s.is_normal_map)},
		reflect.Field{'input_alpha_mode', mode(s.input_alpha_mode)},
		reflect.Field{'output_alpha_mode', mode(s.output_alpha_mode)},
		reflect.Field{'generate_mipmaps', reflect.boolean(s.generate_mipmaps)},
	])
}

fn alpha_mode_from(name string) !ImageCompressorAlphaMode {
	return match name {
		'Straight', 'straight' { .straight }
		'Premultiplied', 'premultiplied' { .premultiplied }
		'Opaque', 'opaque' { .opaque }
		else { error('unknown variant `${name}` of ImageCompressorAlphaMode') }
	}
}

pub fn (mut s CompressedImageSaverSettings) from_ron(v reflect.Value) ! {
	for f in v.fields {
		match f.name {
			'is_normal_map' { s.is_normal_map = f.value.b }
			'input_alpha_mode' { s.input_alpha_mode = alpha_mode_from(variant_name(f.value))! }
			'output_alpha_mode' { s.output_alpha_mode = alpha_mode_from(variant_name(f.value))! }
			'generate_mipmaps' { s.generate_mipmaps = f.value.b }
			else {}
		}
	}
}

// astc_env is the ASTC block size asked for through the environment, if
// any (Bevy's `parse_astc_env_var`).
fn astc_env() !bool {
	val := os.getenv_opt('VOLERY_COMPRESSED_IMAGE_SAVER_ASTC') or { return false }
	return match val.trim_space() {
		'', '1', '4x4' {
			true
		}
		'5x4', '5x5', '6x5', '6x6', '8x5', '8x6', '8x8', '10x5', '10x6', '10x8', '10x10', '12x10',
		'12x12' {
			error('ASTC ${val.trim_space()} blocks are not supported (sokol samples only 4x4)')
		}
		else {
			error('Invalid VOLERY_COMPRESSED_IMAGE_SAVER_ASTC block size: "${val}". Expected one of: 4x4, 5x4, 5x5, 6x5, 6x6, 8x5, 8x6, 8x8, 10x5, 10x6, 10x8, 10x10, 12x10, 12x12')
		}
	}
}

// Encoding is how one surface is written.
enum Encoding {
	none // uncompressed, as the input format
	bc1
	bc4
	bc5
	bc7
	astc
}

// choose_output picks the output format and encoder (Bevy's
// `choose_ctt_compressed_format`).
fn choose_output(input TextureFormat, normal_map bool, astc bool) (TextureFormat, Encoding) {
	if normal_map {
		return if astc {
			TextureFormat.astc_4x4_unorm, Encoding.astc
		} else {
			TextureFormat.bc5_rg_unorm, Encoding.bc5
		}
	}
	return match input {
		.r8_unorm {
			if astc {
				TextureFormat.astc_4x4_unorm, Encoding.astc
			} else {
				TextureFormat.bc4_r_unorm, Encoding.bc4
			}
		}
		.rg8_unorm {
			if astc {
				TextureFormat.astc_4x4_unorm, Encoding.astc
			} else {
				TextureFormat.bc5_rg_unorm, Encoding.bc5
			}
		}
		.rgba8_unorm, .bgra8_unorm {
			if astc {
				TextureFormat.astc_4x4_unorm, Encoding.astc
			} else {
				TextureFormat.bc7_rgba_unorm, Encoding.bc7
			}
		}
		.rgba8_unorm_srgb, .bgra8_unorm_srgb {
			if astc {
				TextureFormat.astc_4x4_unorm_srgb, Encoding.astc
			} else {
				TextureFormat.bc7_rgba_unorm_srgb, Encoding.bc7
			}
		}
		else {
			// Already compressed, HDR (no BC6H encoder), integer and signed
			// formats: written as they are.
			input, Encoding.none
		}
	}
}

// to_rgba8 returns a linear or sRGB surface as RGBA8 for the encoders.
fn to_rgba8(s &Surface, srgb bool) []u8 {
	return encode_surface(s, if srgb {
		TextureFormat.rgba8_unorm_srgb
	} else {
		TextureFormat.rgba8_unorm
	})
}

// save compresses `img` (one mip level; layers, or six faces for a cube
// view) and returns the KTX2 bytes with the settings that load them back.
pub fn (c &CompressedImageSaver) save(img &Image, settings &CompressedImageSaverSettings, _ asset.AssetPath) !asset.SaveOutput {
	if settings.is_normal_map && img.format.is_srgb() {
		return error("Cannot compress an sRGB texture (${img.format}) as a normal map; the input Image's format must be a non-sRGB (linear) variant")
	}
	if img.data.len == 0 {
		return error('Cannot compress an uninitialized image')
	}
	if img.mip_level_count != 1 {
		return error('Expected mip_level_count to be 1')
	}
	out := compress_image(img, settings, astc_env()!)!
	bytes := encode_ktx2(&out, 0, settings.output_alpha_mode == .premultiplied)!
	loader_settings := ImageLoaderSettings{
		format:      .ktx2
		is_srgb:     img.format.is_srgb()
		sampler:     img.sampler
		asset_usage: img.asset_usage
	}
	return asset.SaveOutput{
		bytes:           bytes
		loader:          reflect.type_path[ImageLoader]()
		loader_settings: loader_settings.to_ron()
	}
}

// compress_image returns the compressed image with its mip chain.
pub fn compress_image(img &Image, settings &CompressedImageSaverSettings, astc bool) !Image {
	format, enc := choose_output(img.format, settings.is_normal_map, astc)
	layers := int(img.array_layers())
	filterable := can_filter(img.format)
	levels := if settings.generate_mipmaps && filterable {
		mip_count(img.width, img.height)
	} else {
		u32(1)
	}
	filter := if settings.is_normal_map { MipmapFilter.triangle } else { MipmapFilter.lanczos3 }
	srgb := img.format.is_srgb()
	// Layer-major: each layer's chain in turn.
	mut data := []u8{}
	layer_size := img.format.surface_size(img.width, img.height)
	for layer in 0 .. layers {
		if !filterable {
			if enc != .none {
				return error('Unsupported texture format for compression: ${img.format}')
			}
			data << img.data[layer * layer_size..(layer + 1) * layer_size]
			continue
		}
		mut s := surface_of(img, layer)!
		apply_alpha(mut s, settings.input_alpha_mode, settings.output_alpha_mode)
		for level in 0 .. levels {
			if level > 0 {
				s = downsample(&s, filter)
			}
			data << encode_level(&s, format, enc, srgb, settings.is_normal_map)!
		}
	}
	return Image{
		...img
		format:          format
		mip_level_count: levels
		data_order:      .layer_major
		data:            data
	}
}

fn apply_alpha(mut s Surface, input ImageCompressorAlphaMode, output ImageCompressorAlphaMode) {
	for i := 0; i < s.px.len; i += 4 {
		if output == .opaque {
			s.px[i + 3] = 1
		} else if input == .straight && output == .premultiplied {
			a := s.px[i + 3]
			s.px[i] *= a
			s.px[i + 1] *= a
			s.px[i + 2] *= a
		}
	}
}

fn encode_level(s &Surface, format TextureFormat, enc Encoding, srgb bool, normal_map bool) ![]u8 {
	return match enc {
		.none {
			encode_surface(s, format)
		}
		.bc1 {
			texcomp.encode_bc(to_rgba8(s, srgb), s.width, s.height, .bc1, srgb)!
		}
		.bc4 {
			texcomp.encode_bc(to_rgba8(s, false), s.width, s.height, .bc4, false)!
		}
		.bc5 {
			texcomp.encode_bc(to_rgba8(s, false), s.width, s.height, .bc5, false)!
		}
		.bc7 {
			texcomp.encode_bc(to_rgba8(s, srgb), s.width, s.height, .bc7, srgb)!
		}
		.astc {
			texcomp.encode_astc(to_rgba8(s, srgb), s.width, s.height, 4, 4, srgb, normal_map)!
		}
	}
}
