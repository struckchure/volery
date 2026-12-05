module image

import volery.pkg.asset
import volery.internal.tinyexr

// ExrTextureLoader loads OpenEXR images as `rgba32_float` (Bevy's loader,
// behind its `exr` feature: `-d volery_exr` here, with tinyexr from
// `v run tools/deps.vsh --exr`). `ImagePlugin` registers it for `.exr`.
pub struct ExrTextureLoader {}

// ExrTextureLoaderSettings is Bevy's settings struct.
pub struct ExrTextureLoaderSettings {
pub mut:
	asset_usage RenderAssetUsages
}

pub fn (l &ExrTextureLoader) extensions() []string {
	return ['exr']
}

pub fn (l &ExrTextureLoader) load(bytes []u8, s &ExrTextureLoaderSettings, mut _ asset.LoadContext) !Image {
	mut img := decode_exr(bytes)!
	img.asset_usage = s.asset_usage
	return img
}

// decode_exr decodes an EXR file to an `rgba32_float` image.
pub fn decode_exr(bytes []u8) !Image {
	w, h, px := tinyexr.load(bytes)!
	mut img := Image{
		width:  u32(w)
		height: u32(h)
		format: .rgba32_float
		data:   []u8{len: px.len * 4}
	}
	unsafe {
		vmemcpy(img.data.data, px.data, img.data.len)
	}
	return img
}

// encode_exr encodes an `rgba32_float` image as EXR (full floats).
pub fn encode_exr(img &Image) ![]u8 {
	if img.format != .rgba32_float {
		return error('encode_exr needs an rgba32_float image, not ${img.format}')
	}
	mut px := []f32{len: img.data.len / 4}
	unsafe {
		vmemcpy(px.data, img.data.data, img.data.len)
	}
	return tinyexr.save(px, int(img.width), int(img.height), false)
}
