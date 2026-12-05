module render

import volery.pkg.image
import volery.internal.sokol_gfx as sg

// image_pixel_format returns sokol's format for an image format.
pub fn image_pixel_format(f image.TextureFormat) sg.PixelFormat {
	return match f {
		.rgba8_unorm_srgb { .srgb8a8 }
		.rgba8_unorm { .rgba8 }
		.rgba32_float { .rgba32f }
		.r8_unorm { .r8 }
		.r8_snorm { .r8sn }
		.r8_uint { .r8ui }
		.r8_sint { .r8si }
		.r16_unorm { .r16 }
		.r16_snorm { .r16sn }
		.r16_uint { .r16ui }
		.r16_sint { .r16si }
		.r16_float { .r16f }
		.rg8_unorm { .rg8 }
		.rg8_snorm { .rg8sn }
		.rg8_uint { .rg8ui }
		.rg8_sint { .rg8si }
		.r32_uint { .r32ui }
		.r32_sint { .r32si }
		.r32_float { .r32f }
		.rg16_unorm { .rg16 }
		.rg16_snorm { .rg16sn }
		.rg16_uint { .rg16ui }
		.rg16_sint { .rg16si }
		.rg16_float { .rg16f }
		.rgba8_snorm { .rgba8sn }
		.rgba8_uint { .rgba8ui }
		.rgba8_sint { .rgba8si }
		.bgra8_unorm { .bgra8 }
		.bgra8_unorm_srgb { .sbgr8a8 }
		.rgb10a2_unorm { .rgb10a2 }
		.rg11b10_ufloat { .rg11b10f }
		.rgb9e5_ufloat { .rgb9e5 }
		.rg32_uint { .rg32ui }
		.rg32_sint { .rg32si }
		.rg32_float { .rg32f }
		.rgba16_unorm { .rgba16 }
		.rgba16_snorm { .rgba16sn }
		.rgba16_uint { .rgba16ui }
		.rgba16_sint { .rgba16si }
		.rgba16_float { .rgba16f }
		.rgba32_uint { .rgba32ui }
		.rgba32_sint { .rgba32si }
		.bc1_rgba_unorm { .bc1_rgba }
		.bc2_rgba_unorm { .bc2_rgba }
		.bc3_rgba_unorm { .bc3_rgba }
		.bc3_rgba_unorm_srgb { .bc3_srgba }
		.bc4_r_unorm { .bc4_r }
		.bc4_r_snorm { .bc4_rsn }
		.bc5_rg_unorm { .bc5_rg }
		.bc5_rg_snorm { .bc5_rgsn }
		.bc6h_rgb_ufloat { .bc6h_rgbuf }
		.bc6h_rgb_float { .bc6h_rgbf }
		.bc7_rgba_unorm { .bc7_rgba }
		.bc7_rgba_unorm_srgb { .bc7_srgba }
		.etc2_rgb8_unorm { .etc2_rgb8 }
		.etc2_rgb8_unorm_srgb { .etc2_srgb8 }
		.etc2_rgb8a1_unorm { .etc2_rgb8a1 }
		.etc2_rgba8_unorm { .etc2_rgba8 }
		.etc2_rgba8_unorm_srgb { .etc2_srgb8a8 }
		.eac_r11_unorm { .eac_r11 }
		.eac_r11_snorm { .eac_r11sn }
		.eac_rg11_unorm { .eac_rg11 }
		.eac_rg11_snorm { .eac_rg11sn }
		.astc_4x4_unorm { .astc_4x4_rgba }
		.astc_4x4_unorm_srgb { .astc_4x4_srgba }
	}
}

// compressed_image_formats returns the compressed families the device
// samples (Bevy's `CompressedImageFormats::from_features`); it needs a
// device.
pub fn compressed_image_formats() image.CompressedImageFormats {
	return image.CompressedImageFormats{
		bc:       sg.query_pixelformat(.bc7_rgba).sample && sg.query_pixelformat(.bc3_rgba).sample
		astc_ldr: sg.query_pixelformat(.astc_4x4_rgba).sample
		etc2:     sg.query_pixelformat(.etc2_rgba8).sample
	}
}

// image_texture_descriptor returns the texture an image uploads to: its
// view dimension, layers and mip levels.
pub fn image_texture_descriptor(img &image.Image) !TextureDescriptor {
	dim := match img.view_dimension() {
		.d2 {
			if img.depth != 1 {
				return error('a 2D view of an image with ${img.depth} layers')
			}
			TextureDimension.d2
		}
		.d2_array {
			TextureDimension.d2_array
		}
		.cube {
			if img.depth != 6 {
				return error('a cube map needs 6 layers, not ${img.depth}')
			}
			TextureDimension.cube
		}
		.d3 {
			TextureDimension.d3
		}
		.d1, .cube_array {
			return error('${img.view_dimension()} images are not supported (sokol has none)')
		}
	}
	return TextureDescriptor{
		label:        'image'
		width:        int(img.width)
		height:       int(img.height)
		layers:       int(img.depth)
		mip_levels:   int(img.mip_level_count)
		dimension:    dim
		format:       TextureFormat.from_image(img.format) or { TextureFormat.rgba8_unorm }
		image_format: img.format
	}
}
