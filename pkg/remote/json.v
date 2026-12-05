module remote

import x.json2
import strings
import volery.pkg.reflect

// JSON for the remote protocol: a writer with serde_json's number format,
// and the conversions between `reflect.Value` and `json2.Any` in the shapes
// Bevy's `TypedReflectSerializer` gives through `serde_json`:
// - structs: objects in field order; unit structs: `null`;
// - V enums: the variant name as a string; enums with data (sum types with
//   `to_ron`): externally tagged, `{"Variant": value}`;
// - options: `null` or the value itself;
// - lists, arrays, tuples and glam vectors: arrays;
// - maps: objects with the keys as strings;
// - f32 numbers widened to f64 before printing
//   (`-0.03006339818239212`), as Bevy's `serde_json::Value` does.

// encode writes `v` as compact JSON. Object keys keep their insertion
// order.
pub fn encode(v json2.Any) string {
	mut sb := strings.new_builder(128)
	write_any(mut sb, v)
	return sb.str()
}

// encode_pretty writes `v` as indented JSON, as serde_json's pretty
// printer does (two spaces, `"key": value`).
pub fn encode_pretty(v json2.Any) string {
	mut sb := strings.new_builder(256)
	write_pretty(mut sb, v, 0)
	return sb.str()
}

fn write_pretty(mut sb strings.Builder, v json2.Any, depth int) {
	pad := '  '.repeat(depth + 1)
	end := '  '.repeat(depth)
	match v {
		[]json2.Any {
			if v.len == 0 {
				sb.write_string('[]')
				return
			}
			sb.write_string('[\n')
			for i, x in v {
				sb.write_string(pad)
				write_pretty(mut sb, x, depth + 1)
				if i < v.len - 1 {
					sb.write_u8(`,`)
				}
				sb.write_u8(`\n`)
			}
			sb.write_string(end + ']')
		}
		map[string]json2.Any {
			if v.len == 0 {
				sb.write_string('{}')
				return
			}
			sb.write_string('{\n')
			mut i := 0
			for k, x in v {
				sb.write_string(pad)
				write_json_string(mut sb, k)
				sb.write_string(': ')
				write_pretty(mut sb, x, depth + 1)
				if i < v.len - 1 {
					sb.write_u8(`,`)
				}
				sb.write_u8(`\n`)
				i++
			}
			sb.write_string(end + '}')
		}
		else {
			write_any(mut sb, v)
		}
	}
}

fn write_any(mut sb strings.Builder, v json2.Any) {
	match v {
		json2.Null {
			sb.write_string('null')
		}
		bool {
			sb.write_string(if v { 'true' } else { 'false' })
		}
		string {
			write_json_string(mut sb, v)
		}
		f64 {
			sb.write_string(json_float(v))
		}
		f32 {
			sb.write_string(json_float(f64(v)))
		}
		i64, int, i32, i16, i8, u64, u32, u16, u8 {
			sb.write_string(v.str())
		}
		[]json2.Any {
			sb.write_u8(`[`)
			for i, x in v {
				if i > 0 {
					sb.write_u8(`,`)
				}
				write_any(mut sb, x)
			}
			sb.write_u8(`]`)
		}
		map[string]json2.Any {
			sb.write_u8(`{`)
			mut first := true
			for k, x in v {
				if !first {
					sb.write_u8(`,`)
				}
				first = false
				write_json_string(mut sb, k)
				sb.write_u8(`:`)
				write_any(mut sb, x)
			}
			sb.write_u8(`}`)
		}
		else {
			sb.write_string('null')
		}
	}
}

fn write_json_string(mut sb strings.Builder, s string) {
	sb.write_u8(`"`)
	for c in s {
		match c {
			`"` { sb.write_string('\\"') }
			`\\` { sb.write_string('\\\\') }
			`\n` { sb.write_string('\\n') }
			`\r` { sb.write_string('\\r') }
			`\t` { sb.write_string('\\t') }
			`\b` { sb.write_string('\\b') }
			`\f` { sb.write_string('\\f') }
			else {
				if c < 0x20 {
					sb.write_string('\\u00')
					sb.write_u8('0123456789abcdef'[c >> 4])
					sb.write_u8('0123456789abcdef'[c & 0xf])
				} else {
					sb.write_u8(c)
				}
			}
		}
	}
	sb.write_u8(`"`)
}

// json_float formats a float as serde_json (ryu) does: the shortest digits
// that round-trip, `1.0` for whole numbers, and scientific notation
// (`1e21`, `1e-7`) outside 1e-5 ≤ |x| < 1e16. NaN and infinities are
// `null`, as serde_json writes them.
pub fn json_float(f f64) string {
	if f != f || f > 1.7976931348623157e308 || f < -1.7976931348623157e308 {
		return 'null'
	}
	if f == 0 {
		return if 1.0 / f < 0 { '-0.0' } else { '0.0' }
	}
	s := f.str()
	neg := s.starts_with('-')
	body := if neg { s[1..] } else { s }
	mut mant := body
	mut exp := 0
	if body.contains('e') {
		mant = body.all_before('e')
		exp = body.all_after('e').int()
	}
	int_part := mant.all_before('.')
	frac_part := if mant.contains('.') { mant.all_after('.') } else { '' }
	mut digits := (int_part + frac_part).trim_left('0')
	// Position of the decimal point relative to the start of `digits`.
	lead_zeros := (int_part + frac_part).len - (int_part + frac_part).trim_left('0').len
	mut point := int_part.len + exp - lead_zeros
	digits = digits.trim_right('0')
	if digits == '' {
		digits = '0'
		point = 1
	}
	// Scientific exponent: d.ddd × 10^(point-1).
	sci := point - 1
	sign := if neg { '-' } else { '' }
	if sci < -5 || sci >= 16 {
		m := if digits.len == 1 { digits } else { digits[..1] + '.' + digits[1..] }
		return '${sign}${m}e${sci}'
	}
	if point <= 0 {
		return '${sign}0.${'0'.repeat(-point)}${digits}'
	}
	if point >= digits.len {
		return '${sign}${digits}${'0'.repeat(point - digits.len)}.0'
	}
	return '${sign}${digits[..point]}.${digits[point..]}'
}

// value_to_json converts a reflected value to JSON in Bevy's shapes.
pub fn value_to_json(v reflect.Value) json2.Any {
	match v.kind {
		.unit {
			return json2.null
		}
		.boolean {
			return v.b
		}
		.number {
			return number_json(v)
		}
		.str, .char {
			return v.text
		}
		.ident {
			// A unit enum variant, or `None`.
			if v.text == 'None' {
				return json2.null
			}
			return v.text
		}
		.struct_ {
			mut obj := map[string]json2.Any{}
			for f in v.fields {
				obj[f.name] = value_to_json(f.value)
			}
			if v.name != '' {
				// An enum variant with named fields: externally tagged.
				return json2.Any({
					v.name: json2.Any(obj)
				})
			}
			return obj
		}
		.tuple {
			if v.name == 'Some' && v.items.len == 1 {
				return value_to_json(v.items[0])
			}
			items := v.items.map(value_to_json(it))
			if v.name != '' {
				inner := if items.len == 1 { items[0] } else { json2.Any(items) }
				return json2.Any({
					v.name: inner
				})
			}
			return items
		}
		.list {
			return v.items.map(value_to_json(it))
		}
		.map {
			mut obj := map[string]json2.Any{}
			for e in v.entries {
				key := if e.key.kind in [.str, .ident, .char, .number] {
					e.key.text
				} else {
					encode(value_to_json(e.key))
				}
				obj[key] = value_to_json(e.value)
			}
			return obj
		}
	}
}

fn number_json(v reflect.Value) json2.Any {
	t := v.text
	if v.is_f32 {
		return f64(t.f32())
	}
	if t.contains('.') || t.contains('e') || t.contains('E') || t in ['NaN', 'inf', '-inf'] {
		return t.f64()
	}
	if t.starts_with('-') {
		return t.i64()
	}
	return t.u64()
}

// json_to_value converts JSON to a value `reflect.apply_value` accepts:
// objects become structs (an object with one capitalised key becomes that
// enum variant), arrays lists, `null` `None`.
pub fn json_to_value(j json2.Any) reflect.Value {
	match j {
		json2.Null {
			return reflect.ident('None')
		}
		bool {
			return reflect.boolean(j)
		}
		string {
			return reflect.str_value(j)
		}
		f64 {
			return reflect.number(json_number_text(j))
		}
		f32 {
			return reflect.number(json_number_text(f64(j)))
		}
		i64, int, i32, i16, i8, u64, u32, u16, u8 {
			return reflect.number(j.str())
		}
		[]json2.Any {
			return reflect.list_value(j.map(json_to_value(it)))
		}
		map[string]json2.Any {
			if j.len == 1 {
				for k, inner in j {
					if k.len > 0 && k[0] >= `A` && k[0] <= `Z` {
						return variant_value(k, inner)
					}
				}
			}
			mut fields := []reflect.Field{}
			for k, x in j {
				fields << reflect.Field{k, json_to_value(x)}
			}
			return reflect.struct_value('', fields)
		}
		else {
			return reflect.unit()
		}
	}
}

// json_number_text writes a decoded JSON number for `reflect`: whole
// numbers as integers (JSON does not tell `3` from `3.0`, and integer fields
// need the former; float fields read both), others in full precision.
fn json_number_text(f f64) string {
	if f == f64(i64(f)) && f > -9.2e18 && f < 9.2e18 {
		return i64(f).str()
	}
	return json_float(f)
}

fn variant_value(name string, inner json2.Any) reflect.Value {
	match inner {
		map[string]json2.Any {
			mut fields := []reflect.Field{}
			for k, x in inner {
				fields << reflect.Field{k, json_to_value(x)}
			}
			return reflect.struct_value(name, fields)
		}
		[]json2.Any {
			return reflect.tuple_value(name, inner.map(json_to_value(it)))
		}
		else {
			return reflect.tuple_value(name, [json_to_value(inner)])
		}
	}
}

// decode parses JSON text keeping integers exact (`i64`, or `u64` above
// i64), floats as `f64` and object keys in order, as serde_json's `Value`
// does (vlib's decoder turns every number into `f64`).
pub fn decode(text string) !json2.Any {
	mut p := JsonParser{
		src: text
	}
	p.skip_ws()
	v := p.value()!
	p.skip_ws()
	if p.pos != p.src.len {
		return p.err('trailing characters')
	}
	return v
}

struct JsonParser {
	src string
mut:
	pos int
}

fn (p &JsonParser) err(msg string) IError {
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
	return error('${msg} at line ${line} column ${col}')
}

fn (mut p JsonParser) skip_ws() {
	for p.pos < p.src.len && p.src[p.pos] in [` `, `\t`, `\n`, `\r`] {
		p.pos++
	}
}

fn (mut p JsonParser) value() !json2.Any {
	if p.pos >= p.src.len {
		return p.err('EOF while parsing a value')
	}
	c := p.src[p.pos]
	match c {
		`{` {
			return p.object()
		}
		`[` {
			return p.array()
		}
		`"` {
			return json2.Any(p.string_lit()!)
		}
		`t` {
			return p.literal('true', json2.Any(true))
		}
		`f` {
			return p.literal('false', json2.Any(false))
		}
		`n` {
			return p.literal('null', json2.Any(json2.null))
		}
		else {
			if c == `-` || (c >= `0` && c <= `9`) {
				return p.number()
			}
			return p.err('expected value')
		}
	}
}

fn (mut p JsonParser) literal(word string, v json2.Any) !json2.Any {
	if p.src[p.pos..].starts_with(word) {
		p.pos += word.len
		return v
	}
	return p.err('expected value')
}

fn (mut p JsonParser) number() !json2.Any {
	start := p.pos
	mut float := false
	if p.src[p.pos] == `-` {
		p.pos++
	}
	for p.pos < p.src.len {
		c := p.src[p.pos]
		if c >= `0` && c <= `9` {
			p.pos++
		} else if c in [`.`, `e`, `E`, `+`, `-`] {
			float = true
			p.pos++
		} else {
			break
		}
	}
	text := p.src[start..p.pos]
	if text == '-' {
		return p.err('invalid number')
	}
	if float {
		return json2.Any(text.f64())
	}
	if text.starts_with('-') {
		return json2.Any(text.i64())
	}
	u := text.u64()
	if u > u64(max_i64) {
		return json2.Any(u)
	}
	return json2.Any(i64(u))
}

fn (mut p JsonParser) string_lit() !string {
	p.pos++ // opening quote
	mut out := []u8{}
	for p.pos < p.src.len {
		c := p.src[p.pos]
		if c == `"` {
			p.pos++
			return out.bytestr()
		}
		if c == `\\` {
			p.pos++
			if p.pos >= p.src.len {
				break
			}
			e := p.src[p.pos]
			match e {
				`"`, `\\`, `/` { out << e }
				`b` { out << `\b` }
				`f` { out << `\f` }
				`n` { out << `\n` }
				`r` { out << `\r` }
				`t` { out << `\t` }
				`u` {
					if p.pos + 4 >= p.src.len {
						return p.err('invalid escape')
					}
					mut code := u32(p.src[p.pos + 1..p.pos + 5].parse_uint(16, 32) or {
						return p.err('invalid escape')
					})
					p.pos += 4
					// Surrogate pair.
					if code >= 0xd800 && code < 0xdc00 && p.src[p.pos + 1..].starts_with('\\u') {
						low := u32(p.src[p.pos + 3..p.pos + 7].parse_uint(16, 32) or { 0 })
						if low >= 0xdc00 && low < 0xe000 {
							code = 0x10000 + ((code - 0xd800) << 10) + (low - 0xdc00)
							p.pos += 6
						}
					}
					out << utf32_to_str(code).bytes()
				}
				else { return p.err('invalid escape') }
			}
			p.pos++
			continue
		}
		out << c
		p.pos++
	}
	return p.err('EOF while parsing a string')
}

fn (mut p JsonParser) array() !json2.Any {
	p.pos++
	mut items := []json2.Any{}
	p.skip_ws()
	if p.pos < p.src.len && p.src[p.pos] == `]` {
		p.pos++
		return json2.Any(items)
	}
	for {
		p.skip_ws()
		items << p.value()!
		p.skip_ws()
		if p.pos >= p.src.len {
			return p.err('EOF while parsing a list')
		}
		if p.src[p.pos] == `,` {
			p.pos++
			continue
		}
		if p.src[p.pos] == `]` {
			p.pos++
			return json2.Any(items)
		}
		return p.err('expected `,` or `]`')
	}
	return p.err('unreachable')
}

fn (mut p JsonParser) object() !json2.Any {
	p.pos++
	mut obj := map[string]json2.Any{}
	p.skip_ws()
	if p.pos < p.src.len && p.src[p.pos] == `}` {
		p.pos++
		return json2.Any(obj)
	}
	for {
		p.skip_ws()
		if p.pos >= p.src.len || p.src[p.pos] != `"` {
			return p.err('key must be a string')
		}
		key := p.string_lit()!
		p.skip_ws()
		if p.pos >= p.src.len || p.src[p.pos] != `:` {
			return p.err('expected `:`')
		}
		p.pos++
		p.skip_ws()
		obj[key] = p.value()!
		p.skip_ws()
		if p.pos >= p.src.len {
			return p.err('EOF while parsing an object')
		}
		if p.src[p.pos] == `,` {
			p.pos++
			continue
		}
		if p.src[p.pos] == `}` {
			p.pos++
			return json2.Any(obj)
		}
		return p.err('expected `,` or `}`')
	}
	return p.err('unreachable')
}
