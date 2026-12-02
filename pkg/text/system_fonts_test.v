module text

fn sys_style(family_name string) TextStyle {
	return TextStyle{
		families:  [FamilyName(family_name)]
		font_size: 20
	}
}

fn sys_shape(mut cx FontCx, s string, st TextStyle) ShapedParagraph {
	return cx.shape(text: s, styles: [st], ranges: [StyleRange{0, s.len, 0}]) or { panic(err) }
}

fn run_families(cx &FontCx, p ShapedParagraph) []string {
	mut out := []string{}
	for pr in p.runs {
		f := cx.face(pr.face_id) or { continue }
		if f.family !in out {
			out << f.family
		}
	}
	return out
}

fn test_system_fonts_are_off_by_default() {
	mut cx := FontCx{}
	cx.register_fonts(default_font_data)
	assert !cx.system_fonts_enabled()
	p := sys_shape(mut cx, 'Hi', sys_style('Helvetica'))
	assert run_families(cx, p) == ['Fira Mono']
}

fn test_system_family_generic_and_fallback() {
	$if !macos {
		return
	}
	mut cx := FontCx{}
	cx.register_fonts(default_font_data)
	cx.enable_system_fonts()
	assert cx.has_system_family('Helvetica')
	// A family name loads the installed family on first use.
	assert cx.family_id('Helvetica') == none
	p := sys_shape(mut cx, 'Hi', sys_style('Helvetica'))
	assert run_families(cx, p) == ['Helvetica']
	// Generic families map to the system defaults.
	q := cx.shape(
		text:   'Hi'
		styles: [TextStyle{
			families:  [FamilyName(GenericFontFamily.monospace)]
			font_size: 20
		}]
		ranges: [StyleRange{0, 2, 0}]
	)!
	assert run_families(cx, q) == ['Menlo']
	// A character no loaded font has falls back to an installed font.
	r := sys_shape(mut cx, 'a日', sys_style('Helvetica'))
	fams := run_families(cx, r)
	assert fams.len == 2
	assert fams[0] == 'Helvetica'
	for sr in r.runs {
		f := cx.face(sr.face_id) or { panic('no face') }
		if sr.text_start == 1 {
			assert f.glyph_index(`日`) != 0
		}
	}
	// A rebuild keeps generic mappings to system families.
	cx.clear()
	cx.register_fonts(default_font_data)
	cx.restore_generic_families()
	cx.drop_stale_faces()
	s := cx.shape(
		text:   'Hi'
		styles: [TextStyle{
			families:  [FamilyName(GenericFontFamily.monospace)]
			font_size: 20
		}]
		ranges: [StyleRange{0, 2, 0}]
	)!
	assert run_families(cx, s) == ['Menlo']
}
