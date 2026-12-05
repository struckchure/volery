module image

import volery.pkg.asset
import volery.pkg.reflect

// Bevy's `.meta` form of the image settings, so `.meta` files written by
// Bevy load here and the ones written here read like Bevy's:
//
//	(
//	    format: FromExtension,               // or Format(Png)
//	    is_srgb: true,
//	    sampler: Default,                    // or Descriptor(ImageSamplerDescriptor(...))
//	    asset_usage: RenderAssetUsages("RENDER_WORLD | MAIN_WORLD"),
//	)
//
// Fields Volery's sampler does not have (`compare`, `border_color`,
// `label`) are written as `None` and ignored when read.

fn pascal(s string) string {
	mut out := ''
	for part in s.split('_') {
		if part.len > 0 {
			out += part[..1].to_upper() + part[1..]
		}
	}
	return out
}

fn address_mode_from(name string) !AddressMode {
	return match name {
		'ClampToEdge', 'clamp_to_edge' { .clamp_to_edge }
		'Repeat', 'repeat' { .repeat }
		'MirrorRepeat', 'mirror_repeat' { .mirror_repeat }
		'ClampToBorder', 'clamp_to_border' { .clamp_to_border }
		else { error('unknown address mode `${name}`') }
	}
}

fn filter_from(name string) !FilterMode {
	return match name {
		'Nearest', 'nearest' { .nearest }
		'Linear', 'linear' { .linear }
		else { error('unknown filter mode `${name}`') }
	}
}

fn variant_name(v reflect.Value) string {
	return if v.kind == .ident || v.kind == .str { v.text } else { v.name }
}

// to_ron writes the descriptor as Bevy's `ImageSamplerDescriptor(...)`.
pub fn (d ImageSamplerDescriptor) to_ron() reflect.Value {
	none_v := reflect.ident('None')
	return reflect.struct_value('ImageSamplerDescriptor', [
		reflect.Field{'address_mode_u', reflect.ident(pascal(d.address_mode_u.str()))},
		reflect.Field{'address_mode_v', reflect.ident(pascal(d.address_mode_v.str()))},
		reflect.Field{'address_mode_w', reflect.ident(pascal(d.address_mode_w.str()))},
		reflect.Field{'mag_filter', reflect.ident(pascal(d.mag_filter.str()))},
		reflect.Field{'min_filter', reflect.ident(pascal(d.min_filter.str()))},
		reflect.Field{'mipmap_filter', reflect.ident(pascal(d.mipmap_filter.str()))},
		reflect.Field{'lod_min_clamp', reflect.number(reflect.float32_text(d.lod_min_clamp))},
		reflect.Field{'lod_max_clamp', reflect.number(reflect.float32_text(d.lod_max_clamp))},
		reflect.Field{'compare', none_v},
		reflect.Field{'anisotropy_clamp', reflect.number(d.anisotropy_clamp.str())},
		reflect.Field{'border_color', none_v},
		reflect.Field{'label', none_v},
	])
}

// from_ron reads Bevy's `ImageSamplerDescriptor(...)` (or Volery's field
// names); missing fields keep their values.
pub fn (mut d ImageSamplerDescriptor) from_ron(v reflect.Value) ! {
	for f in v.fields {
		match f.name {
			'address_mode_u' { d.address_mode_u = address_mode_from(variant_name(f.value))! }
			'address_mode_v' { d.address_mode_v = address_mode_from(variant_name(f.value))! }
			'address_mode_w' { d.address_mode_w = address_mode_from(variant_name(f.value))! }
			'mag_filter' { d.mag_filter = filter_from(variant_name(f.value))! }
			'min_filter' { d.min_filter = filter_from(variant_name(f.value))! }
			'mipmap_filter' { d.mipmap_filter = filter_from(variant_name(f.value))! }
			'lod_min_clamp' { d.lod_min_clamp = f32(f.value.as_f64()!) }
			'lod_max_clamp' { d.lod_max_clamp = f32(f.value.as_f64()!) }
			'anisotropy_clamp' { d.anisotropy_clamp = u16(f.value.as_i64()!) }
			else {}
		}
	}
}

// to_ron writes Bevy's `ImageSampler`: `Default` or `Descriptor(...)`.
pub fn (s ImageSampler) to_ron() reflect.Value {
	if s.is_default {
		return reflect.ident('Default')
	}
	return reflect.tuple_value('Descriptor', [s.descriptor.to_ron()])
}

// from_ron reads `Default`, `Descriptor(ImageSamplerDescriptor(...))`, or
// Bevy's shorthands `Linear` and `Nearest`.
pub fn (mut s ImageSampler) from_ron(v reflect.Value) ! {
	match variant_name(v) {
		'Default' {
			s.is_default = true
		}
		'Linear', 'Nearest' {
			f := filter_from(variant_name(v))!
			s.is_default = false
			s.descriptor = ImageSamplerDescriptor{
				mag_filter:    f
				min_filter:    f
				mipmap_filter: f
			}
		}
		'Descriptor' {
			s.is_default = false
			mut d := ImageSamplerDescriptor{}
			if v.items.len > 0 {
				d.from_ron(v.items[0])!
			}
			s.descriptor = d
		}
		else {
			if v.kind == .struct_ && v.name == '' {
				// Volery's own field form.
				if d := v.field('is_default') {
					s.is_default = d.b
				}
				if d := v.field('descriptor') {
					s.descriptor.from_ron(d)!
				}
				return
			}
			return error('unknown variant `${variant_name(v)}` of ImageSampler')
		}
	}
}

// to_ron writes Bevy's `RenderAssetUsages("RENDER_WORLD | MAIN_WORLD")`.
pub fn (u RenderAssetUsages) to_ron() reflect.Value {
	mut flags := []string{}
	if u.render_world {
		flags << 'RENDER_WORLD'
	}
	if u.main_world {
		flags << 'MAIN_WORLD'
	}
	return reflect.tuple_value('RenderAssetUsages', [reflect.str_value(flags.join(' | '))])
}

// from_ron reads the bitflags string.
pub fn (mut u RenderAssetUsages) from_ron(v reflect.Value) ! {
	text := if v.items.len > 0 { v.items[0].text } else { v.text }
	u.render_world = text.contains('RENDER_WORLD')
	u.main_world = text.contains('MAIN_WORLD')
}

fn format_setting_name(f ImageFormatSetting) string {
	return match f {
		.from_extension { 'FromExtension' }
		.png { 'Png' }
		.jpeg { 'Jpeg' }
		.bmp { 'Bmp' }
		.tga { 'Tga' }
		.qoi { 'Qoi' }
		.hdr { 'Hdr' }
		.ktx2 { 'Ktx2' }
		.dds { 'Dds' }
		.basis { 'Basis' }
	}
}

fn format_setting_from(name string) !ImageFormatSetting {
	return match name.to_lower() {
		'png' { .png }
		'jpeg' { .jpeg }
		'bmp' { .bmp }
		'tga' { .tga }
		'qoi' { .qoi }
		'hdr' { .hdr }
		'ktx2' { .ktx2 }
		'dds' { .dds }
		'basis' { .basis }
		else { error('unknown image format `${name}`') }
	}
}

// to_ron writes the settings in Bevy's `.meta` shape.
pub fn (s ImageLoaderSettings) to_ron() reflect.Value {
	format := if s.format == .from_extension {
		reflect.ident('FromExtension')
	} else {
		reflect.tuple_value('Format', [reflect.ident(format_setting_name(s.format))])
	}
	return reflect.struct_value('', [
		reflect.Field{'format', format},
		reflect.Field{'is_srgb', reflect.boolean(s.is_srgb)},
		reflect.Field{'sampler', s.sampler.to_ron()},
		reflect.Field{'asset_usage', s.asset_usage.to_ron()},
		reflect.Field{'texture_format', if f := s.texture_format {
			reflect.tuple_value('Some', [reflect.str_value(f.wgpu_name())])
		} else {
			reflect.ident('None')
		}},
		reflect.Field{'array_layout', if l := s.array_layout {
			reflect.tuple_value('Some', [l.to_ron()])
		} else {
			reflect.ident('None')
		}},
	])
}

// to_ron writes Bevy's `RowCount(rows: 4)` and the other variants.
pub fn (l ImageArrayLayout) to_ron() reflect.Value {
	n := fn (v u32) reflect.Value {
		return reflect.number(v.str())
	}
	return match l.kind {
		.row_count {
			reflect.struct_value('RowCount', [reflect.Field{'rows', n(l.rows)}])
		}
		.row_height {
			reflect.struct_value('RowHeight', [reflect.Field{'pixels', n(l.pixels)}])
		}
		.grid_count {
			reflect.struct_value('GridCount', [reflect.Field{'columns', n(l.columns)},
				reflect.Field{'rows', n(l.rows)}])
		}
		.grid_size {
			reflect.struct_value('GridSize', [
				reflect.Field{'tile_width_pixels', n(l.tile_width)},
				reflect.Field{'tile_height_pixels', n(l.tile_height)},
			])
		}
	}
}

// ImageArrayLayout.from_ron reads Bevy's variants.
pub fn ImageArrayLayout.from_ron(v reflect.Value) !ImageArrayLayout {
	u := fn [v] (name string) !u32 {
		f := v.field(name) or { return error('missing field `${name}`') }
		return u32(f.as_i64()!)
	}
	return match v.name {
		'RowCount' {
			ImageArrayLayout{
				kind: .row_count
				rows: u('rows')!
			}
		}
		'RowHeight' {
			ImageArrayLayout{
				kind:   .row_height
				pixels: u('pixels')!
			}
		}
		'GridCount' {
			ImageArrayLayout{
				kind:    .grid_count
				columns: u('columns')!
				rows:    u('rows')!
			}
		}
		'GridSize' {
			ImageArrayLayout{
				kind:        .grid_size
				tile_width:  u('tile_width_pixels')!
				tile_height: u('tile_height_pixels')!
			}
		}
		else { error('unknown variant `${v.name}` of ImageArrayLayout') }
	}
}

// from_ron reads Bevy's `.meta` settings; missing fields keep their
// defaults.
pub fn (mut s ImageLoaderSettings) from_ron(v reflect.Value) ! {
	for f in v.fields {
		match f.name {
			'format' {
				name := variant_name(f.value)
				s.format = match name {
					'FromExtension', 'Guess', 'from_extension' {
						ImageFormatSetting.from_extension
					}
					'Format' {
						format_setting_from(variant_name(f.value.items[0] or {
							return error('`Format` needs a format')
						}))!
					}
					else {
						format_setting_from(name)!
					}
				}
			}
			'is_srgb' {
				s.is_srgb = f.value.b
			}
			'sampler' {
				s.sampler.from_ron(f.value)!
			}
			'asset_usage' {
				s.asset_usage.from_ron(f.value)!
			}
			'texture_format' {
				inner := if f.value.kind == .tuple && f.value.name == 'Some' && f.value.items.len == 1 {
					f.value.items[0]
				} else {
					f.value
				}
				if inner.kind == .str {
					s.texture_format = TextureFormat.from_wgpu_name(inner.text)!
				} else {
					s.texture_format = none
				}
			}
			'array_layout' {
				if f.value.kind == .tuple && f.value.name == 'Some' && f.value.items.len == 1 {
					s.array_layout = ImageArrayLayout.from_ron(f.value.items[0])!
				} else if f.value.kind == .struct_ {
					s.array_layout = ImageArrayLayout.from_ron(f.value)!
				} else {
					s.array_layout = none
				}
			}
			else {}
		}
	}
}

// ImageSaverSettings chooses the saved format (Bevy's struct); PNG is the
// one Volery writes.
pub struct ImageSaverSettings {
pub:
	// format is the file format; `from_extension` takes it from the path.
	format ImageFormatSetting = .from_extension
}

// ImageSaver saves images (Bevy's `ImageSaver`), as PNG, and the `.meta`
// that loads them back with `ImageLoader` and the image's sampler and
// colour space.
pub struct ImageSaver {}

// save encodes `img` for `path`.
pub fn (s &ImageSaver) save(img &Image, settings &ImageSaverSettings, path asset.AssetPath) !asset.SaveOutput {
	format := if settings.format == .from_extension {
		ext := path.extension().all_after_last('.')
		if ext == '' {
			return error('Asset path `${path}` has no extension')
		}
		ImageFormat.from_extension(ext) or { return error('Unknown extension `${ext}`') }
	} else {
		ImageFormat.from_extension(format_setting_name(settings.format).to_lower()) or {
			return error('unsupported format')
		}
	}
	if format != .png {
		return error('Saving images as ${format} is not supported')
	}
	if img.data.len == 0 {
		return error('Image has no data')
	}
	bytes := encode_png(img)!
	loader_settings := ImageLoaderSettings{
		format:      .png
		is_srgb:     img.format == .rgba8_unorm_srgb
		sampler:     img.sampler
		asset_usage: img.asset_usage
	}
	return asset.SaveOutput{
		bytes:           bytes
		loader:          reflect.type_path[ImageLoader]()
		loader_settings: loader_settings.to_ron()
	}
}
