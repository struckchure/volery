module sdl

import volery.internal.sdl3
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.math
import volery.pkg.window

// Custom cursor images, ported from Bevy 0.20 `bevy_winit/src/cursor/custom_cursor.rs`:
// the image section a `CustomCursorImage` selects is cut out, flipped and made
// into an SDL colour cursor, cached by its parameters.

// calculate_effective_rect returns the section of `img` the cursor uses and
// whether it is a sub-rectangle (Bevy's `calculate_effective_rect`).
pub fn calculate_effective_rect(layouts ?&asset.Assets[image.TextureAtlasLayout], img &image.Image, atlas ?image.TextureAtlas, rect ?math.URect) (math.Rect, bool) {
	mut atlas_rect := ?math.Rect(none)
	if a := atlas {
		if l := layouts {
			if r := a.texture_rect(l) {
				atlas_rect = urect_to_rect(r)
			}
		}
	}
	full := math.URect{math.UVec2{0, 0}, math.UVec2{img.width, img.height}}
	if ar := atlas_rect {
		if ir := rect {
			r := urect_to_rect(ir)
			return math.Rect{r.min + ar.min, r.max + ar.min}, true
		}
		return ar, true
	}
	if ir := rect {
		return urect_to_rect(ir), ir != full
	}
	return urect_to_rect(full), false
}

fn urect_to_rect(r math.URect) math.Rect {
	return math.Rect{math.vec2(f32(r.min.x), f32(r.min.y)), math.vec2(f32(r.max.x), f32(r.max.y))}
}

// extract_rgba_pixels returns the image as RGBA8 bytes, or none for a format
// that cannot be converted (Bevy's `extract_rgba_pixels`).
pub fn extract_rgba_pixels(img &image.Image) ?[]u8 {
	return match img.format {
		.rgba8_unorm, .rgba8_unorm_srgb {
			img.data.clone()
		}
		.rgba32_float {
			mut out := []u8{len: img.data.len / 4}
			for i in 0 .. out.len {
				v := unsafe { *(&f32(&img.data[i * 4])) }
				c := if v < 0 {
					f32(0)
				} else if v > 1 {
					f32(1)
				} else {
					v
				}
				out[i] = u8(c * 255 + 0.5)
			}
			out
		}
		else {
			none
		}
	}
}

// extract_and_transform_rgba_pixels cuts `rect` out of the image, flipped as
// asked (Bevy's `extract_and_transform_rgba_pixels`).
pub fn extract_and_transform_rgba_pixels(img &image.Image, flip_x bool, flip_y bool, rect math.Rect) ?[]u8 {
	data := extract_rgba_pixels(img)?
	w := int(rect.width())
	h := int(rect.height())
	mut out := []u8{cap: w * h * 4}
	for y in 0 .. h {
		for x in 0 .. w {
			sx := if flip_x { w - 1 - x } else { x }
			sy := if flip_y { h - 1 - y } else { y }
			i := ((int(rect.min.y) + sy) * int(img.width) + int(rect.min.x) + sx) * 4
			out << data[i..i + 4]
		}
	}
	return out
}

// transform_hotspot moves the hotspot with the flips (Bevy's
// `transform_hotspot`).
pub fn transform_hotspot(hotspot_x u16, hotspot_y u16, flip_x bool, flip_y bool, rect math.Rect) (u16, u16) {
	mut hx := f32(hotspot_x)
	mut hy := f32(hotspot_y)
	if flip_x {
		hx = f32_max0(rect.width() - 1) - hx
	}
	if flip_y {
		hy = f32_max0(rect.height() - 1) - hy
	}
	return u16(hx), u16(hy)
}

fn f32_max0(x f32) f32 {
	return if x > 0 { x } else { 0 }
}

// cursor_cache_key identifies a custom cursor (Bevy's `CustomCursorCacheKey`).
fn cursor_cache_key(c &window.CustomCursorImage) string {
	atlas := if a := c.texture_atlas {
		'${a.layout.id.index}/${a.layout.id.uuid}#${a.index}'
	} else {
		'-'
	}
	rect := if r := c.rect { '${r.min.x},${r.min.y},${r.max.x},${r.max.y}' } else { '-' }
	return '${c.handle.id.index}/${c.handle.id.uuid}|${atlas}|${c.flip_x}|${c.flip_y}|${rect}|${c.hotspot_x},${c.hotspot_y}'
}

// sync_custom_icon applies a custom cursor once its image is loaded; it keeps
// trying each frame until then.
fn (mut nw NativeWindow) sync_custom_icon(w &ecs.World, mut cache map[string]&sdl3.Cursor, c &window.CustomCursorImage) {
	key := cursor_cache_key(c)
	if nw.custom_key == key {
		return
	}
	if cur := cache[key] {
		sdl3.set_cursor(cur)
		nw.custom_key = key
		nw.icon = none
		return
	}
	images := w.get_resource[asset.Assets[image.Image]]() or { return }
	img := images.get_handle(c.handle) or { return }
	layouts := w.get_resource[asset.Assets[image.TextureAtlasLayout]]()
	rect, _ := calculate_effective_rect(layouts, img, c.texture_atlas, c.rect)
	pixels := extract_and_transform_rgba_pixels(img, c.flip_x, c.flip_y, rect) or { return }
	hx, hy := transform_hotspot(c.hotspot_x, c.hotspot_y, c.flip_x, c.flip_y, rect)
	cur := sdl3.create_color_cursor(int(rect.width()), int(rect.height()), pixels, int(hx),
		int(hy))
	if cur == unsafe { nil } {
		return
	}
	cache[key] = cur
	sdl3.set_cursor(cur)
	nw.custom_key = key
	nw.icon = none
}
