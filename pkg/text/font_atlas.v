module text

import volery.internal.freetype
import volery.pkg.asset
import volery.pkg.image
import volery.pkg.math

// glyph_atlas_padding is the gap kept around every glyph in an atlas
// (Bevy's `GLYPH_ATLAS_PADDING`).
pub const glyph_atlas_padding = u32(2)

// GlyphAtlasLocation is where a glyph is in one atlas (Bevy's
// `GlyphAtlasLocation`).
pub struct GlyphAtlasLocation {
pub:
	glyph_index   int // into the atlas layout
	offset        math.Vec2
	is_alpha_mask bool
}

// GlyphAtlasInfo is a glyph's atlas texture, its rectangle there and its
// placement offset from the pen, `(left, -top)` in pixels (Bevy's
// `GlyphAtlasInfo`).
pub struct GlyphAtlasInfo {
pub:
	texture       asset.AssetId[image.Image]
	rect          math.Rect
	offset        math.Vec2
	is_alpha_mask bool
}

// FontAtlas is one atlas page: an RGBA8 sRGB image (white plus alpha for
// masks, decision Q3), its layout, its packer and its glyphs (Bevy's
// `FontAtlas`). The image is kept in the main world so later glyphs can be
// added; each addition marks it modified, and the render world uploads it
// again.
pub struct FontAtlas {
pub mut:
	builder              image.DynamicTextureAtlasBuilder
	glyph_to_atlas_index map[u32]GlyphAtlasLocation
	texture_atlas        image.TextureAtlasLayout
	texture              asset.Handle[image.Image]
}

// FontAtlas.new adds an empty `size` × `size` atlas image to `textures`.
// Atlases for `FontSmoothing.none` sample with nearest filtering.
pub fn FontAtlas.new(mut textures asset.Assets[image.Image], size u32, smoothing FontSmoothing) FontAtlas {
	mut img := image.Image.new_fill(size, size, [u8(0), 0, 0, 0], .rgba8_unorm_srgb)
	filter := if smoothing == .none { image.FilterMode.nearest } else { image.FilterMode.linear }
	img.sampler = image.ImageSampler{
		is_default: false
		descriptor: image.ImageSamplerDescriptor{
			mag_filter: filter
			min_filter: filter
		}
	}
	handle := textures.add(img)
	// Atlases are owned by the `FontAtlasSet` resource, not by components.
	textures.pin(handle.id) or {}
	return FontAtlas{
		builder:       image.DynamicTextureAtlasBuilder.new([size, size]!, glyph_atlas_padding)
		texture_atlas: image.TextureAtlasLayout{
			size: [size, size]!
		}
		texture:       handle
	}
}

// get_glyph_index returns where `glyph` is in this atlas.
pub fn (a &FontAtlas) get_glyph_index(glyph u32) ?GlyphAtlasLocation {
	return a.glyph_to_atlas_index[glyph] or { return none }
}

// has_glyph reports whether this atlas holds `glyph`.
pub fn (a &FontAtlas) has_glyph(glyph u32) bool {
	return glyph in a.glyph_to_atlas_index
}

// add_glyph copies a rasterised glyph into this atlas.
pub fn (mut a FontAtlas) add_glyph(mut textures asset.Assets[image.Image], glyph u32, texture &image.Image, offset math.Vec2, is_alpha_mask bool) ! {
	mut atlas_texture := textures.get_mut(a.texture.id) or {
		return text_error(.missing_atlas_texture, '')
	}
	index := a.builder.add_texture(mut a.texture_atlas, texture, mut atlas_texture) or {
		return text_error(.failed_to_add_glyph, '${glyph}')
	}
	a.glyph_to_atlas_index[glyph] = GlyphAtlasLocation{
		glyph_index:   index
		offset:        offset
		is_alpha_mask: is_alpha_mask
	}
}

// FontAtlasKey identifies the atlases of one raster configuration (Bevy's
// `FontAtlasKey`): face, size, variation coordinates, hinting and
// smoothing. There is no subpixel binning (decision Q4).
pub struct FontAtlasKey {
pub:
	face_id         u32 // `FaceData.id` (one per font bytes and face index)
	font_size_bits  u32
	variations_hash u64
	hinting         FontHinting
	font_smoothing  FontSmoothing
}

// packed returns the key as two words: face and size bits, and the
// variation hash mixed with the two flags.
pub fn (k FontAtlasKey) packed() (u64, u64) {
	flags := u64(int(k.hinting)) << 1 | u64(int(k.font_smoothing))
	return u64(k.face_id) << 32 | u64(k.font_size_bits), k.variations_hash * 4 + flags
}

// FontAtlasSet holds every atlas chain by key (Bevy's `FontAtlasSet`).
pub struct FontAtlasSet {
mut:
	index  map[u64]map[u64]int
	chains [][]FontAtlas
}

// get returns the atlases of `key`.
pub fn (s &FontAtlasSet) get(key FontAtlasKey) ?[]FontAtlas {
	hi, lo := key.packed()
	if inner := s.index[hi] {
		if i := inner[lo] {
			return s.chains[i]
		}
	}
	return none
}

fn (mut s FontAtlasSet) chain_index(key FontAtlasKey) int {
	hi, lo := key.packed()
	if hi !in s.index {
		s.index[hi] = map[u64]int{}
	}
	if i := s.index[hi][lo] {
		return i
	}
	s.chains << []FontAtlas{}
	s.index[hi][lo] = s.chains.len - 1
	return s.chains.len - 1
}

// has_glyph reports whether `glyph` is in the atlases of `key`.
pub fn (s &FontAtlasSet) has_glyph(glyph u32, key FontAtlasKey) bool {
	atlases := s.get(key) or { return false }
	return atlases.any(it.has_glyph(glyph))
}

// len returns the number of atlas chains.
pub fn (s &FontAtlasSet) len() int {
	return s.chains.len
}

// total_bytes sums the bytes of every atlas image.
pub fn (s &FontAtlasSet) total_bytes(images &asset.Assets[image.Image]) u64 {
	mut total := u64(0)
	for chain in s.chains {
		for a in chain {
			if img := images.get(a.texture.id) {
				total += u64(img.data.len)
			}
		}
	}
	return total
}

// clear drops every atlas, releasing their images.
pub fn (mut s FontAtlasSet) clear(mut images asset.Assets[image.Image]) {
	for chain in s.chains {
		for a in chain {
			images.unpin(a.texture.id) or {}
		}
	}
	s.index = map[u64]map[u64]int{}
	s.chains = [][]FontAtlas{}
}

// get_glyph_atlas_info finds `glyph` in a chain of atlases (Bevy's
// `get_glyph_atlas_info`).
pub fn get_glyph_atlas_info(atlases []FontAtlas, glyph u32) ?GlyphAtlasInfo {
	for a in atlases {
		if loc := a.get_glyph_index(glyph) {
			r := a.texture_atlas.textures[loc.glyph_index]
			return GlyphAtlasInfo{
				texture:       a.texture.id
				rect:          math.rect(f32(r[0]), f32(r[1]), f32(r[2]), f32(r[3]))
				offset:        loc.offset
				is_alpha_mask: loc.is_alpha_mask
			}
		}
	}
	return none
}

// GlyphRaster asks for one glyph at one configuration.
pub struct GlyphRaster {
pub:
	face      &FaceData
	coords    []f32 // design coordinates per axis; empty for static fonts
	font_size f32   // pixels
	glyph     u32
	hinting   FontHinting
	smoothing FontSmoothing
}

// key returns the atlas key of the raster configuration.
pub fn (r GlyphRaster) key() FontAtlasKey {
	return FontAtlasKey{
		face_id:         r.face.id
		font_size_bits:  unsafe { *(&u32(&r.font_size)) }
		variations_hash: hash_coords(r.coords)
		hinting:         r.hinting
		font_smoothing:  r.smoothing
	}
}

// GlyphTexture is a rasterised glyph: an RGBA8 sRGB image, its offset
// `(left, -top)` from the pen and whether it is a mask.
pub struct GlyphTexture {
pub:
	image         image.Image
	offset        math.Vec2
	is_alpha_mask bool
}

// get_outlined_glyph_texture rasterises a glyph (Bevy's
// `get_outlined_glyph_texture`, with FreeType instead of Swash). Masks are
// white with coverage as alpha, thresholded at 127 without smoothing;
// colour glyphs come from FreeType's premultiplied BGRA.
pub fn get_outlined_glyph_texture(r GlyphRaster) !GlyphTexture {
	mut face := unsafe { r.face }
	if r.coords.len > 0 {
		face.ft.set_variations(r.coords) or {}
	}
	hint := r.hinting.is_enabled() && r.smoothing == .anti_aliased
	g := face.ft.render(r.glyph, r.font_size, if hint {
		freetype.Hinting.light
	} else {
		freetype.Hinting.none
	}) or { return text_error(.failed_to_get_glyph_image, '${r.glyph}') }
	px := g.width * g.rows
	mut rgba := []u8{len: px * 4}
	if g.bgra {
		for i in 0 .. px {
			b := g.pixels[i * 4]
			gr := g.pixels[i * 4 + 1]
			rd := g.pixels[i * 4 + 2]
			a := g.pixels[i * 4 + 3]
			rgba[i * 4] = unpremultiply(rd, a)
			rgba[i * 4 + 1] = unpremultiply(gr, a)
			rgba[i * 4 + 2] = unpremultiply(b, a)
			rgba[i * 4 + 3] = a
		}
	} else {
		for i in 0 .. px {
			a := g.pixels[i]
			rgba[i * 4] = 255
			rgba[i * 4 + 1] = 255
			rgba[i * 4 + 2] = 255
			rgba[i * 4 + 3] = if r.smoothing == .none {
				if a > 127 { u8(255) } else { u8(0) }
			} else {
				a
			}
		}
	}
	img := image.Image{
		width:  u32(g.width)
		height: u32(g.rows)
		format: .rgba8_unorm_srgb
		data:   rgba
	}
	return GlyphTexture{
		image:         img
		offset:        math.Vec2{f32(g.left), -f32(g.top)}
		is_alpha_mask: !g.bgra
	}
}

fn unpremultiply(c u8, a u8) u8 {
	if a == 0 {
		return 0
	}
	v := (u32(c) * 255 + u32(a) / 2) / u32(a)
	return if v > 255 { u8(255) } else { u8(v) }
}

// next_pow2 returns the smallest power of two at least `v`.
fn next_pow2(v u32) u32 {
	mut p := u32(1)
	for p < v {
		p <<= 1
	}
	return p
}

// add_glyph_to_atlas rasterises a glyph and adds it to the first atlas of
// its chain with room, or to a new atlas of `max(512, next_pow2(size +
// 4))` pixels (Bevy's `add_glyph_to_atlas`).
pub fn (mut s FontAtlasSet) add_glyph_to_atlas(mut textures asset.Assets[image.Image], r GlyphRaster) !GlyphAtlasInfo {
	ci := s.chain_index(r.key())
	gt := get_outlined_glyph_texture(r)!
	texture := gt.image
	offset := gt.offset
	is_mask := gt.is_alpha_mask
	mut added := false
	for mut a in s.chains[ci] {
		a.add_glyph(mut textures, r.glyph, &texture, offset, is_mask) or { continue }
		added = true
		break
	}
	if !added {
		glyph_max := if texture.width > texture.height { texture.width } else { texture.height }
		mut size := next_pow2(glyph_max + glyph_atlas_padding * 2)
		if size < 512 {
			size = 512
		}
		mut atlas := FontAtlas.new(mut textures, size, r.smoothing)
		atlas.add_glyph(mut textures, r.glyph, &texture, offset, is_mask)!
		s.chains[ci] << atlas
	}
	return get_glyph_atlas_info(s.chains[ci], r.glyph) or {
		return text_error(.inconsistent_atlas_state, '')
	}
}

// glyph_info returns a glyph's atlas info, rasterising and adding it on a
// miss.
pub fn (mut s FontAtlasSet) glyph_info(mut textures asset.Assets[image.Image], r GlyphRaster) !GlyphAtlasInfo {
	if atlases := s.get(r.key()) {
		if info := get_glyph_atlas_info(atlases, r.glyph) {
			return info
		}
	}
	return s.add_glyph_to_atlas(mut textures, r)!
}
