module harfbuzz

import os

const fira = os.read_bytes(os.join_path(os.dir(@FILE), '..', '..', 'assets', 'fonts',
	'FiraMono-subset.ttf')) or { panic(err) }

// Expected values are `hb-shape` output for the same font and text.
fn test_shape_latin_matches_hb_shape() {
	mut font := new_font(fira, 0)!
	defer {
		font.free()
	}
	assert font.upem == 1000
	mut buf := new_buffer()!
	defer {
		buf.free()
	}
	g := buf.shape(font, 'Hi', 0, 2)!
	assert g.map('${it.id}=${it.cluster}+${it.x_advance}') == ['43=0+600', '76=1+600']
	assert buf.direction() == .ltr
	five := buf.shape(font, 'Hello', 0, 5)!
	assert five.map(it.cluster) == [u32(0), 1, 2, 3, 4]
}

fn test_rtl_comes_back_in_visual_order() {
	mut font := new_font(fira, 0)!
	defer {
		font.free()
	}
	mut buf := new_buffer()!
	defer {
		buf.free()
	}
	g := buf.shape(font, 'abc', 0, 3, direction: .rtl)!
	assert g.map(it.cluster) == [u32(2), 1, 0]
}

fn test_context_outside_the_range_is_not_shaped() {
	mut font := new_font(fira, 0)!
	defer {
		font.free()
	}
	mut buf := new_buffer()!
	defer {
		buf.free()
	}
	g := buf.shape(font, 'xHiy', 1, 3)!
	assert g.map(it.cluster) == [u32(1), 2]
	font.set_scale(16 * 64)
	scaled := buf.shape(font, 'H', 0, 1)!
	assert scaled[0].x_advance == 600 * 16 * 64 / 1000
	if _ := buf.shape(font, 'H', 0, 2) {
		assert false
	}
}

fn test_bad_font_is_an_error() {
	if _ := new_font([u8(1), 2, 3], 0) {
		assert false
	}
	assert tag('wght') == 0x77676874
	assert tag('ab') == 0x61622020
}
