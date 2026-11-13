module reflect

// Path access (Bevy's `GetPath` / `ParsedPath`): `a.b`, `#0` (field by
// index), `.0` (tuple item), `[2]` (list item). Paths are the strings BRP
// uses in `world.mutate_components`.

// Access is one step of a path.
pub struct Access {
pub:
	field string
	index int = -1
	kind  AccessKind
}

// AccessKind says how an `Access` selects.
pub enum AccessKind {
	field       // `.name`
	field_index // `#n`
	tuple_index // `.n`
	list_index  // `[n]`
}

// ParsedPath is a parsed path, reusable (Bevy's `ParsedPath`).
pub struct ParsedPath {
pub:
	accesses []Access
}

// parse_path parses a path.
pub fn parse_path(path string) !ParsedPath {
	mut out := []Access{}
	mut i := 0
	for i < path.len {
		c := path[i]
		if c == `.` || (i == 0 && (c.is_letter() || c == `_` || c.is_digit())) {
			if c == `.` {
				i++
			}
			start := i
			for i < path.len && (path[i].is_alnum() || path[i] == `_`) {
				i++
			}
			name := path[start..i]
			if name == '' {
				return error('empty path segment at ${start}')
			}
			if name[0].is_digit() {
				out << Access{
					index: name.int()
					kind:  .tuple_index
				}
			} else {
				out << Access{
					field: name
					kind:  .field
				}
			}
		} else if c == `#` {
			i++
			start := i
			for i < path.len && path[i].is_digit() {
				i++
			}
			out << Access{
				index: path[start..i].int()
				kind:  .field_index
			}
		} else if c == `[` {
			close := path.index_after(']', i) or { return error('missing `]` in `${path}`') }
			out << Access{
				index: path[i + 1..close].int()
				kind:  .list_index
			}
			i = close + 1
		} else {
			return error('unexpected `${c.ascii_str()}` in path `${path}`')
		}
	}
	return ParsedPath{out}
}

fn step(v Value, a Access) !Value {
	return match a.kind {
		.field {
			v.field(a.field) or { return error('no field `${a.field}`') }
		}
		.field_index {
			if a.index >= v.fields.len {
				return error('no field #${a.index}')
			}
			v.fields[a.index].value
		}
		.tuple_index, .list_index {
			if a.index >= v.items.len {
				return error('index ${a.index} out of range')
			}
			v.items[a.index]
		}
	}
}

// path_get returns the value at `path` inside `v`.
pub fn (v &Value) path_get(path ParsedPath) !Value {
	mut cur := *v
	for a in path.accesses {
		cur = step(cur, a)!
	}
	return cur
}

fn path_set_at(mut v Value, accesses []Access, x Value) ! {
	if accesses.len == 0 {
		v = x
		return
	}
	a := accesses[0]
	match a.kind {
		.field {
			for mut f in v.fields {
				if f.name == a.field {
					path_set_at(mut f.value, accesses[1..], x)!
					return
				}
			}
			return error('no field `${a.field}`')
		}
		.field_index {
			if a.index >= v.fields.len {
				return error('no field #${a.index}')
			}
			path_set_at(mut v.fields[a.index].value, accesses[1..], x)!
		}
		.tuple_index, .list_index {
			if a.index >= v.items.len {
				return error('index ${a.index} out of range')
			}
			path_set_at(mut v.items[a.index], accesses[1..], x)!
		}
	}
}

// path_set sets the value at `path` inside `v`.
pub fn (mut v Value) path_set(path ParsedPath, x Value) ! {
	path_set_at(mut v, path.accesses, x)!
}

// get_path returns the field at `path` of `v` as type `F`.
pub fn get_path[T, F](v &T, path string) !F {
	p := parse_path(path)!
	whole := to_value(v)
	return from_value[F](whole.path_get(p)!)!
}

// set_path sets the field at `path` of `v` to `x`.
pub fn set_path[T, F](mut v T, path string, x F) ! {
	p := parse_path(path)!
	mut whole := to_value(v)
	whole.path_set(p, to_value(&x))!
	apply_value(mut v, whole)!
}

// get_path_value returns the value at `path` of the value at `ptr`, whose
// registration is `reg` (the type-erased form, for BRP and scenes).
pub fn get_path_value(reg &TypeRegistration, ptr voidptr, path string) !Value {
	p := parse_path(path)!
	whole := reg.to_value_fn(ptr)
	return whole.path_get(p)!
}

// set_path_value sets the value at `path` of the value at `ptr`.
pub fn set_path_value(reg &TypeRegistration, ptr voidptr, path string, x Value) ! {
	p := parse_path(path)!
	mut whole := reg.to_value_fn(ptr)
	whole.path_set(p, x)!
	reg.apply_fn(ptr, whole)!
}

// partial_eq compares two values of a type through reflection (Bevy's
// `reflect_partial_eq`).
pub fn partial_eq[T](a &T, b &T) bool {
	return to_value(a).to_ron() == to_value(b).to_ron()
}
