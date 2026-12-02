module text

import os

// Shaping and line layout tests (gate H2). Exact sequences are `hb-shape`
// output recorded in assets/fixtures/fonts/README.md; at a font size of
// 1000 px the fixtures' advances come out in font units.

const fixtures = os.join_path(os.dir(@FILE), '..', '..', 'assets', 'fixtures', 'fonts')
const arabic_data = os.read_bytes(os.join_path(fixtures, 'NotoSansArabic-subset.ttf')) or {
	panic(err)
}
const devanagari_data = os.read_bytes(os.join_path(fixtures, 'NotoSansDevanagari-subset.ttf')) or {
	panic(err)
}
const cjk_data = os.read_bytes(os.join_path(fixtures, 'NotoSansSC-subset.otf')) or { panic(err) }

fn fixture_cx() FontCx {
	mut cx := FontCx{}
	cx.register_fonts(default_font_data)
	cx.register_fonts(arabic_data)
	cx.register_fonts(devanagari_data)
	cx.register_fonts(cjk_data)
	return cx
}

fn tstyle(family_name string, size f32) TextStyle {
	return TextStyle{
		families:  [FamilyName(family_name)]
		font_size: size
	}
}

fn shape_one(mut cx FontCx, text string, s TextStyle) ShapedParagraph {
	return cx.shape(
		text:   text
		styles: [s]
		ranges: [StyleRange{0, text.len, 0}]
	) or { panic(err) }
}

// visual returns `id=cluster+advance` for every glyph of the paragraph's
// runs, clusters as byte offsets, glyphs in visual order within each run.
fn visual(p ShapedParagraph) []string {
	mut out := []string{}
	for run in p.runs {
		mut cis := []int{}
		for ci in run.cluster_start .. run.cluster_end {
			cis << ci
		}
		if run.is_rtl() {
			cis.reverse_in_place()
		}
		for ci in cis {
			c := p.clusters[ci]
			for gi in c.glyph_start .. c.glyph_start + c.glyph_len {
				g := p.glyphs[gi]
				out << '${g.id}=${c.text_start}+${int(g.advance)}'
			}
		}
	}
	return out
}

fn test_family_names_of_fixtures() {
	cx := fixture_cx()
	assert cx.family_id('Noto Sans Arabic') != none
	assert cx.family_id('Noto Sans Devanagari') != none
	assert cx.family_id('noto sans sc') != none
}

fn test_latin_matches_hb_shape() {
	mut cx := fixture_cx()
	p := shape_one(mut cx, 'Hi', tstyle('Fira Mono', 1000))
	assert visual(p) == ['43=0+600', '76=1+600']
	assert p.lines.len == 1
	assert p.full_width == 1200
}

fn test_arabic_joins_and_runs_right_to_left() {
	mut cx := fixture_cx()
	joined := shape_one(mut cx, 'سلام', tstyle('Noto Sans Arabic', 1000))
	assert visual(joined) == ['28=6+484', '5=4+379', '25=2+220', '13=0+784']
	assert joined.is_rtl()
	assert joined.runs[0].is_rtl()
	// Isolated forms differ from the joined ones.
	mut isolated := []u32{}
	for letter in ['س', 'ل', 'ا', 'م'] {
		p := shape_one(mut cx, letter, tstyle('Noto Sans Arabic', 1000))
		isolated << p.glyphs[0].id
	}
	assert isolated == [u32(10), 22, 2, 28]
	assert joined.glyphs.map(it.id)[1..] != isolated[..3]
	// The first logical letter is drawn rightmost.
	pos := joined.positioned()
	assert pos.glyphs.last().id == 13
	assert pos.glyphs.last().x > pos.glyphs[0].x
}

fn test_mixed_direction_line_reorders_runs_and_falls_back() {
	mut cx := fixture_cx()
	text := 'abc سلام def'
	p := shape_one(mut cx, text, tstyle('Fira Mono', 1000))
	assert !p.is_rtl()
	// The Arabic run falls back to the loaded Arabic font.
	arabic_face := cx.face_stack(tstyle('Noto Sans Arabic', 1000))[0]
	assert p.runs.any(it.face_id == arabic_face.id && it.is_rtl())
	pos := p.positioned()
	ids := pos.glyphs.map(it.id)
	// Visual order: abc, space, the Arabic word right to left, space, def.
	assert ids[4..8] == [u32(28), 5, 25, 13]
	for i in 1 .. pos.glyphs.len {
		assert pos.glyphs[i].x >= pos.glyphs[i - 1].x
	}
}

fn test_devanagari_conjuncts_reduce_the_glyph_count() {
	mut cx := fixture_cx()
	text := 'क्षत्रिय'
	p := shape_one(mut cx, text, tstyle('Noto Sans Devanagari', 1000))
	assert visual(p) == ['12=0+717', '49=9+259', '23=9+552', '8=21+580']
	assert p.glyphs.len < text.runes().len
	n := shape_one(mut cx, 'नमस्ते', tstyle('Noto Sans Devanagari', 1000))
	assert visual(n) == ['6=0+555', '7=3+598', '20=6+389', '5=12+570', '3=15+0']
}

fn test_ideographs_break_between_characters_but_not_before_closing_punctuation() {
	mut cx := fixture_cx()
	text := '你好世界。'
	mut p := shape_one(mut cx, text, tstyle('Noto Sans SC', 1000))
	assert visual(p) == ['4=0+1000', '5=3+1000', '2=6+1000', '9=9+1000', '1=12+1000']
	// Line opportunities only (word boundaries, Parley's `Boundary::Word`, are not tested here).
	assert p.clusters.map(it.boundary in [.line, .mandatory]) == [false, true, true, true, false]
	p.break_lines(3500)
	assert p.lines.len == 2
	assert p.lines.map('${it.text_start}..${it.text_end}') == ['0..9', '9..15']
}

fn test_latin_word_breaking() {
	mut cx := fixture_cx()
	mut p := shape_one(mut cx, 'hello world foo', tstyle('Fira Mono', 1000))
	p.break_lines(6000)
	assert p.lines.len == 2
	assert p.lines[0].break_reason == .regular
	assert p.lines[0].metrics.trailing_whitespace == 600
	assert p.width == 5400
	assert p.full_width == 5400
	p.break_lines(0)
	assert p.width == 3000 // min-content: the longest word
	p.break_lines(none)
	assert p.lines.len == 1
	assert p.width == 9000
}

fn test_line_break_modes() {
	mut cx := fixture_cx()
	base := tstyle('Fira Mono', 1000)
	mut no_wrap := cx.shape(
		text:      'hello world'
		styles:    [base]
		linebreak: .no_wrap
	)!
	no_wrap.break_lines(2000)
	assert no_wrap.lines.len == 1
	mut any := cx.shape(text: 'hello', styles: [base], linebreak: .any_character)!
	any.break_lines(2000)
	assert any.lines.map('${it.text_start}..${it.text_end}') == ['0..3', '3..5']
	mut word := cx.shape(text: 'helloworld', styles: [base])!
	word.break_lines(3000)
	assert word.lines.len == 1
	mut anywhere := cx.shape(text: 'helloworld', styles: [base], linebreak: .word_or_character)!
	anywhere.break_lines(3000)
	assert anywhere.lines.map('${it.text_start}..${it.text_end}') == ['0..5', '5..10']
	assert anywhere.lines[0].break_reason == .emergency
	mut explicit := cx.shape(text: 'ab\ncd', styles: [base])!
	explicit.break_lines(none)
	assert explicit.lines.len == 2
	assert explicit.lines[0].break_reason == .explicit
}

fn test_line_height_and_scale() {
	mut cx := fixture_cx()
	mut p := shape_one(mut cx, 'ab\ncd', tstyle('Fira Mono', 20))
	assert p.lines[0].metrics.line_height == 24
	assert p.height == 48
	px := TextStyle{
		...tstyle('Fira Mono', 20)
		line_height: LineHeight.px(30)
	}
	q := cx.shape(text: 'ab', styles: [px], scale: 2)!
	assert q.height == 60
	assert q.full_width == 2 * 2 * 12
	// Baselines are whole pixels (quantized).
	for l in p.lines {
		assert l.metrics.baseline == f32(int(l.metrics.baseline))
	}
	assert p.lines[1].metrics.baseline - p.lines[0].metrics.baseline == 24
}

fn test_letter_spacing() {
	mut cx := fixture_cx()
	s := TextStyle{
		...tstyle('Fira Mono', 1000)
		letter_spacing: 10
	}
	p := shape_one(mut cx, 'ab', s)
	assert p.full_width == 1220
	pos := p.positioned()
	assert pos.glyphs[1].x == 610
}

fn test_alignment() {
	mut cx := fixture_cx()
	mut p := shape_one(mut cx, 'hello world foo', tstyle('Fira Mono', 1000))
	p.break_lines(6000)
	p.align(.center)
	assert p.lines[1].metrics.offset == 300
	p.align(.right)
	assert p.lines[1].metrics.offset == 600
	p.align(.end)
	assert p.lines[1].metrics.offset == 600
	p.align(.left)
	assert p.lines[1].metrics.offset == 0
	mut j := shape_one(mut cx, 'aa bb cc', tstyle('Fira Mono', 1000))
	j.break_lines(4000)
	j.align(.justified)
	pos := j.positioned()
	// The one inner space of the first line takes all the free space.
	assert pos.glyphs[3].x == 2800
	// The last line is not justified.
	assert pos.glyphs[6].x == 0
	// Re-breaking undoes justification.
	j.break_lines(none)
	j.align(.left)
	assert j.positioned().glyphs[3].x == 1800
}

fn test_inline_boxes() {
	mut cx := fixture_cx()
	p := cx.shape(
		text:   'ab'
		styles: [tstyle('Fira Mono', 1000)]
		boxes:  [InlineBoxItem{
			id:     7
			index:  1
			width:  100
			height: 50
			kind:   .in_flow
		}]
	)!
	pos := p.positioned()
	assert pos.boxes.len == 1
	assert pos.boxes[0].x == 600
	assert pos.boxes[0].y == p.lines[0].metrics.baseline - 50
	assert pos.glyphs[1].x == 700
	assert p.full_width == 1300
}

fn test_run_metrics_and_empty_text() {
	mut cx := fixture_cx()
	p := shape_one(mut cx, 'x', tstyle('Fira Mono', 20))
	m := p.runs[0].metrics
	assert m.ascent > 0 && m.descent > 0
	assert m.underline_size > 0 && m.strikethrough_size > 0
	assert m.underline_offset < 0
	assert m.strikethrough_offset > 0
	empty := shape_one(mut cx, '', tstyle('Fira Mono', 20))
	assert empty.lines.len == 1
	assert empty.height == 24
	// Parley lays out a space for empty text: it has width only as whitespace.
	assert empty.width == 0
}

fn test_spans_keep_their_style_index() {
	mut cx := fixture_cx()
	p := cx.shape(
		text:   'abcd'
		styles: [tstyle('Fira Mono', 1000), TextStyle{
			...tstyle('Fira Mono', 1000)
			brush: TextBrush{
				section_index: 1
			}
		}]
		ranges: [StyleRange{0, 2, 0}, StyleRange{2, 4, 1}]
	)!
	// One shaping run (same shaping properties), two glyph runs.
	assert p.runs.len == 1
	pos := p.positioned()
	assert pos.runs.map(it.style_index) == [u16(0), 1]
	assert pos.runs[1].offset == 1200
	assert pos.runs[1].advance == 1200
}

fn test_right_to_left_paragraphs_align_from_the_right() {
	mut cx := fixture_cx()
	mut p := shape_one(mut cx, 'سلام', tstyle('Noto Sans Arabic', 1000))
	p.break_lines(3000)
	p.align(.start)
	assert p.lines[0].metrics.offset == 3000 - 1867
	p.align(.left)
	assert p.lines[0].metrics.offset == 0
	p.align(.end)
	assert p.lines[0].metrics.offset == 0
}
