module image

// TextureAtlasBuilder packs images in input order into shelves, without rotation
// or format conversion. max_size bounds the packing canvas, not the output:
// the returned Image and existing TextureAtlasLayout are cropped to used space.
// Padding is zero-filled on every side of each image, not edge extrusion.
// Shelf packing is deterministic but not optimal; a failed fit may be possible
// with a different input order or a larger max_size. Layout indices match input.
pub struct TextureAtlasBuilder {
pub:
	max_size [2]u32 = [u32(2048), 2048]!
	padding  [2]u32
	format   TextureFormat = .rgba8_unorm_srgb
}

// build validates all buffers and arithmetic before allocating the packed
// pixels. Sampler/asset usage use Image defaults; callers can override them.
// Empty input, zero extents, mixed formats and malformed buffers are errors.
pub fn (b TextureAtlasBuilder) build(images []Image) !(Image, TextureAtlasLayout) {
	if images.len == 0 || b.max_size[0] == 0 || b.max_size[1] == 0 {
		return error('atlas requires images and positive maximum dimensions')
	}
	bpp := u64(b.format.bytes_per_pixel())
	mut layout := TextureAtlasLayout{}
	mut x := u64(0)
	mut y := u64(0)
	mut row_height := u64(0)
	mut width := u64(0)
	mut height := u64(0)
	for im in images {
		if im.width == 0 || im.height == 0 || im.format != b.format {
			return error('atlas images must have positive dimensions and the configured format')
		}
		// Divide before multiplying: even u32 dimensions can overflow u64
		// after bytes-per-pixel multiplication.
		if u64(im.width) * u64(im.height) > u64(2147483647) / bpp {
			return error('atlas source exceeds supported buffer length')
		}
		if u64(im.data.len) != u64(im.width) * u64(im.height) * bpp {
			return error('atlas image buffer length does not match dimensions and format')
		}
		pw := u64(im.width) + u64(b.padding[0]) * 2
		ph := u64(im.height) + u64(b.padding[1]) * 2
		if pw > b.max_size[0] || ph > b.max_size[1] {
			return error('padded image exceeds atlas maximum dimensions')
		}
		if x + pw > b.max_size[0] {
			x = 0
			y += row_height
			row_height = 0
		}
		if y + ph > b.max_size[1] {
			return error('images do not fit atlas shelves')
		}
		left := x + b.padding[0]
		top := y + b.padding[1]
		layout.add_texture([u32(left), u32(top), u32(left + im.width), u32(top + im.height)]!)
		x += pw
		if ph > row_height {
			row_height = ph
		}
		if x > width {
			width = x
		}
		height = y + row_height
	}
	if width * height > u64(2147483647) / bpp {
		return error('atlas output exceeds supported buffer length')
	}
	layout.size = [u32(width), u32(height)]!
	// Do not use Image.new: its u32 width*height arithmetic can wrap.
	mut output := Image{
		width:  u32(width)
		height: u32(height)
		format: b.format
		data:   []u8{len: int(width * height * bpp)}
	}
	for i, im in images {
		r := layout.textures[i]
		stride := int(u64(im.width) * bpp)
		for row in 0 .. int(im.height) {
			src := row * stride
			dst := int(((u64(r[1]) + u64(row)) * width + r[0]) * bpp)
			copy(mut output.data[dst..dst + stride], im.data[src..src + stride])
		}
	}
	return output, layout
}
