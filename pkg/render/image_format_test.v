module render

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.image

// Images with mips, layers and block-compressed formats upload to sokol's
// dummy device with the right shape.
fn test_image_textures_on_dummy_device() {
	mut a := app.App.new()
	a.add_plugins(asset.AssetPlugin{})
	a.add_plugins(RenderPlugin{})
	mut ctx := context()
	ctx.init_headless()!
	_ := ctx.capabilities.compressed_image_formats

	mut bc7 := image.Image{
		width:           64
		height:          64
		format:          .bc7_rgba_unorm_srgb
		mip_level_count: 7
	}
	bc7.data = []u8{len: bc7.expected_data_size()}
	if ctx.capabilities.compressed_image_formats.bc {
		g := prepare_image(&bc7, mut ctx)!
		assert g.texture.descriptor.mip_levels == 7
		assert g.texture.descriptor.dimension == .d2
		assert g.texture.descriptor.image_format? == .bc7_rgba_unorm_srgb
	} else {
		// The dummy device samples no compressed format: a clear error.
		prepare_image(&bc7, mut ctx) or {
			assert err.msg().contains('cannot sample bc7_rgba_unorm_srgb')
		}
	}
	d := image_texture_descriptor(&bc7)!
	assert d.mip_levels == 7 && d.image_format? == .bc7_rgba_unorm_srgb

	mut arr := image.Image.new(8, 32, .rgba8_unorm_srgb)
	arr.reinterpret_stacked_2d_as_array(4)!
	ga := prepare_image(&arr, mut ctx)!
	assert ga.texture.descriptor.dimension == .d2_array && ga.texture.descriptor.layers == 4

	mut cube := image.Image{
		width:                   4
		height:                  4
		depth:                   6
		format:                  .rgba16_float
		mip_level_count:         3
		texture_view_descriptor: image.TextureViewDescriptor{
			dimension: .cube
		}
	}
	cube.data = []u8{len: cube.expected_data_size()}
	gc := prepare_image(&cube, mut ctx)!
	assert gc.texture.descriptor.dimension == .cube && gc.texture.descriptor.mip_levels == 3

	mut cube_array := cube
	cube_array.texture_view_descriptor = image.TextureViewDescriptor{
		dimension: .cube_array
	}
	if _ := prepare_image(&cube_array, mut ctx) {
		assert false, 'cube arrays are a gap'
	}
	mut short := image.Image.new(8, 8, .rgba8_unorm)
	short.data = []u8{len: 10}
	if _ := prepare_image(&short, mut ctx) {
		assert false, 'data of the wrong size must fail'
	}
}

fn test_image_descriptor_srgb() {
	srgb := image.Image.new(4, 4, .rgba8_unorm_srgb)
	assert image_texture_descriptor(&srgb)!.is_srgb()
	mut bc7 := image.Image{
		width:  4
		height: 4
		format: .bc7_rgba_unorm
	}
	bc7.data = []u8{len: 16}
	d := image_texture_descriptor(&bc7)!
	assert !d.is_srgb() && d.format == .rgba8_unorm
}
