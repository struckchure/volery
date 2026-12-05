// Module reflect is Bevy's `bevy_reflect`: a type registry built from V's
// compile-time reflection, field access by name and path, dynamic values
// (`Value`, the RON data model) and RON serialisation compatible with
// Bevy's scene and `.meta` files.
//
// Registration is generic only at the edge: `register[T]` stores a type's
// info and a few function pointers (default value, to and from `Value`);
// everything else works on `(voidptr, &TypeRegistration)` (D13).
module reflect

import sync

// TypePath overrides a type's path, the name scene files and BRP use
// (Bevy's `TypePath`): `@[volery.reflect.TypePath('my_game::Player')]`.
// Without it the path is derived from the V name
// (`transform::Transform`, as V names it `transform.Transform`).
@[attribute]
pub struct TypePath {
pub:
	path string
}

// ReflectIgnore leaves a field out of reflection and serialisation:
// `@[volery.reflect.ReflectIgnore]` (Bevy's `#[reflect(ignore)]`).
@[attribute]
pub struct ReflectIgnore {}

// Kind is a type's reflection kind (Bevy's `TypeInfo` variants).
pub enum Kind {
	struct_
	enum_
	sum_type
	list
	array
	map
	option
	opaque // primitives, strings and types with their own `to_ron`
}

// FieldInfo describes one struct field.
pub struct FieldInfo {
pub:
	name      string
	offset    int
	size      int
	type_idx  int
	type_name string
	// docs is the field's doc comment (`-d volery_reflect_docs`).
	docs string
}

// TypeInfo describes a registered type.
pub struct TypeInfo {
pub:
	type_idx   int
	name       string // V's name
	type_path  string // Bevy-compatible path
	short_path string
	kind       Kind
	size       int
	fields     []FieldInfo
	variants   []string // enum variants or sum-type variant names
	// docs and variant_docs (parallel to `variants`) are the doc comments
	// (`-d volery_reflect_docs`; Bevy's `documentation` feature).
	docs         string
	variant_docs []string
}

// field_index returns the index of field `name`.
pub fn (t &TypeInfo) field_index(name string) ?int {
	for i, f in t.fields {
		if f.name == name {
			return i
		}
	}
	return none
}

// TypeRegistration is a registered type: its info and its type-erased
// functions (Bevy's `TypeRegistration` with `ReflectDefault`,
// `ReflectSerialize`, `ReflectDeserialize`).
@[heap]
pub struct TypeRegistration {
pub:
	info TypeInfo
pub mut:
	// default_fn allocates the type's zero value (with field defaults).
	default_fn fn () voidptr @[required]
	// to_value_fn converts a value at the pointer to a `Value`.
	to_value_fn fn (p voidptr) Value @[required]
	// apply_fn applies a `Value` onto the value at the pointer (missing
	// fields keep their values, unknown fields are errors).
	apply_fn fn (p voidptr, v Value) ! @[required]
	// data holds type data tables keyed by `typeof[D]().idx` (Bevy's
	// `TypeData`, e.g. the ECS's component functions).
	data map[int]voidptr
}

// TypeRegistry holds registered types (Bevy's `TypeRegistry`).
@[heap]
pub struct TypeRegistry {
mut:
	mu        &sync.RwMutex = sync.new_rwmutex()
	by_idx    map[int]&TypeRegistration
	by_path   map[string]int
	by_short  map[string]int
	ambiguous map[string]bool
}

// TypeRegistry.new returns a registry with the primitives registered, as
// Bevy's `TypeRegistry::new()`.
pub fn TypeRegistry.new() &TypeRegistry {
	mut r := &TypeRegistry{}
	r.register[bool]()
	r.register[i8]()
	r.register[i16]()
	r.register[int]()
	r.register[i64]()
	r.register[u8]()
	r.register[u16]()
	r.register[u32]()
	r.register[u64]()
	r.register[f32]()
	r.register[f64]()
	r.register[string]()
	return r
}

// short_path_of returns the last segment of a type path, keeping generic
// arguments (`Handle<Image>` style).
pub fn short_path_of(path string) string {
	// Every path segment loses its module prefix, generic arguments too
	// (Bevy's `ShortName`: `asset::Id<image::Image>` is `Id<Image>`).
	mut out := []u8{}
	mut seg_start := 0
	for i := 0; i <= path.len; i++ {
		if i == path.len || path[i] in [`<`, `>`, `,`, ` `] {
			out << path[seg_start..i].all_after_last('::').bytes()
			if i < path.len {
				out << path[i]
			}
			seg_start = i + 1
		}
	}
	return out.bytestr()
}

// register registers `T` (and nothing more: field types register when
// they are first serialised). Registering twice keeps the first.
pub fn (mut r TypeRegistry) register[T]() &TypeRegistration {
	idx := typeof[T]().idx
	r.mu.rlock()
	if reg := r.by_idx[idx] {
		r.mu.runlock()
		return reg
	}
	r.mu.runlock()
	reg := new_registration[T]()
	r.add(reg)
	return reg
}

// add inserts a prepared registration.
pub fn (mut r TypeRegistry) add(reg &TypeRegistration) {
	r.mu.lock()
	defer {
		r.mu.unlock()
	}
	if reg.info.type_idx in r.by_idx {
		return
	}
	r.by_idx[reg.info.type_idx] = reg
	r.by_path[reg.info.type_path] = reg.info.type_idx
	short := reg.info.short_path
	if short in r.ambiguous {
		return
	}
	if other := r.by_short[short] {
		if other != reg.info.type_idx {
			r.by_short.delete(short)
			r.ambiguous[short] = true
		}
	} else {
		r.by_short[short] = reg.info.type_idx
	}
}

// get returns the registration of `T`.
pub fn (r &TypeRegistry) get[T]() ?&TypeRegistration {
	return r.get_by_idx(typeof[T]().idx)
}

// get_by_idx returns the registration of a type index.
pub fn (r &TypeRegistry) get_by_idx(idx int) ?&TypeRegistration {
	mut m := r.mu
	m.rlock()
	defer {
		m.runlock()
	}
	return r.by_idx[idx] or { return none }
}

// get_with_type_path returns the registration of a full type path.
pub fn (r &TypeRegistry) get_with_type_path(path string) ?&TypeRegistration {
	mut m := r.mu
	m.rlock()
	idx := r.by_path[path] or {
		m.runlock()
		return none
	}
	m.runlock()
	return r.get_by_idx(idx)
}

// get_with_short_type_path returns the registration of a short path, if it
// is not ambiguous.
pub fn (r &TypeRegistry) get_with_short_type_path(short string) ?&TypeRegistration {
	mut m := r.mu
	m.rlock()
	idx := r.by_short[short] or {
		m.runlock()
		return none
	}
	m.runlock()
	return r.get_by_idx(idx)
}

// get_by_path tries the full path first, then the short path (Bevy's
// deserialiser order).
pub fn (r &TypeRegistry) get_by_path(path string) ?&TypeRegistration {
	if reg := r.get_with_type_path(path) {
		return reg
	}
	return r.get_with_short_type_path(path)
}

// is_ambiguous reports whether a short path names several types.
pub fn (r &TypeRegistry) is_ambiguous(short string) bool {
	return short in r.ambiguous
}

// len returns the number of registrations.
pub fn (r &TypeRegistry) len() int {
	return r.by_idx.len
}

// iter returns every registration.
pub fn (r &TypeRegistry) iter() []&TypeRegistration {
	mut m := r.mu
	m.rlock()
	defer {
		m.runlock()
	}
	return r.by_idx.values()
}

// insert_data attaches type data `D` to registration `reg`.
pub fn insert_data[D](mut reg TypeRegistration, d &D) {
	reg.data[typeof[D]().idx] = voidptr(d)
}

// data returns type data `D` of a registration.
pub fn data[D](reg &TypeRegistration) ?&D {
	p := reg.data[typeof[D]().idx] or { return none }
	return unsafe { &D(p) }
}

// type_path returns `T`'s path: its `TypePath` attribute, the V name for
// primitives, or `module::Name` derived from V's name.
pub fn type_path[T]() string {
	$for a in T.attributes {
		// Matched by type and by name: `@[volery.reflect.TypePath('…')]`
		// parses as two attributes, `volery.reflect` and `TypePath` (whose
		// argument is the path); `@[reflect.TypePath('…')]` as one.
		$if a is TypePath {
			return a.path
		} $else $if a.name == 'TypePath' {
			return a.arg
		} $else $if a.name == 'reflect.TypePath' {
			return a.arg
		}
	}
	$if T is bool {
		return 'bool'
	} $else $if T is i8 {
		return 'i8'
	} $else $if T is i16 {
		return 'i16'
	} $else $if T is int {
		return 'i32'
	} $else $if T is i32 {
		return 'i32'
	} $else $if T is i64 {
		return 'i64'
	} $else $if T is u8 {
		return 'u8'
	} $else $if T is u16 {
		return 'u16'
	} $else $if T is u32 {
		return 'u32'
	} $else $if T is u64 {
		return 'u64'
	} $else $if T is f32 {
		return 'f32'
	} $else $if T is f64 {
		return 'f64'
	} $else $if T is string {
		return 'string'
	}
	return v_name_to_path(T.name)
}

// v_name_to_path turns `transform.Transform[foo.Bar]` into
// `transform::Transform<foo::Bar>`. V names an engine type
// `volery.pkg.app.AppExit` in some builds and `app.AppExit` in others
// (inside the module's own tests), so the `volery.pkg.` prefix is dropped
// and an engine type has one path everywhere (`app::AppExit`).
pub fn v_name_to_path(name string) string {
	return name.replace('volery.pkg.', '').replace('.', '::').replace('[', '<').replace(']',
		'>')
}

fn new_registration[T]() &TypeRegistration {
	tp := type_path[T]()
	return &TypeRegistration{
		info:        type_info[T](tp)
		default_fn:  fn [T]() voidptr {
			$if T is $struct {
				mut p := &T{}
				return voidptr(p)
			} $else {
				mut p := &T(unsafe { vcalloc(sizeof(T)) })
				return voidptr(p)
			}
		}
		to_value_fn: fn [T](p voidptr) Value {
			return to_value[T](unsafe { &T(p) })
		}
		apply_fn:    fn [T](p voidptr, v Value) ! {
			mut t := unsafe { &T(p) }
			apply_value[T](mut t, v)!
		}
	}
}

fn type_info[T](tp string) TypeInfo {
	mut fields := []FieldInfo{}
	mut variants := []string{}
	mut kind := Kind.opaque
	$if T is $struct {
		kind = .struct_
		$if T is $array || T is $map {
		} $else {
			tmp := T{}
			$for f in T.fields {
				mut ignored := false
				$for a in f.attributes {
					$if a is ReflectIgnore {
						ignored = true
					}
				}
				if !ignored {
					fields << FieldInfo{
						name:      f.name
						offset:    int(u64(voidptr(&tmp.$(f.name))) - u64(voidptr(&tmp)))
						size:      int(sizeof(tmp.$(f.name)))
						type_idx:  typeof(tmp.$(f.name)).idx
						type_name: typeof(tmp.$(f.name)).name
					}
				}
			}
		}
	} $else $if T is $enum {
		kind = .enum_
		$for v in T.values {
			variants << v.name
		}
	} $else $if T is $sumtype {
		kind = .sum_type
	} $else $if T is $array {
		kind = .list
	} $else $if T is $map {
		kind = .map
	} $else $if T is $option {
		kind = .option
	}
	mut docs := ''
	mut variant_docs := []string{len: variants.len}
	if d := docs_of(tp) {
		docs = d.docs
		for i, mut f in fields {
			fields[i] = FieldInfo{
				...f
				docs: d.fields[f.name] or { '' }
			}
		}
		for i, v in variants {
			variant_docs[i] = d.variants[v] or { '' }
		}
	}
	return TypeInfo{
		type_idx:     typeof[T]().idx
		name:         T.name
		type_path:    tp
		short_path:   short_path_of(tp)
		kind:         kind
		size:         int(sizeof(T))
		fields:       fields
		variants:     variants
		docs:         docs
		variant_docs: variant_docs
	}
}
