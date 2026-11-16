module shader

// TokKind is the kind of a GLSL token, as far as the preprocessor needs to
// know: it never parses expressions, only brackets, statement ends,
// attributes and qualified names.
enum TokKind {
	ws
	comment
	directive // a `#` line, up to its end (with `\` continuations)
	ident
	number
	at    // `@name`: a Volery conditional or a sokol-shdc annotation
	punct // one character, or `::`, `&&`, `||`
}

struct Tok {
	kind  TokKind
	start int
	end   int
}

fn (t Tok) text(src string) string {
	return src[t.start..t.end]
}

fn (t Tok) is(src string, s string) bool {
	return t.end - t.start == s.len && src[t.start..t.end] == s
}

fn (t Tok) trivia() bool {
	return t.kind in [.ws, .comment]
}

fn lex(src string) []Tok {
	mut toks := []Tok{cap: src.len / 3}
	mut i := 0
	n := src.len
	for i < n {
		c := src[i]
		start := i
		if c == ` ` || c == `\t` || c == `\n` || c == `\r` {
			for i < n && (src[i] == ` ` || src[i] == `\t` || src[i] == `\n` || src[i] == `\r`) {
				i++
			}
			toks << Tok{.ws, start, i}
		} else if c == `/` && i + 1 < n && src[i + 1] == `/` {
			for i < n && src[i] != `\n` {
				i++
			}
			toks << Tok{.comment, start, i}
		} else if c == `/` && i + 1 < n && src[i + 1] == `*` {
			i += 2
			for i < n && !(src[i] == `*` && i + 1 < n && src[i + 1] == `/`) {
				i++
			}
			i = if i < n { i + 2 } else { n }
			toks << Tok{.comment, start, i}
		} else if c == `#` {
			for i < n && src[i] != `\n` {
				if src[i] == `\\` && i + 1 < n && src[i + 1] == `\n` {
					i++
				}
				i++
			}
			toks << Tok{.directive, start, i}
		} else if c.is_letter() || c == `_` {
			for i < n && (src[i].is_letter() || src[i].is_digit() || src[i] == `_`) {
				i++
			}
			toks << Tok{.ident, start, i}
		} else if c.is_digit() || (c == `.` && i + 1 < n && src[i + 1].is_digit()) {
			for i < n && (src[i].is_letter() || src[i].is_digit() || src[i] == `.` || src[i] == `_`
				|| ((src[i] == `+` || src[i] == `-`) && (src[i - 1] == `e` || src[i - 1] == `E`))) {
				i++
			}
			toks << Tok{.number, start, i}
		} else if c == `@` {
			i++
			for i < n && (src[i].is_letter() || src[i].is_digit() || src[i] == `_`) {
				i++
			}
			toks << Tok{.at, start, i}
		} else if i + 1 < n && ((c == `:` && src[i + 1] == `:`) || (c == `&` && src[i + 1] == `&`)
			|| (c == `|` && src[i + 1] == `|`)) {
			i += 2
			toks << Tok{.punct, start, i}
		} else {
			i++
			toks << Tok{.punct, start, i}
		}
	}
	return toks
}

// next_sig returns the index of the first token at or after `i` that is not
// whitespace or a comment, or `toks.len`.
fn next_sig(toks []Tok, i int) int {
	mut j := i
	for j < toks.len && toks[j].trivia() {
		j++
	}
	return j
}

// newlines returns the line breaks of `s`, so removed text keeps line
// numbers.
fn newlines(s string) string {
	return '\n'.repeat(s.count('\n'))
}

// line_of returns the 1-based line of byte offset `pos`.
fn line_of(src string, pos int) int {
	return src[..pos].count('\n') + 1
}
