module image

import os
import time
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.color
import volery.pkg.reflect

// Bevy's `examples/asset/files/bevy_pixel_dark_with_meta.png.meta` settings.
const bevy_meta = '(
    meta_format_version: "1.0",
    asset: Load(
        loader: "bevy_image::image_loader::ImageLoader",
        settings: (
            format: FromExtension,
            is_srgb: true,
            sampler: Descriptor (ImageSamplerDescriptor(
                address_mode_u: ClampToEdge,
                address_mode_v: ClampToEdge,
                address_mode_w: ClampToEdge,
                mag_filter: Nearest,
                min_filter: Nearest,
                mipmap_filter: Nearest,
                lod_min_clamp: 0,
                lod_max_clamp: 32.0,
                compare: None,
                anisotropy_clamp: 1,
                border_color: None,
                label: None,
            )),
            asset_usage: RenderAssetUsages("RENDER_WORLD | MAIN_WORLD"),
        ),
    ),
)'

fn test_reads_bevys_meta() {
	m := asset.AssetMeta.parse(bevy_meta)!
	s := reflect.from_value[ImageLoaderSettings](m.settings)!
	assert s.format == .from_extension
	assert s.is_srgb
	assert !s.sampler.is_default
	assert s.sampler.descriptor.mag_filter == .nearest
	assert s.sampler.descriptor.lod_max_clamp == 32
	assert s.asset_usage.main_world && s.asset_usage.render_world
}

fn test_settings_round_trip() {
	s := ImageLoaderSettings{
		format:      .png
		is_srgb:     false
		sampler:     ImageSampler{
			is_default: false
			descriptor: ImageSamplerDescriptor{
				address_mode_u: .repeat
				mag_filter:     .linear
			}
		}
		asset_usage: RenderAssetUsages{
			main_world: false
		}
	}
	text := s.to_ron().to_ron_with('    ')
	assert text.contains('format: Format(Png)')
	assert text.contains('sampler: Descriptor(ImageSamplerDescriptor(')
	assert text.contains('address_mode_u: Repeat')
	assert text.contains('asset_usage: RenderAssetUsages("RENDER_WORLD")')
	back := reflect.from_value[ImageLoaderSettings](reflect.parse_ron(text)!)!
	assert back.format == .png && !back.is_srgb
	assert back.sampler.descriptor.address_mode_u == .repeat
	assert back.sampler.descriptor.mag_filter == .linear
	assert !back.asset_usage.main_world
}

// Saved with `ImageSaver` into a memory source, the image loads back with
// the sampler from the written `.meta`.
fn test_save_and_load_back() {
	mut dir := &asset.MemoryDir{}
	mut a := app.App.new()
	asset.register_asset_source(mut a, 'mem', asset.AssetSourceBuilder{
		reader: fn [dir] () asset.AssetReader {
			return asset.MemoryAssetReader{dir}
		}
		writer: fn [dir] () asset.AssetWriter {
			return asset.MemoryAssetWriter{dir}
		}
	})
	a.add_plugins(asset.AssetPlugin{})
	a.add_plugins(ImagePlugin{})
	mut img := Image.new_fill(4, 2, [u8(10), 20, 30, 255], .rgba8_unorm)
	img.sampler = ImageSampler{
		is_default: false
	}
	server := a.world().resource[asset.AssetServer]()
	asset.save_using_saver[ImageSaver, Image, ImageSaverSettings](server, &ImageSaver{},
		'mem://art.png', &img, &ImageSaverSettings{})!
	meta := asset.AssetMeta.parse(dir.get('art.png.meta')?.bytestr())!
	assert meta.loader == reflect.type_path[ImageLoader]()
	h := server.load[Image]('mem://art.png')
	server.pin(h.id)!
	for _ in 0 .. 500 {
		a.update()
		if server.load_state('mem://art.png') in [.loaded, .failed] {
			break
		}
		time.sleep(2 * time.millisecond)
	}
	got := a.world().resource[asset.Assets[Image]]().get_handle(h)?
	assert got.width == 4 && got.height == 2
	assert got.format == .rgba8_unorm
	assert !got.sampler.is_default
	assert got.pixel_rgba8(3, 1) == [u8(10), 20, 30, 255]!
	// A path without an extension cannot pick a format.
	asset.save_using_saver[ImageSaver, Image, ImageSaverSettings](server, &ImageSaver{},
		'mem://noext', &img, &ImageSaverSettings{}) or {
		assert err.msg().contains('has no extension')
		return
	}
	assert false
	_ = os.getpid()
}

fn test_set_color_at() {
	mut img := Image.new(2, 2, .rgba8_unorm)
	img.set_color_at(1, 1, color.srgb(1, 0, 0))!
	assert img.pixel_rgba8(1, 1) == [u8(255), 0, 0, 255]!
	img.set_color_at(2, 0, color.srgb(1, 0, 0)) or { return }
	assert false
}
