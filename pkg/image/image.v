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

// ImageFormat is a file format (Bevy's `ImageFormat`).
pub enum ImageFormat {
	png
	jpeg
	bmp
	tga
	qoi
	hdr
	ktx2
	dds
	basis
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
		'ktx2' { .ktx2 }
		'dds' { .dds }
		'basis' { .basis }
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
	// depth is Bevy's `size.depth_or_array_layers`: a 3D image's depth, or
	// a 2D image's array layers (6 for a cube map); 1 for a plain image.
	depth     u32 = 1
	dimension ImageDimension
	format    TextureFormat = .rgba8_unorm_srgb
	// mip_level_count is the number of mip levels in `data` (Bevy's
	// `texture_descriptor.mip_level_count`).
	mip_level_count u32 = 1
	// data_order is how `data` orders layers and mips.
	data_order TextureDataOrder
	// texture_view_descriptor sets how the image is sampled, as an array or
	// a cube map; none samples a 2D image with layers as an array.
	texture_view_descriptor ?TextureViewDescriptor
	data                    []u8
	sampler                 ImageSampler
	asset_usage             RenderAssetUsages
}

// array_layers returns the number of layers (1 for a 3D image).
pub fn (img &Image) array_layers() u32 {
	return if img.dimension == .d3 { u32(1) } else { img.depth }
}

// view_dimension returns how the image is sampled: its view descriptor's
// dimension, else wgpu's default for its size.
pub fn (img &Image) view_dimension() TextureViewDimension {
	if d := img.texture_view_descriptor {
		return d.dimension
	}
	return if img.dimension == .d3 {
		.d3
	} else if img.depth > 1 {
		.d2_array
	} else {
		.d2
	}
}

// mip_size returns mip level `level`'s width, height and depth (or layers).
pub fn (img &Image) mip_size(level u32) (u32, u32, u32) {
	w := if img.width >> level > 0 { img.width >> level } else { u32(1) }
	h := if img.height >> level > 0 { img.height >> level } else { u32(1) }
	d := if img.dimension != .d3 {
		img.depth
	} else if img.depth >> level > 0 {
		img.depth >> level
	} else {
		u32(1)
	}
	return w, h, d
}

// mip_level_size returns the bytes of mip level `level`, every layer or
// slice of it.
pub fn (img &Image) mip_level_size(level u32) int {
	w, h, d := img.mip_size(level)
	return img.format.surface_size(w, h) * int(d)
}

// expected_data_size returns the bytes `data` must hold for the size,
// format, layers and mip levels.
pub fn (img &Image) expected_data_size() int {
	mut n := 0
	for level in 0 .. img.mip_level_count {
		n += img.mip_level_size(level)
	}
	return n
}

// mip_major_data returns `data` ordered every layer of mip 0, then every
// layer of mip 1, and so on (the order sokol uploads).
pub fn (img &Image) mip_major_data() ![]u8 {
	if img.data.len != img.expected_data_size() {
		return error('image data is ${img.data.len} bytes, expected ${img.expected_data_size()}')
	}
	layers := img.array_layers()
	if img.data_order == .mip_major || layers == 1 || img.mip_level_count == 1 {
		return img.data
	}
	// Layer-major: layer 0 mips 0..n, layer 1 mips 0..n, ...
	mut layer_offsets := []int{len: int(img.mip_level_count)}
	mut per_layer := 0
	for level in 0 .. img.mip_level_count {
		layer_offsets[level] = per_layer
		w, h, _ := img.mip_size(level)
		per_layer += img.format.surface_size(w, h)
	}
	mut out := []u8{cap: img.data.len}
	for level in 0 .. img.mip_level_count {
		w, h, _ := img.mip_size(level)
		size := img.format.surface_size(w, h)
		for layer in 0 .. int(layers) {
			start := layer * per_layer + layer_offsets[level]
			out << img.data[start..start + size]
		}
	}
	return out
}

// with_texture_format returns the image in format `f`: RGBA8 to R8 or RG8
// keeps the first channels (Bevy decodes grayscale without expanding it
// then), other formats of the same texel size are reinterpreted.
pub fn (img &Image) with_texture_format(f TextureFormat) !Image {
	if f == img.format {
		return *img
	}
	rgba8 := img.format in [.rgba8_unorm, .rgba8_unorm_srgb]
	if rgba8 && f in [.r8_unorm, .rg8_unorm] {
		keep := f.block_copy_size()
		mut data := []u8{cap: img.data.len / 4 * keep}
		for i := 0; i < img.data.len; i += 4 {
			for k in 0 .. keep {
				data << img.data[i + k]
			}
		}
		return Image{
			...img
			format: f
			data:   data
		}
	}
	if !f.is_compressed() && !img.format.is_compressed()
		&& f.block_copy_size() == img.format.block_copy_size() {
		return Image{
			...img
			format: f
		}
	}
	return error('cannot convert a ${img.format} image to ${f}')
}

// create_stacked_array_from_2d_grid returns the tiles of a `rows` ×
// `columns` grid as an array, row by row (Bevy's method).
pub fn (img &Image) create_stacked_array_from_2d_grid(rows u32, columns u32) !Image {
	if rows * columns < 2 {
		return error('NotEnoughLayers')
	}
	if img.dimension != .d2 || img.depth != 1 {
		return error('create_stacked_array_from_2d_grid needs a single-layer 2D image')
	}
	if img.format.is_compressed() {
		return error('create_stacked_array_from_2d_grid needs an uncompressed image')
	}
	if img.height % rows != 0 || img.width % columns != 0 {
		return error('a ${img.width}×${img.height} image does not split into ${columns}×${rows} tiles')
	}
	tw := int(img.width / columns)
	th := int(img.height / rows)
	px := img.format.block_copy_size()
	mut data := []u8{cap: img.data.len}
	for ty in 0 .. int(rows) {
		for tx in 0 .. int(columns) {
			for y in 0 .. th {
				row := (ty * th + y) * int(img.width) + tx * tw
				data << img.data[row * px..(row + tw) * px]
			}
		}
	}
	return Image{
		...img
		width:                   u32(tw)
		height:                  u32(th)
		depth:                   rows * columns
		data:                    data
		texture_view_descriptor: TextureViewDescriptor{
			dimension: .d2_array
		}
	}
}

// ImageArrayLayoutKind names Bevy's `ImageArrayLayout` variants.
pub enum ImageArrayLayoutKind {
	row_count
	row_height
	grid_count
	grid_size
}

// ImageArrayLayout is Bevy's `ImageArrayLayout`: `row_count` uses `rows`,
// `row_height` `pixels`, `grid_count` `columns` and `rows`, `grid_size`
// `tile_width` and `tile_height`.
pub struct ImageArrayLayout {
pub:
	kind        ImageArrayLayoutKind
	rows        u32
	pixels      u32
	columns     u32
	tile_width  u32
	tile_height u32
}

// apply returns `img` laid out as an array.
pub fn (l ImageArrayLayout) apply(img Image) !Image {
	mut out := img
	match l.kind {
		.row_count {
			out.reinterpret_stacked_2d_as_array(l.rows)!
		}
		.row_height {
			if l.pixels == 0 {
				return error('row_height needs pixels')
			}
			out.reinterpret_stacked_2d_as_array(img.height / l.pixels)!
		}
		.grid_count {
			out = img.create_stacked_array_from_2d_grid(l.rows, l.columns)!
		}
		.grid_size {
			if l.tile_width == 0 || l.tile_height == 0 {
				return error('grid_size needs a tile size')
			}
			out = img.create_stacked_array_from_2d_grid(img.height / l.tile_height, img.width / l.tile_width)!
		}
	}
	return out
}

// reinterpret_stacked_2d_as_array turns a 2D image of `layers` images
// stacked vertically into an array of them (Bevy's method).
pub fn (mut img Image) reinterpret_stacked_2d_as_array(layers u32) ! {
	if img.dimension != .d2 || img.depth != 1 {
		return error('reinterpret_stacked_2d_as_array needs a single-layer 2D image')
	}
	if layers == 0 || img.height % layers != 0 {
		return error('image height ${img.height} is not a multiple of ${layers} layers')
	}
	img.height /= layers
	img.depth = layers
	img.texture_view_descriptor = TextureViewDescriptor{
		dimension: .d2_array
	}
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
		data:      []u8{len: format.surface_size(width, height) * int(depth)}
	}
}

// Image.new returns an image of `format` with zeroed pixels.
pub fn Image.new(width u32, height u32, format TextureFormat) Image {
	return Image{
		width:  width
		height: height
		format: format
		data:   []u8{len: format.surface_size(width, height)}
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
	ktx2
	dds
	basis
}

// ImageLoaderSettings is the `.meta` settings shape of `ImageLoader`.
pub struct ImageLoaderSettings {
pub mut:
	format      ImageFormatSetting = .from_extension
	is_srgb     bool               = true
	sampler     ImageSampler
	asset_usage RenderAssetUsages
	// array_layout reads the image as an array of images.
	array_layout ?ImageArrayLayout
	// texture_format replaces the decoded format (Bevy's setting): RGBA8
	// keeps its first channels for R8/RG8, formats of the same texel size are
	// reinterpreted.
	texture_format ?TextureFormat
}

// ImageLoader loads images (Bevy's `ImageLoader`).
pub struct ImageLoader {}

// extensions lists the supported extensions.
pub fn (l &ImageLoader) extensions() []string {
	mut exts := ['png', 'jpg', 'jpeg', 'bmp', 'tga', 'qoi', 'hdr', 'ktx2', 'dds']
	$if volery_basis_universal ? {
		exts << 'basis'
	}
	return exts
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
		.ktx2 { ImageFormat.ktx2 }
		.dds { ImageFormat.dds }
		.basis { ImageFormat.basis }
	}
	mut img := decode(bytes, fmt, s.is_srgb)!
	img.sampler = s.sampler
	img.asset_usage = s.asset_usage
	if f := s.texture_format {
		img = img.with_texture_format(f)!
	}
	if layout := s.array_layout {
		img = layout.apply(img)!
	}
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
		.ktx2 {
			return ktx2_buffer_to_image(bytes, supported_compressed_formats(), is_srgb)!
		}
		.dds {
			return dds_buffer_to_image(bytes, supported_compressed_formats(), is_srgb)!
		}
		.basis {
			return basis_buffer_to_image(bytes, supported_compressed_formats(), is_srgb)!
		}
	}
}

// ImagePlugin registers the `Image` asset and its loader (Bevy's
// `ImagePlugin`).
pub struct ImagePlugin {
pub:
	default_sampler ImageSamplerDescriptor
	// default_compressed_image_processor_extensions are the extensions the
	// compressed image processor handles without a `.meta` (with
	// `-d volery_compressed_image_saver` in processed mode).
	default_compressed_image_processor_extensions []string
}

// compressed_image_processor is the name of Bevy's image processor.
pub const compressed_image_processor = 'LoadTransformAndSave<ImageLoader, IdentityAssetTransformer<Image>, CompressedImageSaver>'

// build registers the asset type and loader.
pub fn (p ImagePlugin) build(mut a app.App) {
	asset.init_asset[Image](mut a)
	asset.register_loader[ImageLoader, Image, ImageLoaderSettings](mut a, ImageLoader{})
	$if volery_exr ? {
		asset.register_loader[ExrTextureLoader, Image, ExrTextureLoaderSettings](mut a,
			ExrTextureLoader{})
	}
	$if volery_compressed_image_saver ? {
		if asset.has_processor(mut a) {
			asset.register_load_transform_and_save[ImageLoader, ImageLoaderSettings, Image, asset.IdentityAssetTransformer[Image], asset.IdentitySettings, Image, CompressedImageSaver, CompressedImageSaverSettings](mut a,
				ImageLoader{}, asset.IdentityAssetTransformer[Image]{}, CompressedImageSaver{})
			for ext in p.default_compressed_image_processor_extensions {
				asset.set_default_processor(mut a, compressed_image_processor, ext)
			}
		}
	}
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
		else {
			return error('UnsupportedTextureFormat(${img.format})')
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
