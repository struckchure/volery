module reflect

import volery.pkg.math

// Typed ⇄ `Value` conversion, generated at compile time (Bevy's reflect
// serialiser and deserialiser). Shapes follow Bevy's RON:
// - structs: `(a: 1, b: 2)` (no name);
// - V enums: the variant name (`Variant`);
// - sum types (Bevy's enums with data) implement `to_ron` / `from_ron`
//   themselves: comptime iteration over sum-type variants miscompiles on
//   the pinned V;
// - `?T`: `None` / `Some(x)`;
// - arrays: `[…]`; maps: `{key: value}`;
// - glam vectors and quaternions: tuples `(x, y, z)`;
// - a type with `fn (t T) to_ron() Value` and
//   `fn (mut t T) from_ron(v Value) !` uses them instead.

// to_value converts `v` to a `Value`.
pub fn to_value[T](v &T) Value {
	$for m in T.methods {
		$if m.name == 'to_ron' {
			return v.to_ron()
		}
	}
	$if T is bool {
		return boolean(*v)
	} $else $if T is f32 {
		return number_f32(float32_text(*v))
	} $else $if T is f64 {
		return number(float_text(*v))
	} $else $if T is $int {
		return number((*v).str())
	} $else $if T is string {
		return str_value(*v)
	} $else $if T is math.Vec2 {
		return tuple_value('', [number_f32(float32_text(v.x)), number_f32(float32_text(v.y))])
	} $else $if T is math.Vec3 {
		return tuple_value('', [number_f32(float32_text(v.x)), number_f32(float32_text(v.y)),
			number_f32(float32_text(v.z))])
	} $else $if T is math.Vec4 {
		return tuple_value('', [number_f32(float32_text(v.x)), number_f32(float32_text(v.y)),
			number_f32(float32_text(v.z)), number_f32(float32_text(v.w))])
	} $else $if T is math.Quat {
		return tuple_value('', [number_f32(float32_text(v.x)), number_f32(float32_text(v.y)),
			number_f32(float32_text(v.z)), number_f32(float32_text(v.w))])
	} $else $if T is $enum {
		return ident(enum_name(*v))
	} $else $if T is $array {
		mut items := []Value{cap: v.len}
		for i in 0 .. v.len {
			items << to_value(&(*v)[i])
		}
		return list_value(items)
	} $else $if T is $map {
		mut entries := []Entry{}
		for k, val in *v {
			entries << Entry{to_value(&k), to_value(&val)}
		}
		return map_value(entries)
	} $else $if T is $struct {
		mut fields := []Field{}
		$for f in T.fields {
			mut ignored := false
			$for a in f.attributes {
				$if a is ReflectIgnore {
					ignored = true
				}
			}
			if !ignored {
				fields << Field{f.name, field_value(v.$(f.name))}
			}
		}
		if fields.len == 0 {
			return unit()
		}
		return struct_value('', fields)
	}
	return unit()
}

// field_value converts one field, handling options.
fn field_value[F](f F) Value {
	$if F is $option {
		if x := f {
			return tuple_value('Some', [to_value(&x)])
		}
		return ident('None')
	} $else {
		return to_value(&f)
	}
}

fn enum_name[T](v T) string {
	$for e in T.values {
		if int(v) == int(e.value) {
			return e.name
		}
	}
	return '${v}'
}

// from_value builds a `T` from a `Value`, starting from `T`'s zero value
// (so fields missing from the value keep their defaults, as Bevy's
// `ReflectDefault` fallback does).
pub fn from_value[T](v Value) !T {
	$if T is $struct {
		mut out := T{}
		apply_value(mut out, v)!
		return out
	} $else {
		mut out := unsafe { T{} }
		apply_value(mut out, v)!
		return out
	}
}

// apply_value writes `v` into `t`. Unknown struct fields are errors with
// Bevy's message; missing fields are left as they are.
pub fn apply_value[T](mut t T, v Value) ! {
	$for m in T.methods {
		$if m.name == 'from_ron' {
			t.from_ron(v)!
			return
		}
	}
	$if T is bool {
		if v.kind != .boolean {
			return error('expected bool, found ${v.kind}')
		}
		t = v.b
	} $else $if T is f32 {
		t = f32(v.as_f64()!)
	} $else $if T is f64 {
		t = v.as_f64()!
	} $else $if T is u64 {
		if v.kind != .number {
			return error('expected u64, found ${v.kind}')
		}
		t = v.text.u64()
	} $else $if T is $int {
		t = T(v.as_i64()!)
	} $else $if T is string {
		if v.kind != .str {
			return error('expected a string, found ${v.kind}')
		}
		t = v.text
	} $else $if T is math.Vec2 {
		xs := float_items(v, 2)!
		t = math.Vec2{f32(xs[0]), f32(xs[1])}
	} $else $if T is math.Vec3 {
		xs := float_items(v, 3)!
		t = math.Vec3{f32(xs[0]), f32(xs[1]), f32(xs[2])}
	} $else $if T is math.Vec4 {
		xs := float_items(v, 4)!
		t = math.Vec4{f32(xs[0]), f32(xs[1]), f32(xs[2]), f32(xs[3])}
	} $else $if T is math.Quat {
		xs := float_items(v, 4)!
		t = math.quat_from_xyzw(f32(xs[0]), f32(xs[1]), f32(xs[2]), f32(xs[3]))
	} $else $if T is $enum {
		// A bare identifier in RON, a string in JSON (the remote protocol).
		name := if v.kind in [.ident, .str] { v.text } else { v.name }
		$for e in T.values {
			if e.name == name {
				t = e.value
				return
			}
		}
		return error('unknown variant `${name}` of ${T.name}')
	} $else $if T is $array {
		if v.kind != .list && v.kind != .tuple {
			return error('expected a list, found ${v.kind}')
		}
		apply_list(mut t, v.items)!
	} $else $if T is $map {
		if v.kind != .map {
			return error('expected a map, found ${v.kind}')
		}
		apply_map(mut t, v.entries)!
	} $else $if T is $struct {
		// `()` in RON; `null` in JSON reaches here as `None`.
		if v.kind == .unit || (v.kind == .ident && v.text == 'None') {
			return
		}
		if v.kind == .tuple {
			// A newtype written as `(x)`: the first field.
			mut i := 0
			$for f in T.fields {
				if i < v.items.len {
					apply_field(mut t.$(f.name), v.items[i])!
				}
				i++
			}
			return
		}
		if v.kind != .struct_ {
			return error('expected a struct, found ${v.kind}')
		}
		for fv in v.fields {
			mut found := false
			$for f in T.fields {
				if f.name == fv.name {
					found = true
					apply_field(mut t.$(f.name), fv.value)!
				}
			}
			if !found {
				mut names := []string{}
				$for f in T.fields {
					names << '`${f.name}`'
				}
				return error('unknown field `${fv.name}`, expected one of ${names.join(', ')}')
			}
		}
	}
}

fn apply_field[F](mut f F, v Value) ! {
	$if F is $option {
		if v.kind == .ident && v.text == 'None' {
			f = none
			return
		}
		inner_v := if v.kind == .tuple && v.name == 'Some' && v.items.len == 1 {
			v.items[0]
		} else {
			v
		}
		$if F is ?int {
			f = int(inner_v.as_i64()!)
		} $else $if F is ?i64 {
			f = inner_v.as_i64()!
		} $else $if F is ?u32 {
			f = u32(inner_v.as_i64()!)
		} $else $if F is ?f32 {
			f = f32(inner_v.as_f64()!)
		} $else $if F is ?f64 {
			f = inner_v.as_f64()!
		} $else $if F is ?string {
			f = inner_v.text
		} $else $if F is ?bool {
			f = inner_v.b
		} $else {
			return error('reflect: unsupported option field type ${F.name}')
		}
	} $else {
		apply_value(mut f, v)!
	}
}

fn apply_list[T](mut t []T, items []Value) ! {
	mut out := []T{cap: items.len}
	for it in items {
		out << from_value[T](it)!
	}
	t = out
}

fn apply_map[K, V](mut t map[K]V, entries []Entry) ! {
	mut out := map[K]V{}
	for e in entries {
		k := from_value[K](e.key)!
		out[k] = from_value[V](e.value)!
	}
	t = out
}

fn float_items(v Value, n int) ![]f64 {
	items := if v.kind == .tuple || v.kind == .list {
		v.items
	} else if v.kind == .struct_ {
		v.fields.map(it.value)
	} else {
		return error('expected a ${n}-tuple, found ${v.kind}')
	}
	if items.len != n {
		return error('expected ${n} items, found ${items.len}')
	}
	return items.map(it.as_f64()!)
}
