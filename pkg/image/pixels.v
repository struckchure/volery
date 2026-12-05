module image

import volery.pkg.color

// set_color_at writes `c` into the RGBA8 pixel at (x, y), sRGB-encoded for
// `rgba8_unorm_srgb` and linear for `rgba8_unorm` (Bevy's
// `Image::set_color_at`).
pub fn (mut img Image) set_color_at(x u32, y u32, c color.Color) ! {
	if x >= img.width || y >= img.height {
		return error('pixel (${x}, ${y}) is outside the ${img.width}×${img.height} image')
	}
	px := match img.format {
		.rgba8_unorm_srgb { c.to_srgba().to_u8_array() }
		.rgba8_unorm { c.to_linear().to_u8_array() }
		else { return error('set_color_at does not support ${img.format}') }
	}
	i := int(y * img.width + x) * 4
	for k in 0 .. 4 {
		img.data[i + k] = px[k]
	}
}
