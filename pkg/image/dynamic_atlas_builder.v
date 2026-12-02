module image

// DynamicTextureAtlasBuilder adds images one at a time to an existing
// atlas image and layout (Bevy's `DynamicTextureAtlasBuilder`, which
// allocates with guillotiere; this one packs shelves). The allocator area
// leaves `padding` free at the right and bottom edges; each allocation is
// the image plus `padding` and the image goes at its bottom-right, so
// images are `padding` apart and off the top and left edges.
pub struct DynamicTextureAtlasBuilder {
pub:
	size    [2]u32
	padding u32
mut:
	shelves []Shelf
	next_y  u32
}

struct Shelf {
	y      u32
	height u32
mut:
	x u32
}

// DynamicTextureAtlasBuilder.new returns a builder for an atlas of `size`.
pub fn DynamicTextureAtlasBuilder.new(size [2]u32, padding u32) DynamicTextureAtlasBuilder {
	return DynamicTextureAtlasBuilder{
		size:    size
		padding: padding
	}
}

// allocate reserves `w` × `h` pixels and returns their top-left corner, or
// none when they do not fit. A shelf is reused when it is tall enough and
// at most half again as tall as the request, else a new shelf is opened.
fn (mut b DynamicTextureAtlasBuilder) allocate(w u32, h u32) ?[2]u32 {
	area_w := if b.size[0] > b.padding { b.size[0] - b.padding } else { u32(0) }
	area_h := if b.size[1] > b.padding { b.size[1] - b.padding } else { u32(0) }
	if w > area_w || h > area_h {
		return none
	}
	mut best := -1
	for i, s in b.shelves {
		if s.height >= h && s.height <= h + h / 2 + 1 && s.x + w <= area_w {
			if best < 0 || s.height < b.shelves[best].height {
				best = i
			}
		}
	}
	if best < 0 && b.next_y + h <= area_h {
		b.shelves << Shelf{
			y:      b.next_y
			height: h
		}
		b.next_y += h
		best = b.shelves.len - 1
	}
	if best < 0 {
		// Last resort: any shelf tall and wide enough.
		for i, s in b.shelves {
			if s.height >= h && s.x + w <= area_w {
				best = i
				break
			}
		}
	}
	if best < 0 {
		return none
	}
	at := [b.shelves[best].x, b.shelves[best].y]!
	b.shelves[best].x += w
	return at
}

// add_texture copies `texture` into `atlas_texture`, adds its rectangle to
// `layout` and returns its index (Bevy's `add_texture`). The formats must
// match.
pub fn (mut b DynamicTextureAtlasBuilder) add_texture(mut layout TextureAtlasLayout, texture &Image, mut atlas_texture Image) !int {
	if texture.format != atlas_texture.format {
		return error('dynamic atlas: texture format ${texture.format} does not match the atlas format ${atlas_texture.format}')
	}
	bpp := u64(atlas_texture.format.bytes_per_pixel())
	if u64(texture.data.len) != u64(texture.width) * u64(texture.height) * bpp {
		return error('dynamic atlas: cannot add uninitialized texture to atlas')
	}
	if u64(atlas_texture.data.len) != u64(atlas_texture.width) * u64(atlas_texture.height) * bpp {
		return error('dynamic atlas: cannot add texture to uninitialized atlas texture')
	}
	at := b.allocate(texture.width + b.padding, texture.height + b.padding) or {
		return error("dynamic atlas: couldn't allocate space to add the image requested")
	}
	x := at[0] + b.padding
	y := at[1] + b.padding
	row := int(u64(texture.width) * bpp)
	for ty in 0 .. int(texture.height) {
		dst := int(((u64(y) + u64(ty)) * u64(atlas_texture.width) + u64(x)) * bpp)
		src := ty * row
		copy(mut atlas_texture.data[dst..dst + row], texture.data[src..src + row])
	}
	return layout.add_texture([x, y, x + texture.width, y + texture.height]!)
}
