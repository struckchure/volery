// Module image is Bevy's `bevy_image`: the `Image` asset, its loader and
// settings (the `.meta` shape), texture atlases and decoders. PNG, JPEG,
// BMP, TGA and QOI are decoded by Wuffs (`volery.internal.wuffs`, C, since
// 2026-11-15: it publishes faster decoding than the pure-V decoders had
// shown); Radiance HDR is decoded here. EXR, KTX2, Basis and DDS are
// deferred (spec §2).
module image

import volery.pkg.asset
import volery.pkg.app
import volery.pkg.math
import volery.internal.wuffs

// TextureFormat is the subset of wgpu formats images use so far (names as
// in Bevy's serialised settings).
pub enum TextureFormat {
	rgba8_unorm_srgb
	rgba8_unorm
	rgba32_float
	r8_unorm
}

// bytes_per_pixel returns the pixel size of the format.
pub fn (f TextureFormat) bytes_per_pixel() int {
	return match f {
		.rgba8_unorm_srgb, .rgba8_unorm { 4 }
		.rgba32_float { 16 }
		.r8_unorm { 1 }
	}
}

// ImageFormat is a file format (Bevy's `ImageFormat`).
pub enum ImageFormat {
	png
	jpeg
	bmp
	tga
	qoi
	hdr
}

// ImageFormat.from_extension maps an extension to a format.
pub fn ImageFormat.from_extension(ext string) ?ImageFormat {
	return match ext.to_lower() {
		'png' { .png }
		'jpg', 'jpeg' { .jpeg }
		'bmp' { .bmp }
		'tga' { .tga }
		'qoi' { .qoi }
		'hdr' { .hdr }
		else { none }
	}
}

// AddressMode is a sampler's address mode (wgpu names).
pub enum AddressMode {
	clamp_to_edge
	repeat
	mirror_repeat
	clamp_to_border
}

// FilterMode is a sampler's filter (wgpu names).
pub enum FilterMode {
	nearest
	linear
}

// ImageSamplerDescriptor describes a sampler (Bevy's struct).
pub struct ImageSamplerDescriptor {
pub mut:
	address_mode_u   AddressMode = .clamp_to_edge
	address_mode_v   AddressMode = .clamp_to_edge
	address_mode_w   AddressMode = .clamp_to_edge
	mag_filter       FilterMode  = .nearest
	min_filter       FilterMode  = .nearest
	mipmap_filter    FilterMode  = .nearest
	lod_min_clamp    f32
	lod_max_clamp    f32 = 32.0
	anisotropy_clamp u16 = 1
}

// ImageSampler chooses the default sampler or a descriptor (Bevy's
// `ImageSampler`).
pub struct ImageSampler {
pub mut:
	is_default bool = true
	descriptor ImageSamplerDescriptor
}

// RenderAssetUsages says where an asset's data lives (Bevy's bitflags,
// `RENDER_WORLD | MAIN_WORLD` by default).
pub struct RenderAssetUsages {
pub mut:
	main_world   bool = true
	render_world bool = true
}

// Image is a texture's pixels and how to sample it (Bevy's `Image`).
pub struct Image {
pub mut:
	width  u32
	height u32
	// depth is a 3D image's depth (Bevy's `size.depth_or_array_layers`
	// with `TextureDimension::D3`); 1 for 2D images. Slices follow each
	// other in `data`.
	depth       u32 = 1
	dimension   ImageDimension
	format      TextureFormat = .rgba8_unorm_srgb
	data        []u8
	sampler     ImageSampler
	asset_usage RenderAssetUsages
}

// ImageDimension is an image's dimensionality (Bevy's `TextureDimension`
// for images: 2D, or 3D for volumes such as irradiance volumes).
pub enum ImageDimension {
	d2
	d3
}

// Image.new_3d returns a 3D image of `format` with zeroed voxels, `depth`
// slices of `width` × `height`.
pub fn Image.new_3d(width u32, height u32, depth u32, format TextureFormat) Image {
	return Image{
		width:     width
		height:    height
		depth:     depth
		dimension: .d3
		format:    format
		data:      []u8{len: int(width * height * depth) * format.bytes_per_pixel()}
	}
}

// Image.new returns an image of `format` with zeroed pixels.
pub fn Image.new(width u32, height u32, format TextureFormat) Image {
	return Image{
		width:  width
		height: height
		format: format
		data:   []u8{len: int(width * height) * format.bytes_per_pixel()}
	}
}

// Image.new_fill returns an image filled with one pixel value.
pub fn Image.new_fill(width u32, height u32, pixel []u8, format TextureFormat) Image {
	mut img := Image.new(width, height, format)
	for i := 0; i < img.data.len; i += pixel.len {
		for j, b in pixel {
			img.data[i + j] = b
		}
	}
	return img
}

// size returns the size in pixels.
pub fn (img &Image) size() math.Vec2 {
	return math.Vec2{f32(img.width), f32(img.height)}
}

// aspect_ratio returns width / height.
pub fn (img &Image) aspect_ratio() f32 {
	return f32(img.width) / f32(img.height)
}

// pixel_rgba8 returns the RGBA8 pixel at (x, y).
pub fn (img &Image) pixel_rgba8(x u32, y u32) [4]u8 {
	i := int(y * img.width + x) * 4
	return [img.data[i], img.data[i + 1], img.data[i + 2], img.data[i + 3]]!
}

// ImageFormatSetting is the loader's format choice (Bevy's
// `ImageFormatSetting`).
pub enum ImageFormatSetting {
	from_extension
	png
	jpeg
	bmp
	tga
	qoi
	hdr
}

// ImageLoaderSettings is the `.meta` settings shape of `ImageLoader`.
pub struct ImageLoaderSettings {
pub mut:
	format      ImageFormatSetting = .from_extension
	is_srgb     bool               = true
	sampler     ImageSampler
	asset_usage RenderAssetUsages
}

// ImageLoader loads images (Bevy's `ImageLoader`).
pub struct ImageLoader {}

// extensions lists the supported extensions.
pub fn (l &ImageLoader) extensions() []string {
	return ['png', 'jpg', 'jpeg', 'bmp', 'tga', 'qoi', 'hdr']
}

// load decodes an image.
pub fn (l &ImageLoader) load(bytes []u8, s &ImageLoaderSettings, mut ctx asset.LoadContext) !Image {
	fmt := match s.format {
		.from_extension {
			ImageFormat.from_extension(ctx.path.extension().all_after_last('.')) or {
				return error('unknown image extension `${ctx.path.extension()}`')
			}
		}
		.png { ImageFormat.png }
		.jpeg { ImageFormat.jpeg }
		.bmp { ImageFormat.bmp }
		.tga { ImageFormat.tga }
		.qoi { ImageFormat.qoi }
		.hdr { ImageFormat.hdr }
	}
	mut img := decode(bytes, fmt, s.is_srgb)!
	img.sampler = s.sampler
	img.asset_usage = s.asset_usage
	return img
}

// decode decodes bytes of a known format.
pub fn decode(bytes []u8, fmt ImageFormat, is_srgb bool) !Image {
	rgba8 := if is_srgb { TextureFormat.rgba8_unorm_srgb } else { TextureFormat.rgba8_unorm }
	match fmt {
		.png {
			mut img := from_wuffs(wuffs.decode(.png, bytes)!)
			img.format = rgba8
			return img
		}
		.jpeg {
			mut img := from_wuffs(wuffs.decode(.jpeg, bytes)!)
			img.format = rgba8
			return img
		}
		.bmp {
			mut img := from_wuffs(wuffs.decode(.bmp, bytes)!)
			img.format = rgba8
			return img
		}
		.tga {
			mut img := decode_tga(bytes)!
			img.format = rgba8
			return img
		}
		.qoi {
			mut img := decode_qoi(bytes)!
			img.format = rgba8
			return img
		}
		.hdr {
			return decode_hdr(bytes)!
		}
	}
}

// ImagePlugin registers the `Image` asset and its loader (Bevy's
// `ImagePlugin`).
pub struct ImagePlugin {
pub:
	default_sampler ImageSamplerDescriptor
}

// build registers the asset type and loader.
pub fn (p ImagePlugin) build(mut a app.App) {
	asset.init_asset[Image](mut a)
	asset.register_loader[ImageLoader, Image, ImageLoaderSettings](mut a, ImageLoader{})
}

// TextureAtlasLayout is a grid or list of rectangles in one image (Bevy's
// `TextureAtlasLayout`).
pub struct TextureAtlasLayout {
pub mut:
	size     [2]u32
	textures [][4]u32 // min x, min y, max x, max y
}

// TextureAtlasLayout.from_grid builds a grid layout (Bevy's `TextureAtlasLayout::from_grid`).
pub fn TextureAtlasLayout.from_grid(tile [2]u32, columns u32, rows u32, padding ?[2]u32, offset ?[2]u32) TextureAtlasLayout {
	pad := padding or { [u32(0), 0]! }
	off := offset or { [u32(0), 0]! }
	mut out := TextureAtlasLayout{}
	mut max_x := u32(0)
	mut max_y := u32(0)
	for y in 0 .. rows {
		for x in 0 .. columns {
			x0 := off[0] + x * (tile[0] + pad[0]) + if x > 0 { u32(0) } else { 0 }
			y0 := off[1] + y * (tile[1] + pad[1])
			out.textures << [x0, y0, x0 + tile[0], y0 + tile[1]]!
			if x0 + tile[0] > max_x {
				max_x = x0 + tile[0]
			}
			if y0 + tile[1] > max_y {
				max_y = y0 + tile[1]
			}
		}
	}
	out.size = [max_x, max_y]!
	return out
}

// add_texture adds a rectangle and returns its index.
pub fn (mut l TextureAtlasLayout) add_texture(rect [4]u32) int {
	l.textures << rect
	return l.textures.len - 1
}

// len returns the number of rectangles.
pub fn (l &TextureAtlasLayout) len() int {
	return l.textures.len
}

// pixel_alpha returns the alpha at (x, y), 1 for formats without alpha (the
// alpha of Bevy's `get_color_at`). It fails outside the image.
pub fn (img &Image) pixel_alpha(x u32, y u32) !f32 {
	if x >= img.width || y >= img.height {
		return error('OutOfBounds')
	}
	i := int(y * img.width + x)
	return match img.format {
		.rgba8_unorm_srgb, .rgba8_unorm {
			f32(img.data[i * 4 + 3]) / 255
		}
		.rgba32_float {
			unsafe { *(&f32(&img.data[i * 16 + 12])) }
		}
		.r8_unorm {
			f32(1)
		}
	}
}

// TextureAtlas selects one cell of an atlas layout (Bevy's `TextureAtlas`,
// which lives in `bevy_image`; `volery.pkg.sprite` still has its own).
pub struct TextureAtlas {
pub mut:
	layout asset.Handle[TextureAtlasLayout]
	index  int
}

// texture_rect returns the cell's rectangle in pixels, or none for a missing
// layout or index (Bevy's `TextureAtlas::texture_rect`).
pub fn (t TextureAtlas) texture_rect(layouts &asset.Assets[TextureAtlasLayout]) ?math.URect {
	l := layouts.get_handle(t.layout)?
	if t.index < 0 || t.index >= l.textures.len {
		return none
	}
	r := l.textures[t.index]
	return math.URect{math.UVec2{r[0], r[1]}, math.UVec2{r[2], r[3]}}
}
