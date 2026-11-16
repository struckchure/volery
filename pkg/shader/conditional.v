module shader

import strings

// apply_conditionals evaluates WESL-style `@if(expr)` / `@elif(expr)` /
// `@else` attributes against `flags` and returns `src` with the chosen
// elements kept and the others removed (their line breaks stay, so line
// numbers do not move).
//
// An attribute applies to the element after it:
// - inside parentheses (a parameter list): up to and including the next
//   `,` at the same depth, or up to the closing `)`;
// - elsewhere (a declaration, struct member or statement): up to and
//   including the next `;` at the same depth, or a `{ … }` code block (a
//   function body, compound statement or `if` / `for` / `while` body)
//   with its `else` / `while` continuation. `struct` and uniform-block
//   braces run on to their `;`.
//
// A trailing comma left before `)` by a removed last parameter is dropped.
pub fn apply_conditionals(src string, flags map[string]bool) !string {
	toks := lex(src)
	mut p := CondPass{
		src:   src
		toks:  toks
		flags: flags
		out:   strings.new_builder(src.len)
	}
	p.run(0, toks.len, false, true)!
	return drop_trailing_commas(p.out.str())
}

struct CondPass {
	src   string
	toks  []Tok
	flags map[string]bool
mut:
	out strings.Builder
}

struct Alt {
	cond string // empty for `@else`
	lo   int    // first token of the element (after the attribute)
	hi   int    // one past its last token
	at   int    // token index of the attribute
}

fn (mut p CondPass) err(tok int, msg string) IError {
	pos := if tok < p.toks.len { p.toks[tok].start } else { p.src.len }
	return error('line ${line_of(p.src, pos)}: ${msg}')
}

// run copies tokens `lo..hi`, resolving attribute chains. `global` is true
// at module scope, where `@if(X) { decl; decl; }` keeps the declarations
// without the braces.
fn (mut p CondPass) run(lo int, hi int, paren_ctx bool, global bool) ! {
	mut stack := []u8{}
	mut i := lo
	for i < hi {
		t := p.toks[i]
		if t.kind == .at && (t.is(p.src, '@if') || t.is(p.src, '@elif') || t.is(p.src, '@else')) {
			if !t.is(p.src, '@if') {
				return p.err(i, '`${t.text(p.src)}` without a preceding `@if`')
			}
			ctx := if stack.len == 0 { paren_ctx } else { stack.last() == `(` }
			i = p.chain(i, hi, ctx, global && stack.len == 0)!
			continue
		}
		if t.kind == .punct {
			c := p.src[t.start]
			if c in [`(`, `[`, `{`] {
				stack << c
			} else if c in [`)`, `]`, `}`] {
				if stack.len > 0 {
					stack.pop()
				}
			}
		}
		p.out.write_string(p.src[t.start..t.end])
		i++
	}
}

// attr_cond reads `(expr)` after an attribute at `at`; returns the
// expression and the index after `)`.
fn (mut p CondPass) attr_cond(at int, hi int) !(string, int) {
	j := next_sig(p.toks, at + 1)
	if j >= hi || !p.toks[j].is(p.src, '(') {
		return p.err(at, '`${p.toks[at].text(p.src)}` needs a condition in parentheses')
	}
	mut depth := 0
	for k := j; k < hi; k++ {
		if p.toks[k].is(p.src, '(') {
			depth++
		} else if p.toks[k].is(p.src, ')') {
			depth--
			if depth == 0 {
				return p.src[p.toks[j].end..p.toks[k].start], k + 1
			}
		}
	}
	return p.err(at, 'unclosed condition')
}

fn (mut p CondPass) chain(at int, hi int, ctx bool, global bool) !int {
	mut alts := []Alt{}
	mut a := at
	for {
		is_else := p.toks[a].is(p.src, '@else')
		mut cond := ''
		mut after := a + 1
		if !is_else {
			cond, after = p.attr_cond(a, hi)!
		}
		start := next_sig(p.toks, after)
		if start >= hi {
			return p.err(a, '`${p.toks[a].text(p.src)}` is not followed by an element')
		}
		end := p.scan_element(start, hi, ctx)
		if end <= start {
			return p.err(a, '`${p.toks[a].text(p.src)}` is not followed by an element')
		}
		alts << Alt{cond, after, end, a}
		if is_else {
			break
		}
		q := next_sig(p.toks, end)
		if q < hi && p.toks[q].kind == .at && (p.toks[q].is(p.src, '@elif')
			|| p.toks[q].is(p.src, '@else')) {
			a = q
			continue
		}
		break
	}
	mut chosen := -1
	for k, alt in alts {
		if alt.cond.len == 0 || eval_condition(alt.cond, p.flags) or { return p.err(alt.at, err.msg()) } {
			chosen = k
			break
		}
	}
	for k, alt in alts {
		// The attribute itself, and the trivia before the next one.
		attr_end := alt.lo
		p.out.write_string(newlines(p.src[p.toks[alt.at].start..p.toks[attr_end - 1].end]))
		if k == chosen {
			first := next_sig(p.toks, alt.lo)
			if global && p.toks[first].is(p.src, '{') && p.toks[alt.hi - 1].is(p.src, '}') {
				// A block of module-scope declarations.
				p.run(alt.lo, first, ctx, global)!
				p.out.write_u8(` `)
				p.run(first + 1, alt.hi - 1, ctx, true)!
				p.out.write_u8(` `)
			} else {
				p.run(alt.lo, alt.hi, ctx, false)!
			}
		} else {
			p.out.write_string(newlines(p.src[p.toks[alt.lo].start..p.toks[alt.hi - 1].end]))
		}
		if k + 1 < alts.len {
			gap_lo := alt.hi
			gap_hi := alts[k + 1].at
			if gap_hi > gap_lo {
				p.out.write_string(newlines(p.src[p.toks[gap_lo].start..p.toks[gap_hi - 1].end]))
			}
		}
	}
	return alts.last().hi
}

// scan_element returns one past the last token of the element starting at
// `lo` (see `apply_conditionals`).
fn (p &CondPass) scan_element(lo int, hi int, paren_ctx bool) int {
	mut depth := 0
	mut code := []bool{}
	mut prev := -1
	for i := lo; i < hi; i++ {
		t := p.toks[i]
		if t.trivia() {
			continue
		}
		if t.kind == .punct {
			match p.src[t.start..t.end] {
				'(', '[' {
					depth++
				}
				'{' {
					is_code := depth == 0 && (prev == -1 || p.toks[prev].is(p.src, ')')
						|| p.toks[prev].is(p.src, 'else') || p.toks[prev].is(p.src, 'do'))
					code << is_code
					depth++
				}
				')', ']' {
					if depth == 0 {
						return i
					}
					depth--
				}
				'}' {
					if depth == 0 {
						return i
					}
					depth--
					was_code := if code.len > 0 { code.pop() } else { false }
					if depth == 0 && was_code {
						n := next_sig(p.toks, i + 1)
						if n < hi && (p.toks[n].is(p.src, 'else') || p.toks[n].is(p.src, 'while')) {
							prev = i
							continue
						}
						return i + 1
					}
				}
				';' {
					if depth == 0 {
						n := next_sig(p.toks, i + 1)
						if n < hi && p.toks[n].is(p.src, 'else') {
							prev = i
							continue
						}
						return i + 1
					}
				}
				',' {
					if depth == 0 && paren_ctx {
						return i + 1
					}
				}
				else {}
			}
		}
		prev = i
	}
	return hi
}

// eval_condition evaluates an `@if` expression: identifiers (shader defs;
// unknown ones are false), `true`, `false`, `!`, `&&`, `||` and
// parentheses.
pub fn eval_condition(expr string, flags map[string]bool) !bool {
	toks := lex(expr).filter(!it.trivia())
	mut e := CondExpr{
		src:   expr
		toks:  toks
		flags: flags
	}
	v := e.or_expr()!
	if e.pos != toks.len {
		return error('unexpected `${toks[e.pos].text(expr)}` in condition `${expr.trim_space()}`')
	}
	return v
}

struct CondExpr {
	src   string
	toks  []Tok
	flags map[string]bool
mut:
	pos int
}

fn (mut e CondExpr) peek(s string) bool {
	return e.pos < e.toks.len && e.toks[e.pos].is(e.src, s)
}

fn (mut e CondExpr) or_expr() !bool {
	mut v := e.and_expr()!
	for e.peek('||') {
		e.pos++
		r := e.and_expr()!
		v = v || r
	}
	return v
}

fn (mut e CondExpr) and_expr() !bool {
	mut v := e.unary()!
	for e.peek('&&') {
		e.pos++
		r := e.unary()!
		v = v && r
	}
	return v
}

fn (mut e CondExpr) unary() !bool {
	if e.pos >= e.toks.len {
		return error('incomplete condition `${e.src.trim_space()}`')
	}
	if e.peek('!') {
		e.pos++
		return !e.unary()!
	}
	if e.peek('(') {
		e.pos++
		v := e.or_expr()!
		if !e.peek(')') {
			return error('missing `)` in condition `${e.src.trim_space()}`')
		}
		e.pos++
		return v
	}
	t := e.toks[e.pos]
	if t.kind != .ident {
		return error('unexpected `${t.text(e.src)}` in condition `${e.src.trim_space()}`')
	}
	e.pos++
	name := t.text(e.src)
	return match name {
		'true' { true }
		'false' { false }
		else { e.flags[name] or { false } }
	}
}

// drop_trailing_commas removes a `,` followed only by whitespace before a
// `)`, which GLSL rejects (WESL allows it).
fn drop_trailing_commas(s string) string {
	if !s.contains(',') {
		return s
	}
	mut b := strings.new_builder(s.len)
	for i := 0; i < s.len; i++ {
		if s[i] == `,` {
			mut j := i + 1
			for j < s.len && s[j] in [` `, `\t`, `\n`, `\r`] {
				j++
			}
			if j < s.len && s[j] == `)` {
				continue
			}
		}
		b.write_u8(s[i])
	}
	return b.str()
}
