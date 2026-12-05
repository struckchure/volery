module reflect

import strings

// Value is a reflected value without a static type: the RON data model
// (Bevy's dynamic types: `DynamicStruct`, `DynamicTupleStruct`,
// `DynamicList`, `DynamicMap`, `DynamicEnum`, plus primitives). Scene
// files, `.meta` files and BRP payloads all go through it.
pub enum ValueKind {
	unit // `()`
	boolean
	number // kept as text, parsed by the receiving type
	str
	char
	ident   // a bare identifier: a unit enum variant or `None`
	struct_ // `Name(a: 1, b: 2)` or `(a: 1)`: named fields
	tuple   // `Name(1, 2)` or `(1, 2)`: positional items
	list    // `[1, 2]`
	map     // `{"k": v}`
}

// Value is one node of a RON document.
pub struct Value {
pub mut:
	kind    ValueKind
	text    string // number text, string contents, identifier, char
	b       bool
	name    string  // struct / tuple / enum variant name, may be empty
	fields  []Field // struct fields, in order
	items   []Value // tuple and list items
	entries []Entry // map entries, in order
	// is_f32 marks a number written from an `f32` (by `to_value`), so JSON
	// output can widen it to f64 as Bevy's remote protocol does.
	is_f32 bool
}

// Field is one named struct field.
pub struct Field {
pub mut:
	name  string
	value Value
}

// Entry is one map entry.
pub struct Entry {
pub mut:
	key   Value
	value Value
}

// unit returns `()`.
pub fn unit() Value {
	return Value{
		kind: .unit
	}
}

// boolean returns a bool value.
pub fn boolean(b bool) Value {
	return Value{
		kind: .boolean
		b:    b
	}
}

// number_f32 returns a number written from an `f32`.
pub fn number_f32(text string) Value {
	return Value{
		kind:   .number
		text:   text
		is_f32: true
	}
}

// number returns a number kept as text.
pub fn number(text string) Value {
	return Value{
		kind: .number
		text: text
	}
}

// str_value returns a string value.
pub fn str_value(s string) Value {
	return Value{
		kind: .str
		text: s
	}
}

// ident returns a bare identifier (a unit variant).
pub fn ident(s string) Value {
	return Value{
		kind: .ident
		text: s
	}
}

// struct_value returns a struct with named fields.
pub fn struct_value(name string, fields []Field) Value {
	return Value{
		kind:   .struct_
		name:   name
		fields: fields
	}
}

// tuple_value returns a tuple of items.
pub fn tuple_value(name string, items []Value) Value {
	return Value{
		kind:  .tuple
		name:  name
		items: items
	}
}

// list_value returns a list.
pub fn list_value(items []Value) Value {
	return Value{
		kind:  .list
		items: items
	}
}

// map_value returns a map.
pub fn map_value(entries []Entry) Value {
	return Value{
		kind:    .map
		entries: entries
	}
}

// field returns a struct field's value.
pub fn (v &Value) field(name string) ?Value {
	for f in v.fields {
		if f.name == name {
			return f.value
		}
	}
	return none
}

// set_field sets or adds a struct field.
pub fn (mut v Value) set_field(name string, value Value) {
	for mut f in v.fields {
		if f.name == name {
			f.value = value
			return
		}
	}
	v.fields << Field{name, value}
}

// get returns a map entry by string key.
pub fn (v &Value) get(key string) ?Value {
	for e in v.entries {
		if e.key.kind == .str && e.key.text == key {
			return e.value
		}
	}
	return none
}

// as_f64 parses a number (ints are accepted where floats are expected, as
// in Bevy's `.meta` files).
pub fn (v &Value) as_f64() !f64 {
	if v.kind != .number {
		return error('expected a number, found ${v.kind}')
	}
	return v.text.f64()
}

// as_i64 parses an integer.
pub fn (v &Value) as_i64() !i64 {
	if v.kind != .number {
		return error('expected an integer, found ${v.kind}')
	}
	if v.text.contains('.') || v.text.contains('e') {
		return error('expected an integer, found `${v.text}`')
	}
	if v.text.starts_with('0x') {
		return i64(v.text[2..].parse_int(16, 64)!)
	}
	return v.text.i64()
}

// ParseError is a RON syntax error with its position.
pub struct ParseError {
	Error
pub:
	line    int
	col     int
	message string
}

// msg describes the error.
pub fn (e ParseError) msg() string {
	return '${e.line}:${e.col}: ${e.message}'
}

struct Parser {
	src string
mut:
	pos int
}

// parse_ron parses a RON document.
pub fn parse_ron(src string) !Value {
	mut p := Parser{
		src: src
	}
	p.skip_ws()
	// `#![enable(...)]` extension attributes are accepted and ignored.
	for p.peek() == `#` {
		for p.pos < p.src.len && p.src[p.pos] != `\n` {
			p.pos++
		}
		p.skip_ws()
	}
	v := p.value()!
	p.skip_ws()
	if p.pos < p.src.len {
		return p.err('unexpected `${p.src[p.pos..p.pos + 1]}` after the value')
	}
	return v
}

fn (p &Parser) err(msg string) IError {
	mut line := 1
	mut col := 1
	for i in 0 .. p.pos {
		if i < p.src.len && p.src[i] == `\n` {
			line++
			col = 1
		} else {
			col++
		}
	}
	return ParseError{
		line:    line
		col:     col
		message: msg
	}
}

fn (p &Parser) peek() u8 {
	return if p.pos < p.src.len { p.src[p.pos] } else { 0 }
}

fn (mut p Parser) skip_ws() {
	for p.pos < p.src.len {
		c := p.src[p.pos]
		if c in [` `, `\t`, `\n`, `\r`] {
			p.pos++
		} else if c == `/` && p.pos + 1 < p.src.len && p.src[p.pos + 1] == `/` {
			for p.pos < p.src.len && p.src[p.pos] != `\n` {
				p.pos++
			}
		} else if c == `/` && p.pos + 1 < p.src.len && p.src[p.pos + 1] == `*` {
			p.pos += 2
			for p.pos + 1 < p.src.len && !(p.src[p.pos] == `*` && p.src[p.pos + 1] == `/`) {
				p.pos++
			}
			p.pos += 2
		} else {
			break
		}
	}
}

fn (mut p Parser) expect(c u8) ! {
	p.skip_ws()
	if p.peek() != c {
		return p.err('expected `${c.ascii_str()}`')
	}
	p.pos++
}

fn is_ident_start(c u8) bool {
	return c.is_letter() || c == `_`
}

fn is_ident_char(c u8) bool {
	return c.is_letter() || c.is_digit() || c == `_`
}

fn (mut p Parser) value() !Value {
	p.skip_ws()
	c := p.peek()
	if c == 0 {
		return p.err('unexpected end of input')
	}
	if c == `"` {
		return str_value(p.string_lit()!)
	}
	if c == `r` && p.pos + 1 < p.src.len && (p.src[p.pos + 1] == `"` || p.src[p.pos + 1] == `#`) {
		return str_value(p.raw_string()!)
	}
	if c == `'` {
		p.pos++
		start := p.pos
		for p.pos < p.src.len && p.src[p.pos] != `'` {
			if p.src[p.pos] == `\\` {
				p.pos++
			}
			p.pos++
		}
		s := p.src[start..p.pos]
		p.pos++
		return Value{
			kind: .char
			text: s
		}
	}
	if c == `[` {
		p.pos++
		mut items := []Value{}
		for {
			p.skip_ws()
			if p.peek() == `]` {
				p.pos++
				break
			}
			items << p.value()!
			p.skip_ws()
			if p.peek() == `,` {
				p.pos++
			} else if p.peek() != `]` {
				return p.err('expected `,` or `]`')
			}
		}
		return list_value(items)
	}
	if c == `{` {
		p.pos++
		mut entries := []Entry{}
		for {
			p.skip_ws()
			if p.peek() == `}` {
				p.pos++
				break
			}
			k := p.value()!
			p.expect(`:`)!
			v := p.value()!
			entries << Entry{k, v}
			p.skip_ws()
			if p.peek() == `,` {
				p.pos++
			} else if p.peek() != `}` {
				return p.err('expected `,` or `}`')
			}
		}
		return map_value(entries)
	}
	if c == `(` {
		return p.paren('')!
	}
	if c.is_digit() || c == `-` || c == `+` || c == `.` {
		start := p.pos
		p.pos++
		for p.pos < p.src.len {
			d := p.src[p.pos]
			if d.is_alnum() || d in [`.`, `_`] || ((d == `-` || d == `+`)
				&& p.src[p.pos - 1] in [`e`, `E`]) {
				p.pos++
			} else {
				break
			}
		}
		return number(p.src[start..p.pos].replace('_', ''))
	}
	if is_ident_start(c) {
		start := p.pos
		for p.pos < p.src.len && is_ident_char(p.src[p.pos]) {
			p.pos++
		}
		name := p.src[start..p.pos]
		if name == 'true' || name == 'false' {
			return boolean(name == 'true')
		}
		if name in ['inf', 'NaN'] {
			return number(name)
		}
		// Whitespace before the parenthesis is accepted (`Descriptor (`, as
		// in Bevy's own `.meta` files).
		save := p.pos
		p.skip_ws()
		if p.peek() == `(` {
			return p.paren(name)!
		}
		p.pos = save
		return ident(name)
	}
	return p.err('unexpected `${c.ascii_str()}`')
}

// paren parses `(…)` after an optional name: named fields make a struct,
// otherwise a tuple.
fn (mut p Parser) paren(name string) !Value {
	p.expect(`(`)!
	p.skip_ws()
	if p.peek() == `)` {
		p.pos++
		return if name == '' { unit() } else { struct_value(name, []) }
	}
	// Named field: identifier followed by `:` (but not `::`).
	save := p.pos
	if is_ident_start(p.peek()) {
		start := p.pos
		for p.pos < p.src.len && is_ident_char(p.src[p.pos]) {
			p.pos++
		}
		fname := p.src[start..p.pos]
		p.skip_ws()
		if p.peek() == `:` && !(p.pos + 1 < p.src.len && p.src[p.pos + 1] == `:`) {
			p.pos = save
			mut fields := []Field{}
			for {
				p.skip_ws()
				if p.peek() == `)` {
					p.pos++
					break
				}
				fs := p.pos
				for p.pos < p.src.len && is_ident_char(p.src[p.pos]) {
					p.pos++
				}
				fname2 := p.src[fs..p.pos]
				if fname2 == '' {
					return p.err('expected a field name')
				}
				p.expect(`:`)!
				fields << Field{fname2, p.value()!}
				p.skip_ws()
				if p.peek() == `,` {
					p.pos++
				} else if p.peek() != `)` {
					return p.err('expected `,` or `)`')
				}
			}
			return struct_value(name, fields)
		}
		_ = fname
	}
	p.pos = save
	mut items := []Value{}
	for {
		p.skip_ws()
		if p.peek() == `)` {
			p.pos++
			break
		}
		items << p.value()!
		p.skip_ws()
		if p.peek() == `,` {
			p.pos++
		} else if p.peek() != `)` {
			return p.err('expected `,` or `)`')
		}
	}
	return tuple_value(name, items)
}

fn (mut p Parser) string_lit() !string {
	p.pos++
	mut sb := strings.new_builder(16)
	for p.pos < p.src.len {
		c := p.src[p.pos]
		if c == `"` {
			p.pos++
			return sb.str()
		}
		if c == `\\` && p.pos + 1 < p.src.len {
			p.pos++
			e := p.src[p.pos]
			match e {
				`n` { sb.write_u8(`\n`) }
				`t` { sb.write_u8(`\t`) }
				`r` { sb.write_u8(`\r`) }
				`0` { sb.write_u8(0) }
				`\\` { sb.write_u8(`\\`) }
				`"` { sb.write_u8(`"`) }
				`'` { sb.write_u8(`'`) }
				`u` {
					// \u{XXXX}
					close := p.src.index_after('}', p.pos) or { return p.err('bad \\u escape') }
					hex := p.src[p.pos + 2..close]
					cp := u32(hex.parse_uint(16, 32)!)
					sb.write_string(utf32_to_str(cp))
					p.pos = close
				}
				else { sb.write_u8(e) }
			}
			p.pos++
			continue
		}
		sb.write_u8(c)
		p.pos++
	}
	return p.err('unterminated string')
}

fn (mut p Parser) raw_string() !string {
	p.pos++ // r
	mut hashes := 0
	for p.peek() == `#` {
		hashes++
		p.pos++
	}
	p.expect(`"`)!
	end := '"' + '#'.repeat(hashes)
	close := p.src.index_after(end, p.pos) or { return p.err('unterminated raw string') }
	s := p.src[p.pos..close]
	p.pos = close + end.len
	return s
}

// to_ron writes a value with Bevy's RON settings
// (`PrettyConfig::default().indentor("  ").new_line("\n")`): two-space
// indent, trailing commas, struct names omitted, tuples inline.
pub fn (v &Value) to_ron() string {
	return v.to_ron_with('  ')
}

// to_ron_with writes a value like `to_ron` with `indentor` for each level
// (ron's `PrettyConfig::default()` uses four spaces, which Bevy keeps for
// files such as the schedule data).
pub fn (v &Value) to_ron_with(indentor string) string {
	mut sb := strings.new_builder(256)
	write_value(mut sb, v, 0, indentor)
	return sb.str()
}

fn indent(mut sb strings.Builder, n int, ind string) {
	for _ in 0 .. n {
		sb.write_string(ind)
	}
}

fn write_string_lit(mut sb strings.Builder, s string) {
	sb.write_u8(`"`)
	for c in s {
		match c {
			`"` { sb.write_string('\\"') }
			`\\` { sb.write_string('\\\\') }
			`\n` { sb.write_string('\\n') }
			`\t` { sb.write_string('\\t') }
			`\r` { sb.write_string('\\r') }
			else { sb.write_u8(c) }
		}
	}
	sb.write_u8(`"`)
}

fn write_value(mut sb strings.Builder, v &Value, depth int, ind string) {
	match v.kind {
		.unit {
			sb.write_string('()')
		}
		.boolean {
			sb.write_string(if v.b { 'true' } else { 'false' })
		}
		.number, .ident {
			sb.write_string(v.text)
		}
		.str {
			write_string_lit(mut sb, v.text)
		}
		.char {
			sb.write_string("'${v.text}'")
		}
		.struct_ {
			// Struct names are omitted (Bevy's writer), except for enum
			// variants, which keep theirs.
			sb.write_string(v.name)
			if v.fields.len == 0 {
				sb.write_string('()')
				return
			}
			sb.write_string('(\n')
			for f in v.fields {
				indent(mut sb, depth + 1, ind)
				sb.write_string(f.name)
				sb.write_string(': ')
				write_value(mut sb, f.value, depth + 1, ind)
				sb.write_string(',\n')
			}
			indent(mut sb, depth, ind)
			sb.write_u8(`)`)
		}
		.tuple {
			sb.write_string(v.name)
			sb.write_u8(`(`)
			for i, it in v.items {
				if i > 0 {
					sb.write_string(', ')
				}
				write_value(mut sb, it, depth, ind)
			}
			sb.write_u8(`)`)
		}
		.list {
			if v.items.len == 0 {
				sb.write_string('[]')
				return
			}
			sb.write_string('[\n')
			for it in v.items {
				indent(mut sb, depth + 1, ind)
				write_value(mut sb, it, depth + 1, ind)
				sb.write_string(',\n')
			}
			indent(mut sb, depth, ind)
			sb.write_u8(`]`)
		}
		.map {
			if v.entries.len == 0 {
				sb.write_string('{}')
				return
			}
			sb.write_string('{\n')
			for e in v.entries {
				indent(mut sb, depth + 1, ind)
				write_value(mut sb, e.key, depth + 1, ind)
				sb.write_string(': ')
				write_value(mut sb, e.value, depth + 1, ind)
				sb.write_string(',\n')
			}
			indent(mut sb, depth, ind)
			sb.write_u8(`}`)
		}
	}
}

// float_text formats a float in Rust's shortest round-trip style: `1.0`,
// `0.1`, `-3.5`; integral values keep `.0`.
pub fn float_text(f f64) string {
	if f != f {
		return 'NaN'
	}
	if f > 1.0e308 {
		return 'inf'
	}
	if f < -1.0e308 {
		return '-inf'
	}
	mut s := f.str()
	if !s.contains('.') && !s.contains('e') {
		s += '.0'
	}
	return s
}

// float32_text is `float_text` with f32 shortest digits.
pub fn float32_text(f f32) string {
	if f != f {
		return 'NaN'
	}
	mut s := f.str()
	if s == 'inf' || s == '-inf' {
		return s
	}
	if !s.contains('.') && !s.contains('e') {
		s += '.0'
	}
	return s
}
