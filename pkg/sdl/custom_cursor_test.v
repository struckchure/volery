module sdl

import volery.pkg.image
import volery.pkg.math

// Ports of Bevy 0.20's `custom_cursor.rs` tests.

fn rgba8(w u32, h u32, data []u8) image.Image {
	mut img := image.Image.new(w, h, .rgba8_unorm_srgb)
	img.data = data.clone()
	return img
}

fn test_calculate_effective_rect() {
	img := rgba8(10, 10, []u8{len: 400})
	r, sub := calculate_effective_rect(none, &img, none, none)
	assert r == math.Rect{math.vec2(0, 0), math.vec2(10, 10)} && !sub
	r2, sub2 := calculate_effective_rect(none, &img, none, math.URect{math.UVec2{1, 2}, math.UVec2{5, 6}})
	assert r2 == math.Rect{math.vec2(1, 2), math.vec2(5, 6)} && sub2
	r3, sub3 := calculate_effective_rect(none, &img, none, math.URect{math.UVec2{0, 0}, math.UVec2{10, 10}})
	assert r3.max == math.vec2(10, 10) && !sub3, 'the full rect is not a sub-rectangle'
}

fn test_extract_and_transform_rgba_pixels() {
	// 2x2: red, green / blue, white.
	img := rgba8(2, 2, [u8(255), 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255, 255, 255, 255, 255])
	full := math.Rect{math.vec2(0, 0), math.vec2(2, 2)}
	assert extract_and_transform_rgba_pixels(&img, false, false, full)? == img.data
	assert extract_and_transform_rgba_pixels(&img, true, false, full)? == [u8(0), 255, 0, 255,
		255, 0, 0, 255, 255, 255, 255, 255, 0, 0, 255, 255]
	assert extract_and_transform_rgba_pixels(&img, false, true, full)? == [u8(0), 0, 255, 255,
		255, 255, 255, 255, 255, 0, 0, 255, 0, 255, 0, 255]
	assert extract_and_transform_rgba_pixels(&img, false, false, math.Rect{math.vec2(1, 1), math.vec2(2,
		2)})? == [u8(255), 255, 255, 255]
}

fn test_extract_rgba32_float_and_unsupported() {
	mut img := image.Image.new(1, 1, .rgba32_float)
	for i, v in [f32(1), 0.5, -1, 2] {
		unsafe {
			*(&f32(&img.data[i * 4])) = v
		}
	}
	assert extract_rgba_pixels(&img)? == [u8(255), 128, 0, 255]
	gray := image.Image.new(1, 1, .r8_unorm)
	assert extract_rgba_pixels(&gray) == none
}

fn test_transform_hotspot() {
	r := math.Rect{math.vec2(0, 0), math.vec2(32, 16)}
	x, y := transform_hotspot(3, 4, false, false, r)
	assert x == 3 && y == 4
	fx, fy := transform_hotspot(3, 4, true, true, r)
	assert fx == 28 && fy == 11
}
