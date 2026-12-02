module unibreak

// positions lists the byte offsets after which `want` occurs.
fn positions(brks []u8, want u8) []int {
	mut out := []int{}
	for i, b in brks {
		if b == want {
			out << i + 1
		}
	}
	return out
}

fn test_latin_breaks_after_spaces() {
	b := line_breaks('hello big world', '')
	assert positions(b, line_allow) == [6, 10]
	assert b.last() == line_indeterminate // the text does not end a line
}

fn test_newline_is_mandatory() {
	b := line_breaks('ab\ncd', '')
	assert b[2] == line_must
	assert positions(b, line_allow) == []
}

fn test_cjk_breaks_between_ideographs() {
	text := '日本語' // three 3-byte characters
	b := line_breaks(text, '')
	assert positions(b, line_allow) == [3, 6]
	assert b[0] == line_inside_char
}

fn test_words_and_graphemes() {
	w := word_breaks('hi there', '')
	assert w[1] == break_yes // after "hi"
	g := grapheme_breaks('éx') // e + combining acute, then x
	assert g[0] == break_no // e and the accent are one grapheme
	assert line_breaks('', '').len == 0
}
