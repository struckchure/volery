module freetype

import os

const fira = os.read_bytes(os.join_path(os.dir(@FILE), '..', '..', 'assets', 'fonts', 'FiraMono-subset.ttf')) or {
	panic(err)
}

fn test_open_face_reads_names_and_metrics() {
	mut lib := new_library()!
	defer {
		lib.free()
	}
	mut face := lib.open_face(fira, 0)!
	defer {
		face.free()
	}
	i := face.info()
	assert i.family == 'Fira Mono'
	assert i.units_per_em == 1000
	assert i.ascender > 0 && i.descender < 0
	assert i.scalable && !i.color
	assert i.num_axes == 0
	assert face.axes().len == 0
	assert face.glyph_index(`A`) != 0
}

fn test_render_gives_coverage_pixels() {
	mut lib := new_library()!
	defer {
		lib.free()
	}
	mut face := lib.open_face(fira, 0)!
	defer {
		face.free()
	}
	g := face.render(face.glyph_index(`A`), 32, .none)!
	assert !g.bgra
	assert g.width > 8 && g.rows > 8
	assert g.pixels.len == g.width * g.rows
	assert g.pixels.any(it == 255)
	assert g.top > 0
	assert g.advance_x > 10 && g.advance_x < 32 // monospace: 0.6 em
	hinted := face.render(face.glyph_index(`A`), 32, .light)!
	assert hinted.pixels.len > 0
	space := face.render(face.glyph_index(` `), 32, .none)!
	assert space.pixels.len == 0 && space.advance_x > 0
}

fn test_bad_data_is_an_error() {
	mut lib := new_library()!
	defer {
		lib.free()
	}
	if _ := lib.open_face([u8(1), 2, 3, 4], 0) {
		assert false
	}
	if _ := lib.open_face([]u8{}, 0) {
		assert false
	}
}
