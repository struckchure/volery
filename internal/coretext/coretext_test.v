module coretext

fn test_installed_fonts_and_fallback() {
	$if macos {
		fonts := installed_fonts()
		assert fonts.len > 50
		assert fonts.any(it.family == 'Helvetica')
		assert fonts.all(it.path.len > 0)
		cjk := fallback_fonts('日', 'Helvetica')
		assert cjk.len > 1
		assert !cjk.any(it.family == 'Helvetica')
		assert fallback_fonts('a', 'Helvetica').any(it.family == 'Helvetica')
	} $else {
		assert installed_fonts().len == 0
		assert fallback_fonts('a', '').len == 0
	}
}
