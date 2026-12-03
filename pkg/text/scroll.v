module text

import volery.pkg.math

// Scrolling of editable text, ported from Bevy 0.20 `bevy_text/src/scroll.rs`.
// The viewport is a rectangle in text layout space (pixels, x right, y down)
// with an origin and a size; it moves only through `TextEdit`s. Text and
// keyboard edits reveal the caret; pointer and explicit scroll edits do not.

// TextViewport is the visible part of an editable text's layout (Bevy's
// `TextViewport`).
pub struct TextViewport {
pub mut:
	offset math.Vec2 // top-left corner in layout coordinates
	size   math.Vec2
}

// TextLineYBounds is one visual line's top and bottom (Bevy's
// `TextLineYBounds`).
pub struct TextLineYBounds {
pub:
	min f32
	max f32
}

// line_y_bounds returns the vertical bounds of every line of `p`
// (Bevy's `TextLineYBounds::from_line` over `layout.lines()`).
pub fn (p &ShapedParagraph) line_y_bounds() []TextLineYBounds {
	return p.lines.map(TextLineYBounds{it.metrics.block_min_coord, it.metrics.block_max_coord})
}

fn clamp_f32(v f32, lo f32, hi f32) f32 {
	return if v < lo {
		lo
	} else if v > hi {
		hi
	} else {
		v
	}
}

// rect returns the viewport as a rectangle.
pub fn (v TextViewport) rect() math.Rect {
	return math.rect(v.offset.x, v.offset.y, v.offset.x + v.size.x, v.offset.y + v.size.y)
}

// clamp_inside keeps the viewport within a layout of size `max`.
pub fn (mut v TextViewport) clamp_inside(max math.Vec2) {
	v.offset = math.vec2(clamp_f32(v.offset.x, 0, max_f32(max.x - v.size.x, 0)), clamp_f32(v.offset.y,
		0, max_f32(max.y - v.size.y, 0)))
}

// scroll_by moves the viewport by `d`, clamped to `max`.
pub fn (mut v TextViewport) scroll_by(d math.Vec2, max math.Vec2) {
	v.offset = math.vec2(v.offset.x + d.x, v.offset.y + d.y)
	v.clamp_inside(max)
}

// scroll_to moves the viewport the least needed to show `point`.
pub fn (mut v TextViewport) scroll_to(point math.Vec2, max math.Vec2) {
	v.offset = math.vec2(scroll_to_axis(v.offset.x, v.size.x, point.x), scroll_to_axis(v.offset.y,
		v.size.y, point.y))
	v.clamp_inside(max)
}

// reveal_caret moves the viewport the least needed to show `caret` inside
// the margins (fractions of the size, 0 to 0.5); vertical moves snap to the
// next line start in the direction of travel.
pub fn (mut v TextViewport) reveal_caret(caret math.Rect, max math.Vec2, caret_margin math.Vec2, lines []TextLineYBounds) {
	caret_max := math.vec2(max_f32(max.x, max_f32(caret.max.x, 0)), max_f32(max.y, max_f32(caret.max.y,
		0)))
	v.clamp_inside(caret_max)
	vr := v.rect()
	mx := clamp_f32(finite_or_zero(caret_margin.x), 0, 0.5) * v.size.x
	my := clamp_f32(finite_or_zero(caret_margin.y), 0, 0.5) * v.size.y
	rmin_x := vr.min.x + mx
	rmin_y := vr.min.y + my
	rmax_x := vr.max.x - mx
	rmax_y := vr.max.y - my
	if rmin_x <= caret.min.x && rmin_y <= caret.min.y && rmax_x >= caret.max.x
		&& rmax_y >= caret.max.y {
		return
	}
	new_x := min_scroll_axis(rmin_x, rmax_x, caret.min.x, caret.max.x) - mx
	vertical := min_scroll_axis(rmin_y, rmax_y, caret.min.y, caret.max.y) - my
	mut new_y := v.offset.y
	if lines.len == 0 {
		new_y = vertical
	} else if vertical < v.offset.y {
		new_y = 0
		for l in lines {
			if l.min <= vertical {
				new_y = l.min
			}
		}
	} else if v.offset.y < vertical {
		new_y = max_f32(caret_max.y - v.size.y, 0)
		for l in lines {
			if vertical <= l.min {
				new_y = l.min
				break
			}
		}
	}
	v.offset = math.vec2(new_x, new_y)
	v.clamp_inside(caret_max)
}

fn finite_or_zero(x f32) f32 {
	return if x == x && x < max_f32_value && x > -max_f32_value { x } else { f32(0) }
}

// scroll_by_lines scrolls vertically by `scroll_lines` visual lines;
// fractions move part of the next line interval.
pub fn (mut v TextViewport) scroll_by_lines(scroll_lines f32, content_size math.Vec2, lines []TextLineYBounds) {
	if lines.len == 0 {
		return
	}
	content := math.vec2(content_size.x, lines.last().max)
	v.clamp_inside(content)
	if scroll_lines == 0 {
		return
	}
	mut current := 0
	for i := lines.len - 1; i >= 0; i-- {
		if lines[i].min <= v.offset.y {
			current = i
			break
		}
	}
	delta := if scroll_lines < 0 { -scroll_lines } else { scroll_lines }
	whole := int(delta)
	fraction := delta - f32(whole)
	cur := lines[current]
	mut y := v.offset.y
	if scroll_lines > 0 {
		if lines.len - 1 - current < whole {
			v.offset = math.vec2(v.offset.x, max_f32(content.y - v.size.y, 0))
			return
		}
		target := current + whole
		tb := lines[target]
		next_min := if target + 1 < lines.len { lines[target + 1].min } else { tb.max }
		y += tb.min - cur.min + fraction * (next_min - tb.min)
	} else {
		if current < whole {
			v.offset = math.vec2(v.offset.x, 0)
			return
		}
		target := current - whole
		tb := lines[target]
		span := if target == 0 { tb.max - tb.min } else { tb.min - lines[target - 1].min }
		y += tb.min - cur.min - fraction * span
	}
	v.offset = math.vec2(v.offset.x, y)
	v.clamp_inside(content)
}

// scrollable_text_layout_width is the width an editable text viewport may
// scroll across (Bevy's `scrollable_text_layout_width`).
pub fn scrollable_text_layout_width(linebreak LineBreak, layout_width f32, viewport_width f32, caret ?math.Rect) f32 {
	scrollable := match linebreak {
		.no_wrap, .word_boundary { max_f32(layout_width, viewport_width) }
		.any_character, .word_or_character { viewport_width }
	}
	if linebreak == .no_wrap || viewport_width < scrollable {
		if c := caret {
			return max_f32(scrollable, c.max.x)
		}
	}
	return scrollable
}

fn scroll_to_axis(view_min f32, view_size f32, point f32) f32 {
	return if point < view_min {
		point
	} else if view_min + view_size < point {
		point - view_size
	} else {
		view_min
	}
}

fn min_scroll_axis(view_min f32, view_max f32, target_min f32, target_max f32) f32 {
	view_size := view_max - view_min
	target_size := target_max - target_min
	return if view_size < target_size {
		target_min + (target_size - view_size) / 2
	} else if target_min < view_min {
		target_min
	} else if view_max < target_max {
		target_max - view_size
	} else {
		view_min
	}
}
