module text

import volery.pkg.math

// Bevy 0.20 `bevy_text/src/scroll.rs` tests.

const variable_line_bounds = [TextLineYBounds{0, 10}, TextLineYBounds{10, 25}, TextLineYBounds{25, 45},
	TextLineYBounds{45, 70}, TextLineYBounds{70, 100}]

fn make_lines(n int, h f32) []TextLineYBounds {
	mut out := []TextLineYBounds{}
	for i in 0 .. n {
		out << TextLineYBounds{f32(i) * h, f32(i) * h + h}
	}
	return out
}

fn new_view(w f32, h f32) TextViewport {
	return TextViewport{
		size: math.vec2(w, h)
	}
}

fn v2(x f32, y f32) math.Vec2 {
	return math.vec2(x, y)
}

fn offset_is(v TextViewport, x f32, y f32) bool {
	return v.offset.x == x && v.offset.y == y
}

fn test_scroll_by_lines() {
	mut v := new_view(100, 60)
	lines := make_lines(10, 20)
	v.scroll_by_lines(2, v2(100, 200), lines)
	assert offset_is(v, 0, 40)
	v.scroll_by_lines(3, v2(100, 200), lines)
	v.scroll_by_lines(-2, v2(100, 200), lines)
	assert offset_is(v, 0, 60)
}

fn test_scroll_by_lines_preserves_partial_line_offset() {
	mut v := new_view(100, 55)
	lines := make_lines(10, 20)
	v.scroll_by(v2(0, 5), v2(100, 200))
	v.scroll_by_lines(1, v2(100, 200), lines)
	assert offset_is(v, 0, 25)
	v.scroll_by_lines(1, v2(100, 200), lines)
	assert offset_is(v, 0, 45)
	v.scroll_to(v2(0, 45), v2(100, 200))
	v.scroll_by_lines(-1, v2(100, 200), lines)
	assert offset_is(v, 0, 25)
	v.scroll_by_lines(-1, v2(100, 200), lines)
	assert offset_is(v, 0, 5)
}

fn test_scroll_by_fractional_lines() {
	mut v := new_view(100, 50)
	lines := make_lines(10, 20)
	v.scroll_by(v2(0, 45), v2(100, 200))
	v.scroll_by_lines(0.5, v2(100, 200), lines)
	assert offset_is(v, 0, 55)
	v.scroll_by_lines(-0.25, v2(100, 200), lines)
	assert offset_is(v, 0, 50)
}

fn test_text_view_zero_line_scroll_clamp() {
	mut v := new_view(100, 60)
	lines := make_lines(10, 20)
	v.scroll_by_lines(10, v2(100, 200), lines)
	v.size = v2(100, 180)
	v.scroll_by_lines(0, v2(100, 200), lines)
	assert offset_is(v, 0, 20)
}

fn test_text_view_scroll_lines_clamps_large_deltas() {
	mut v := new_view(100, 60)
	lines := make_lines(10, 20)
	v.scroll_by_lines(1000, v2(100, 200), lines)
	assert offset_is(v, 0, 140)
	v.scroll_by_lines(-1000, v2(100, 200), lines)
	assert offset_is(v, 0, 0)
}

fn test_text_view_scroll_lines_keeps_offset_zero_when_content_fits() {
	mut v := new_view(100, 200)
	v.scroll_by_lines(5, v2(100, 80), make_lines(4, 20))
	assert offset_is(v, 0, 0)
}

fn test_text_view_scrolls_by_variable_lines() {
	mut v := new_view(100, 40)
	v.scroll_by(v2(0, 5), v2(100, 100))
	v.scroll_by_lines(3, v2(100, 100), variable_line_bounds)
	assert offset_is(v, 0, 50)
	v.scroll_by_lines(-1, v2(100, 100), variable_line_bounds)
	assert offset_is(v, 0, 30)
}

fn test_text_view_scrolls_by_fractional_variable_lines() {
	mut v := new_view(100, 20)
	v.scroll_by(v2(0, 5), v2(100, 100))
	v.scroll_by_lines(1.5, v2(100, 100), variable_line_bounds)
	assert offset_is(v, 0, 22.5)
	v.scroll_by_lines(-0.5, v2(100, 100), variable_line_bounds)
	assert offset_is(v, 0, 17.5)
}

fn test_text_view_fractional_line_scroll_clamps_at_start() {
	mut v := new_view(100, 50)
	v.scroll_by(v2(0, 5), v2(100, 200))
	v.scroll_by_lines(-0.5, v2(100, 200), make_lines(10, 20))
	assert offset_is(v, 0, 0)
}

fn test_text_view_scroll_by_clamping() {
	mut v := new_view(100, 50)
	v.scroll_by(v2(20, 30), v2(80, 40))
	assert offset_is(v, 0, 0)
	v.scroll_by(v2(30, 40), v2(250, 180))
	assert offset_is(v, 30, 40)
	v.scroll_by(v2(1000, 1000), v2(180, 90))
	assert offset_is(v, 80, 40)
	v.scroll_by(v2(-1000, -1000), v2(180, 90))
	assert offset_is(v, 0, 0)
}

fn test_text_view_scroll_to_moves_min_distance() {
	mut v := new_view(100, 50)
	c := v2(250, 180)
	v.scroll_by(v2(30, 40), c)
	v.scroll_to(v2(80, 60), c)
	assert offset_is(v, 30, 40)
	v.scroll_by(v2(20, 10), c)
	v.scroll_to(v2(40, 40), c)
	assert offset_is(v, 40, 40)
	v.scroll_to(v2(160, 100), c)
	assert offset_is(v, 60, 50)
	v.scroll_to(v2(60, 110), c)
	assert offset_is(v, 60, 60)
}

fn test_text_view_scroll_to_clamps_to_content_bounds() {
	mut v := new_view(100, 50)
	c := v2(250, 180)
	v.scroll_to(v2(1000, 1000), c)
	assert offset_is(v, 150, 130)
	v.scroll_to(v2(-1000, -1000), c)
	assert offset_is(v, 0, 0)
}

fn test_text_view_reveal_caret_keeps_visible_caret_in_view() {
	mut v := new_view(100, 55)
	c := v2(100, 200)
	v.scroll_by(v2(0, 25), c)
	v.reveal_caret(math.rect(20, 40, 22, 60), c, v2(0, 0), make_lines(10, 20))
	assert offset_is(v, 0, 25)
}

fn test_text_view_reveal_caret_quantizes_vertical_scroll_to_lines() {
	mut v := new_view(100, 55)
	lines := make_lines(10, 20)
	c := v2(100, 200)
	v.reveal_caret(math.rect(20, 60, 22, 80), c, v2(0, 0), lines)
	assert offset_is(v, 0, 40)
	v.scroll_by(v2(0, 100), c)
	v.reveal_caret(math.rect(20, 20, 22, 40), c, v2(0, 0), lines)
	assert offset_is(v, 0, 20)
	v.reveal_caret(math.rect(20, 180, 22, 200), c, v2(0, 0), lines)
	assert offset_is(v, 0, 145)
}

fn test_text_view_reveal_caret_rounds_margin_scroll_in_direction() {
	mut v := new_view(100, 90)
	lines := make_lines(15, 20)
	c := v2(100, 300)
	v.scroll_by(v2(0, 50), c)
	v.reveal_caret(math.rect(50, 45, 52, 55), c, v2(0.2, 0.2), lines)
	assert offset_is(v, 0, 20)
	v.scroll_by(v2(0, 30), c)
	v.reveal_caret(math.rect(50, 145, 52, 155), c, v2(0.2, 0.2), lines)
	assert offset_is(v, 0, 100)
}

fn test_text_view_reveal_caret_rounds_to_variable_line_starts() {
	mut v := new_view(100, 50)
	c := v2(100, 135)
	lines := [TextLineYBounds{0, 10}, TextLineYBounds{10, 25}, TextLineYBounds{25, 45},
		TextLineYBounds{45, 70}, TextLineYBounds{70, 100}, TextLineYBounds{100, 135}]
	v.scroll_by(v2(0, 45), c)
	v.reveal_caret(math.rect(50, 25, 52, 45), c, v2(0.2, 0.2), lines)
	assert offset_is(v, 0, 10)
	v.scroll_by(v2(0, 35), c)
	v.reveal_caret(math.rect(50, 70, 52, 100), c, v2(0.2, 0.2), lines)
	assert offset_is(v, 0, 70)
}

fn test_text_view_reveal_caret_without_line_bounds() {
	mut v := new_view(100, 50)
	v.reveal_caret(math.rect(50, 75, 52, 85), v2(100, 200), v2(0.2, 0.2), [])
	assert offset_is(v, 0, 45)
}

fn test_text_view_reveal_caret_scrolls_horizontally_and_clamps() {
	mut v := new_view(50, 20)
	v.reveal_caret(math.rect(95, 0, 110, 20), v2(100, 20), v2(0, 0), make_lines(1, 20))
	assert offset_is(v, 60, 0)
}

fn test_text_view_reveal_caret_keeps_target_inside_margin_safe_region() {
	mut v := new_view(100, 100)
	c := v2(300, 300)
	v.scroll_by(v2(50, 50), c)
	v.reveal_caret(math.rect(80, 80, 82, 100), c, v2(0.2, 0.2), make_lines(15, 20))
	assert offset_is(v, 50, 50)
}

fn test_text_view_reveal_caret_scrolls_minimally_at_each_margin_edge() {
	mut v := new_view(100, 100)
	lines := make_lines(15, 20)
	c := v2(300, 300)
	m := v2(0.2, 0.2)
	v.scroll_by(v2(50, 50), c)
	v.reveal_caret(math.rect(60, 80, 62, 100), c, m, lines)
	assert offset_is(v, 40, 50)
	v.scroll_by(v2(10, 0), c)
	v.reveal_caret(math.rect(140, 80, 142, 100), c, m, lines)
	assert offset_is(v, 62, 50)
	v.reveal_caret(math.rect(100, 45, 102, 55), c, m, lines)
	assert offset_is(v, 62, 20)
	v.scroll_by(v2(0, 30), c)
	v.reveal_caret(math.rect(100, 145, 102, 155), c, m, lines)
	assert offset_is(v, 62, 80)
}

fn test_text_view_reveal_caret_independent_margins() {
	mut v := new_view(100, 100)
	lines := make_lines(15, 20)
	c := v2(300, 300)
	v.scroll_by(v2(50, 50), c)
	v.reveal_caret(math.rect(140, 75, 142, 95), c, v2(0.2, 0), lines)
	assert offset_is(v, 62, 50)
	v.reveal_caret(math.rect(80, 120, 82, 140), c, v2(0, 0.2), lines)
	assert offset_is(v, 62, 60)
}

fn test_text_view_reveal_caret_margin_clamped_at_layout_edges() {
	mut v := new_view(100, 100)
	lines := make_lines(10, 20)
	c := v2(200, 200)
	v.reveal_caret(math.rect(0, 0, 2, 20), c, v2(0.2, 0.2), lines)
	assert offset_is(v, 0, 0)
	v.scroll_by(v2(100, 100), c)
	v.reveal_caret(math.rect(198, 180, 200, 200), c, v2(0.2, 0.2), lines)
	assert offset_is(v, 100, 100)
}

fn test_character_wrapped_text_returns_viewport_width() {
	for lb in [LineBreak.any_character, .word_or_character] {
		assert scrollable_text_layout_width(lb, 102, 100, math.rect(95, 0, 110, 20)) == 100
	}
}

fn test_word_boundary_wrapping_preserves_overflow() {
	assert scrollable_text_layout_width(.word_boundary, 150, 100, none) == 150
}

fn test_overflowing_wrapped_text_includes_trailing_caret() {
	assert scrollable_text_layout_width(.word_boundary, 102, 100, math.rect(95, 0, 110,
		20)) == 110
}

fn test_no_wrap_text_includes_trailing_caret() {
	assert scrollable_text_layout_width(.no_wrap, 102, 100, math.rect(95, 0, 110, 20)) == 110
}

fn test_scrollable_text_word_boundary() {
	assert scrollable_text_layout_width(.word_boundary, 150, 100, math.rect(150, 0, 160,
		10)) == 160
}
