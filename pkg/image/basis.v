module image

import volery.internal.basisu

// Basis Universal (Bevy's `basis.rs`, behind its `basis-universal` feature:
// `-d volery_basis_universal` here, with the transcoder from
// `v run tools/deps.vsh --basis`): `.basis` files, and UASTC levels of
// KTX2 files, transcoded to the best format the device samples.

// transcode_target picks the transcoder output and texture format (Bevy's
// `get_transcoded_formats`): ASTC 4×4, else BC7, else ETC2 RGBA, else RGBA8.
pub fn transcode_target(supported CompressedImageFormats, is_srgb bool) (basisu.Target, TextureFormat) {
	return if supported.astc_ldr {
		basisu.Target.astc_4x4, pick(is_srgb, .astc_4x4_unorm_srgb, .astc_4x4_unorm)
	} else if supported.bc {
		basisu.Target.bc7_rgba, pick(is_srgb, .bc7_rgba_unorm_srgb, .bc7_rgba_unorm)
	} else if supported.etc2 {
		basisu.Target.etc2_rgba, pick(is_srgb, .etc2_rgba8_unorm_srgb, .etc2_rgba8_unorm)
	} else {
		basisu.Target.rgba32, pick(is_srgb, .rgba8_unorm_srgb, .rgba8_unorm)
	}
}

// basis_buffer_to_image transcodes a `.basis` file (Bevy's function): every
// image (layer) with all its levels, layer-major.
pub fn basis_buffer_to_image(buf []u8, supported CompressedImageFormats, is_srgb bool) !Image {
	mut f := basisu.open(buf)!
	defer {
		f.close()
	}
	if f.images.len == 0 {
		return error('Failed to get image info')
	}
	target, format := transcode_target(supported, is_srgb)
	if !f.can_transcode(target) {
		return error('${f.format} cannot be transcoded to ${target}')
	}
	if f.texture_type == .cubemap_array && f.images.len % 6 != 0 {
		return error('Basis file with cube map array texture with non-modulo 6 number of images: ${f.images.len}')
	}
	first := f.images[0]
	mut data := []u8{}
	for i, info in f.images {
		if f.texture_type == .d2 && (info.width != first.width || info.height != first.height) {
			return error('Basis file with multiple 2D textures with different sizes not supported. Image ${i} ${info.width}x${info.height}, image 0 ${first.width}x${first.height}')
		}
		if info.levels != first.levels {
			return error('Array or volume texture has inconsistent number of mip levels. Image ${i} has ${info.levels} but image 0 has ${first.levels}')
		}
		for level in 0 .. info.levels {
			data << f.transcode_level(u32(i), level, target) or {
				return error('Failed to transcode mip level ${level} from ${f.format} to ${target}: ${err.msg()}')
			}
		}
	}
	dimension := match f.texture_type {
		.d2, .d2_array, .cubemap_array { ImageDimension.d2 }
		.volume { ImageDimension.d3 }
		.video_frames { return error('Unsupported texture format: video frames') }
	}
	return Image{
		width:           first.width
		height:          first.height
		depth:           u32(f.images.len)
		dimension:       dimension
		format:          format
		mip_level_count: first.levels
		data_order:      .layer_major
		data:            data
	}
}

// KTX2 DFD colour models (Khronos Data Format).
const ktx2_color_model_etc1s = u8(163)
const ktx2_color_model_uastc = u8(166)

// ktx2_basis_levels transcodes the levels of a KTX2 file without a Vulkan
// format: UASTC through the transcoder (Bevy's `TranscodeFormat::Uastc`),
// ETC1S kept as ETC2 RGB8 where the device has it (Bevy's
// `TranscodeFormat::Etc1s`).
fn ktx2_basis_levels(h Ktx2Header, buf []u8, levels [][]u8, layers u32, supported CompressedImageFormats, is_srgb bool) !([][]u8, TextureFormat) {
	if h.dfd_offset == 0 || int(h.dfd_offset) + 16 > buf.len {
		return error('Unsupported texture format: KTX2 file without a format or DFD')
	}
	model := buf[int(h.dfd_offset) + 12]
	match model {
		ktx2_color_model_uastc {
			target, format := transcode_target(supported, is_srgb)
			mut out := [][]u8{len: levels.len}
			for level, data in levels {
				w := if h.pixel_width >> level > 0 { h.pixel_width >> level } else { u32(1) }
				ht := if h.pixel_height >> level > 0 { h.pixel_height >> level } else { u32(1) }
				slice := int(((w + 3) / 4) * ((ht + 3) / 4) * 16)
				for s in 0 .. int(layers) {
					if (s + 1) * slice > data.len {
						return error('UASTC level ${level} is too short')
					}
					out[level] << basisu.transcode_uastc_slice(data[s * slice..(s + 1) * slice],
						w, ht, target, true) or {
						return error('Failed to transcode mip level ${level} from UASTC to ${target}: ${err.msg()}')
					}
				}
			}
			return out, format
		}
		ktx2_color_model_etc1s {
			format := pick(is_srgb, .etc2_rgb8_unorm_srgb, .etc2_rgb8_unorm)
			if !supported.supports(format) {
				return error('Format not supported by this GPU: ${format}')
			}
			return levels, format
		}
		else {
			return error('Unsupported texture format: KTX2 colour model ${model}')
		}
	}
}
