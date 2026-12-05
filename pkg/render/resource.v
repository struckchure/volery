module render

import volery.pkg.image
import volery.internal.sokol_gfx as sg

// GPU resources (Bevy's `render_resource`): buffers, textures, views and
// samplers over sokol_gfx. Upstream sokol has no in-place updates: a
// resource is immutable (filled at creation, or written then sealed) or
// transient (written each frame it is used, the data does not survive the
// frame). Bevy's persistent "write_buffer" pattern maps to transient
// buffers written every frame they are bound.

// BufferKind is what a buffer is bound as.
pub enum BufferKind {
	vertex
	index
	storage
}

// BufferUpdate says how a buffer gets its data.
pub enum BufferUpdate {
	immutable // data given at creation
	transient // written every frame it is used
}

// GpuBuffer is a GPU buffer (Bevy's `Buffer`).
pub struct GpuBuffer {
pub:
	handle sg.Buffer
	size   int
	kind   BufferKind
	update BufferUpdate
}

// storage_buffers_supported reports whether the backend has storage
// buffers (not GL 4.1 or the dummy backend; Bevy's WebGL2 limits apply).
// On GLES3 the shaders are GLSL ES 3.00, without storage buffers, whatever
// ES version the device runs.
pub fn storage_buffers_supported() bool {
	return sg.query_features().compute && sg.query_backend() != .gles3
}

fn check_kind(kind BufferKind, label string) ! {
	if kind == .storage && !storage_buffers_supported() {
		return error('render: buffer `${label}`: storage buffers are not supported by this backend')
	}
}

fn buffer_usage(kind BufferKind, update BufferUpdate) C.sg_buffer_usage {
	return C.sg_buffer_usage{
		vertex_buffer:   kind == .vertex
		index_buffer:    kind == .index
		storage_buffer:  kind == .storage
		write_transient: update == .transient
	}
}

// create_buffer_with_data creates an immutable buffer holding `data`
// (Bevy's `RenderDevice::create_buffer_with_data`).
pub fn create_buffer_with_data(kind BufferKind, data []u8, label string) !GpuBuffer {
	if data.len == 0 {
		return error('render: buffer `${label}` has no data')
	}
	check_kind(kind, label)!
	desc := sg.BufferDesc{
		size:  uint(data.len)
		usage: buffer_usage(kind, .immutable)
		data:  sg.array_range(data)
		label: &char(label.str)
	}
	h := sg.make_buffer(&desc)
	if sg.query_buffer_state(h) != .valid {
		return error('render: creating buffer `${label}` failed')
	}
	return GpuBuffer{
		handle: h
		size:   data.len
		kind:   kind
		update: .immutable
	}
}

// create_transient_buffer creates a buffer of `size` bytes written every
// frame it is used.
pub fn create_transient_buffer(kind BufferKind, size int, label string) !GpuBuffer {
	check_kind(kind, label)!
	desc := sg.BufferDesc{
		size:  uint(size)
		usage: buffer_usage(kind, .transient)
		label: &char(label.str)
	}
	h := sg.make_buffer(&desc)
	if sg.query_buffer_state(h) != .valid {
		return error('render: creating buffer `${label}` failed')
	}
	return GpuBuffer{
		handle: h
		size:   size
		kind:   kind
		update: .transient
	}
}

// write writes this frame's data at `offset` of a transient buffer.
pub fn (b &GpuBuffer) write(data []u8, offset int) ! {
	if b.update != .transient {
		return error('render: write on an immutable buffer')
	}
	if offset + data.len > b.size {
		return error('render: write of ${data.len} bytes at ${offset} overflows a ${b.size}-byte buffer')
	}
	desc := sg.WriteBufferDesc{
		src: C.sg_write_buffer_source{
			data: sg.array_range(data)
		}
		dst: C.sg_buffer_location{
			buffer: b.handle
			offset: uint(offset)
		}
	}
	sg.write_buffer_transient(&desc)
}

// is_valid queries this handle on the current device only. Numeric handles may
// recycle after reopen; this is not an identity check across device epochs.
pub fn (b &GpuBuffer) is_valid() bool {
	return sg.is_valid() && b.handle.id != 0 && sg.query_buffer_state(b.handle) == .valid
}

// destroy frees the buffer.
pub fn (b &GpuBuffer) destroy() {
	sg.destroy_buffer(b.handle)
}

// TextureFormat is a GPU texel format (the wgpu names Bevy uses; only the
// formats sokol supports on every backend).
pub enum TextureFormat {
	rgba8_unorm
	rgba8_unorm_srgb
	bgra8_unorm
	r8_unorm
	rg8_unorm
	rgba16_float
	rg16_float  // motion vectors (Bevy's MOTION_VECTOR_PREPASS_FORMAT)
	rgba32_uint // the deferred G-buffer (Bevy's DEFERRED_PREPASS_FORMAT)
	r8_uint     // deferred lighting pass ids (Bevy's DEFERRED_LIGHTING_PASS_ID_FORMAT)
	r16_float   // SSAO depth and visibility where storage-writable
	r32_uint    // SSAO depth differences (packed edges)
	rgba32_float
	r32_float
	rg11b10_float
	depth32_float
	depth24_plus_stencil8
	rgb9e5_ufloat // shared-exponent RGB (the Tony McMapface LUT)
}

// pixel_format returns the sokol format.
pub fn (f TextureFormat) pixel_format() sg.PixelFormat {
	return match f {
		.rgba8_unorm { .rgba8 }
		.rgba8_unorm_srgb { .srgb8a8 }
		.bgra8_unorm { .bgra8 }
		.r8_unorm { .r8 }
		.rg8_unorm { .rg8 }
		.rgba16_float { .rgba16f }
		.rg16_float { .rg16f }
		.rgba32_uint { .rgba32ui }
		.r8_uint { .r8ui }
		.r16_float { .r16f }
		.r32_uint { .r32ui }
		.rgba32_float { .rgba32f }
		.r32_float { .r32f }
		.rg11b10_float { .rg11b10f }
		.depth32_float { .depth }
		.depth24_plus_stencil8 { .depth_stencil }
		.rgb9e5_ufloat { .rgb9e5 }
	}
}

// bytes_per_pixel returns the texel size.
pub fn (f TextureFormat) bytes_per_pixel() int {
	return match f {
		.r8_unorm { 1 }
		.rg8_unorm { 2 }
		.rg16_float { 4 }
		.rgba32_uint { 16 }
		.r8_uint { 1 }
		.r16_float { 2 }
		.r32_uint { 4 }
		.rgba8_unorm, .rgba8_unorm_srgb, .bgra8_unorm, .r32_float, .rg11b10_float,
		.depth32_float, .depth24_plus_stencil8, .rgb9e5_ufloat {
			4
		}
		.rgba16_float { 8 }
		.rgba32_float { 16 }
	}
}

// is_depth reports whether the format is a depth format.
pub fn (f TextureFormat) is_depth() bool {
	return f in [.depth32_float, .depth24_plus_stencil8]
}

// TextureFormat.from_image maps an `Image` format to a render format, for
// the image formats render targets also use.
pub fn TextureFormat.from_image(f image.TextureFormat) ?TextureFormat {
	return match f {
		.rgba8_unorm_srgb { .rgba8_unorm_srgb }
		.rgba8_unorm { .rgba8_unorm }
		.rgba32_float { .rgba32_float }
		.r8_unorm { .r8_unorm }
		.rg8_unorm { .rg8_unorm }
		.rgba16_float { .rgba16_float }
		.r16_float { .r16_float }
		.r32_float { .r32_float }
		.rg11b10_ufloat { .rg11b10_float }
		.rgb9e5_ufloat { .rgb9e5_ufloat }
		else { none }
	}
}

// TextureDimension is a texture's shape.
pub enum TextureDimension {
	d2
	d2_array
	cube
	d3
}

fn (d TextureDimension) image_type() sg.ImageType {
	return match d {
		.d2 { ._2d }
		.d2_array { .array }
		.cube { .cube }
		.d3 { ._3d }
	}
}

// TextureUsages are what a texture is used for (Bevy's bitflags).
pub struct TextureUsages {
pub:
	texture_binding   bool = true
	render_attachment bool
	resolve_target    bool // the resolve target of a multisampled attachment
	storage_binding   bool
	transient         bool // written every frame
}

// TextureDescriptor describes a texture (Bevy's `TextureDescriptor`).
// `layers` is the array length, 6 for a cube, the depth for `d3`.
pub struct TextureDescriptor {
pub:
	label        string
	width        int @[required]
	height       int @[required]
	layers       int              = 1
	mip_levels   int              = 1
	sample_count int              = 1
	format       TextureFormat    = .rgba8_unorm_srgb
	dimension    TextureDimension = .d2
	usage        TextureUsages
	// image_format, when set, is the texel format instead of `format`: an
	// image's format, possibly block-compressed.
	image_format ?image.TextureFormat
}

// is_srgb reports whether the texture decodes sRGB (its image format when
// it has one).
pub fn (d &TextureDescriptor) is_srgb() bool {
	if f := d.image_format {
		return f.is_srgb()
	}
	return d.format == .rgba8_unorm_srgb
}

// key identifies descriptors that can share a texture.
pub fn (d &TextureDescriptor) key() string {
	u := d.usage
	fmt := if f := d.image_format { 1000 + int(f) } else { int(d.format) }
	return '${d.width}x${d.height}x${d.layers}:${d.mip_levels}:${d.sample_count}:${fmt}:${int(d.dimension)}:${u.texture_binding}${u.render_attachment}${u.resolve_target}${u.storage_binding}${u.transient}'
}

// Texture is a GPU image with the views its usage needs (Bevy's
// `Texture` + `TextureView`).
pub struct Texture {
pub:
	image           sg.Image
	view            sg.View // sampling view, when `usage.texture_binding`
	attachment_view sg.View // colour or depth attachment view, when `usage.render_attachment`
	descriptor      TextureDescriptor
}

// create_texture creates a texture; `data` (all mips and layers, tightly
// packed) may be empty for attachments and transient textures.
pub fn create_texture(d TextureDescriptor, data []u8) !Texture {
	if d.width <= 0 || d.height <= 0 {
		return error('render: texture `${d.label}` has size ${d.width}x${d.height}')
	}
	depth := d.image_format == none && d.format.is_depth()
	mut pixel_format := d.format.pixel_format()
	if f := d.image_format {
		pixel_format = image_pixel_format(f)
		if !sg.query_pixelformat(pixel_format).sample {
			return error('render: texture `${d.label}`: this device cannot sample ${f}')
		}
	}
	mut desc := sg.ImageDesc{
		@type:        d.dimension.image_type()
		width:        d.width
		height:       d.height
		num_slices:   d.layers
		num_mipmaps:  d.mip_levels
		pixel_format: pixel_format
		sample_count: d.sample_count
		label:        &char(d.label.str)
		usage:        C.sg_image_usage{
			storage_image:            d.usage.storage_binding
			color_attachment:         d.usage.render_attachment && !depth
			depth_stencil_attachment: d.usage.render_attachment && depth
			resolve_attachment:       d.usage.resolve_target
			write_transient:          d.usage.transient
		}
	}
	if data.len > 0 {
		desc.data = sg.array_range(data)
	}
	img := sg.make_image(&desc)
	if sg.query_image_state(img) != .valid {
		return error('render: creating texture `${d.label}` failed')
	}
	mut view := sg.View{}
	if d.usage.texture_binding {
		vd := sg.ViewDesc{
			texture: C.sg_texture_view_desc{
				image: img
			}
		}
		view = sg.make_view(&vd)
	}
	mut att := sg.View{}
	if d.usage.resolve_target {
		vd := sg.ViewDesc{
			resolve_attachment: C.sg_image_view_desc{
				image: img
			}
		}
		att = sg.make_view(&vd)
	} else if d.usage.render_attachment {
		mut vd := sg.ViewDesc{}
		if depth {
			vd.depth_stencil_attachment = C.sg_image_view_desc{
				image: img
			}
		} else {
			vd.color_attachment = C.sg_image_view_desc{
				image: img
			}
		}
		att = sg.make_view(&vd)
	}
	return Texture{
		image:           img
		view:            view
		attachment_view: att
		descriptor:      d
	}
}

// write_transient writes this frame's texels into the first `rows` rows of
// mip 0, layer 0 of a texture made with `usage.transient` (Bevy's
// `RenderQueue::write_texture`). Such a texture must be written every frame
// it is used; sokol copies `data` before returning.
pub fn (t &Texture) write_transient(data []u8, bytes_per_row int, rows int) {
	sg.write_image_transient(&sg.WriteImageDesc{
		src:  C.sg_write_image_source{
			data:          sg.array_range(data)
			bytes_per_row: bytes_per_row
		}
		dst:  C.sg_image_location{
			image: t.image
		}
		size: C.sg_image_extent{
			width:      t.descriptor.width
			height:     rows
			num_slices: 1
		}
	})
}

// is_valid checks the image and descriptor-required views on the current device.
// Numeric handles may recycle after reopen; never use an old wrapper to prove
// identity or destruction after a new device has already been set up.
pub fn (t &Texture) is_valid() bool {
	if !sg.is_valid() || t.image.id == 0 || sg.query_image_state(t.image) != .valid {
		return false
	}
	if t.descriptor.usage.texture_binding
		&& (t.view.id == 0 || sg.query_view_state(t.view) != .valid) {
		return false
	}
	if (t.descriptor.usage.render_attachment || t.descriptor.usage.resolve_target)
		&& (t.attachment_view.id == 0 || sg.query_view_state(t.attachment_view) != .valid) {
		return false
	}
	return true
}

// destroy frees the texture and its views.
pub fn (t &Texture) destroy() {
	if t.view.id != 0 {
		sg.destroy_view(t.view)
	}
	if t.attachment_view.id != 0 {
		sg.destroy_view(t.attachment_view)
	}
	if t.image.id != 0 {
		sg.destroy_image(t.image)
	}
}

// SamplerDescriptor describes a sampler (Bevy's `ImageSamplerDescriptor`
// plus a compare function for shadow samplers).
pub struct SamplerDescriptor {
pub:
	address_mode_u   image.AddressMode = .clamp_to_edge
	address_mode_v   image.AddressMode = .clamp_to_edge
	address_mode_w   image.AddressMode = .clamp_to_edge
	mag_filter       image.FilterMode  = .linear
	min_filter       image.FilterMode  = .linear
	mipmap_filter    image.FilterMode  = .linear
	lod_min_clamp    f32
	lod_max_clamp    f32 = 32.0
	anisotropy_clamp u16 = 1
	compare          ?CompareFunction
}

// CompareFunction is a depth comparison.
pub enum CompareFunction {
	never
	less
	equal
	less_equal
	greater
	not_equal
	greater_equal
	always
}

fn (c CompareFunction) sg() sg.CompareFunc {
	return match c {
		.never { .never }
		.less { .less }
		.equal { .equal }
		.less_equal { .less_equal }
		.greater { .greater }
		.not_equal { .not_equal }
		.greater_equal { .greater_equal }
		.always { .always }
	}
}

// SamplerDescriptor.from_image converts an image's sampler descriptor.
pub fn SamplerDescriptor.from_image(d image.ImageSamplerDescriptor) SamplerDescriptor {
	return SamplerDescriptor{
		address_mode_u:   d.address_mode_u
		address_mode_v:   d.address_mode_v
		address_mode_w:   d.address_mode_w
		mag_filter:       d.mag_filter
		min_filter:       d.min_filter
		mipmap_filter:    d.mipmap_filter
		lod_min_clamp:    d.lod_min_clamp
		lod_max_clamp:    d.lod_max_clamp
		anisotropy_clamp: d.anisotropy_clamp
	}
}

fn filter(f image.FilterMode) sg.Filter {
	return match f {
		.nearest { .nearest }
		.linear { .linear }
	}
}

fn wrap(a image.AddressMode) sg.Wrap {
	return match a {
		.clamp_to_edge { .clamp_to_edge }
		.repeat { .repeat }
		.mirror_repeat { .mirrored_repeat }
		.clamp_to_border { .clamp_to_border }
	}
}

// Sampler is a GPU sampler.
pub struct Sampler {
pub:
	handle     sg.Sampler
	descriptor SamplerDescriptor
}

// create_sampler creates a sampler.
pub fn create_sampler(d SamplerDescriptor) !Sampler {
	mut desc := sg.SamplerDesc{
		min_filter:     filter(d.min_filter)
		mag_filter:     filter(d.mag_filter)
		mipmap_filter:  filter(d.mipmap_filter)
		wrap_u:         wrap(d.address_mode_u)
		wrap_v:         wrap(d.address_mode_v)
		wrap_w:         wrap(d.address_mode_w)
		min_lod:        d.lod_min_clamp
		max_lod:        d.lod_max_clamp
		max_anisotropy: u32(d.anisotropy_clamp)
	}
	if c := d.compare {
		desc.compare = c.sg()
	}
	h := sg.make_sampler(&desc)
	if sg.query_sampler_state(h) != .valid {
		return error('render: creating a sampler failed')
	}
	return Sampler{
		handle:     h
		descriptor: d
	}
}

// is_valid queries this sampler on the current device only. Numeric handles may
// recycle after reopen, so old wrappers cannot establish cross-epoch identity.
pub fn (s &Sampler) is_valid() bool {
	return sg.is_valid() && s.handle.id != 0 && sg.query_sampler_state(s.handle) == .valid
}

// destroy frees the sampler.
pub fn (s &Sampler) destroy() {
	sg.destroy_sampler(s.handle)
}
