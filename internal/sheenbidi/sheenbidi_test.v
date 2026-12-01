module sheenbidi

const hebrew = 'אבג' // three 2-byte letters

fn test_mixed_paragraph_levels_and_visual_runs() {
	text := 'abc ${hebrew} def'
	mut p := paragraph(text, 0, .auto_ltr)!
	defer {
		p.free()
	}
	assert p.base_level == 0
	assert p.length == text.len
	assert p.levels[0] == 0
	assert p.levels[4] == 1 // the Hebrew letters
	runs := p.line(0, text.len)!
	assert runs.map('${it.offset}+${it.length}@${it.level}') == ['0+4@0', '4+6@1', '10+4@0']
	assert runs[1].is_rtl()
}

fn test_rtl_paragraph_reverses_run_order() {
	text := '${hebrew} abc'
	mut p := paragraph(text, 0, .auto_ltr)!
	defer {
		p.free()
	}
	assert p.base_level == 1
	runs := p.line(0, text.len)!
	// Visual order, right to left base: the Latin run is drawn first (left).
	assert runs[0].offset == 7 && runs[0].level == 2
	assert runs.last().offset == 0 && runs.last().level == 1
}

fn test_paragraphs_end_at_separators() {
	text := 'ab\ncd'
	mut first := paragraph(text, 0, .ltr)!
	defer {
		first.free()
	}
	assert first.length == 3
	mut second := paragraph(text, first.offset + first.length, .ltr)!
	defer {
		second.free()
	}
	assert second.offset == 3 && second.length == 2
	if _ := first.line(0, 5) {
		assert false
	}
}

fn test_script_runs() {
	runs := script_runs('abc ${hebrew} 日本 1')
	tags := runs.map(u8(it.script >> 24).ascii_str() + u8(it.script >> 16).ascii_str() +
		u8(it.script >> 8).ascii_str() + u8(it.script).ascii_str())
	assert tags == ['Latn', 'Hebr', 'Hani']
	assert runs[0].offset == 0
	assert script_runs('').len == 0
}
