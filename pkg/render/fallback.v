module render

// FallbackImage is a 1x1 opaque white texture of every dimension, bound
// where a material has no texture (Bevy's `FallbackImage`), and
// `FallbackImageZero` the transparent black variant. Both use the default
// linear sampler.
pub struct FallbackImage {
pub:
	d2       Texture
	d2_array Texture
	cube     Texture
	d3       Texture
	sampler  Sampler
}

fn fallback_texture(dim TextureDimension, pixel []u8, label string) !Texture {
	layers := if dim == .cube { 6 } else { 1 }
	mut data := []u8{cap: pixel.len * layers}
	for _ in 0 .. layers {
		data << pixel
	}
	return create_texture(TextureDescriptor{
		label:     label
		width:     1
		height:    1
		layers:    layers
		format:    .rgba8_unorm_srgb
		dimension: dim
	}, data)
}

// FallbackImage.new creates the fallback textures for `pixel` (RGBA8).
pub fn FallbackImage.new(pixel []u8) !FallbackImage {
	return FallbackImage{
		d2:       fallback_texture(.d2, pixel, 'fallback_image_d2')!
		d2_array: fallback_texture(.d2_array, pixel, 'fallback_image_d2_array')!
		cube:     fallback_texture(.cube, pixel, 'fallback_image_cube')!
		d3:       fallback_texture(.d3, pixel, 'fallback_image_d3')!
		sampler:  create_sampler(SamplerDescriptor{})!
	}
}

// destroy releases the fallback textures and their shared sampler.
pub fn (f &FallbackImage) destroy() {
	f.d2.destroy()
	f.d2_array.destroy()
	f.cube.destroy()
	f.d3.destroy()
	f.sampler.destroy()
}

// texture returns the fallback of dimension `d`.
pub fn (f &FallbackImage) texture(d TextureDimension) Texture {
	return match d {
		.d2 { f.d2 }
		.d2_array { f.d2_array }
		.cube { f.cube }
		.d3 { f.d3 }
	}
}
