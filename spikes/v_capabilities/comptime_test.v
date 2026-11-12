// Comptime features the ECS designs (D1, D9, D10, D13) rely on. Each test
// pins the behaviour of the pinned V compiler, including known limits, so a
// re-pin that changes any of them fails here first.

@[attribute]
pub struct SparseSet {}

@[attribute]
pub struct Bundle {}

struct Pos {
	x f32
}

struct Vel {
	x f32
}

struct Name {
	s string
}

struct Holder {
	p &Pos
}

struct With[T] {}

struct Res[T] {
	value int
}

interface Filter {
	filter_kind() string
}

fn (w With[T]) filter_kind() string {
	return 'with'
}

interface Param {
	param_kind() string
}

fn (r Res[T]) param_kind() string {
	return 'res'
}

struct Moving {
	vel &Vel
	hp  ?&Pos
	w   With[Pos]
mut:
	pos &Pos
}

struct Sys {
	time Res[Pos] @[optional]
	n    int
}

@[SparseSet]
struct Marker {}

@[Bundle]
struct Mover {
	pos Pos
	vel Vel
}

struct Hooked {
mut:
	added int
}

fn (mut h Hooked) on_add() {
	h.added++
}

enum Kind {
	table
	sparse
}

fn type_name[T](_ &T) string {
	return T.name
}

fn test_field_is_mut() {
	mut seen := map[string]bool{}
	$for f in Moving.fields {
		seen[f.name] = f.is_mut
	}
	assert seen == {
		'vel': false
		'hp':  false
		'w':   false
		'pos': true
	}
}

fn test_field_is_option() {
	mut opt := []string{}
	$for f in Moving.fields {
		if f.is_option {
			opt << f.name
		}
	}
	assert opt == ['hp']
}

fn optional_type_name[T](_ ?&T) string {
	return T.name
}

fn optional_ptr[T](_ ?&T, p voidptr) ?&T {
	if p == unsafe { nil } {
		return none
	}
	return unsafe { &T(p) }
}

fn test_comptime_assigns_read_only_option_field() {
	// `hp ?&Pos` is read-only and its address cannot be taken
	// (compile_test.v), yet comptime field access may assign it, and the
	// type is inferred from the option value. Queries fill `?&T` this way.
	mut m := Moving{
		vel: unsafe { nil }
		pos: unsafe { nil }
	}
	p := Pos{3}
	mut names := []string{}
	$for f in Moving.fields {
		$if f.is_option {
			names << optional_type_name(m.$(f.name))
			m.$(f.name) = optional_ptr(m.$(f.name), voidptr(&p))
		}
	}
	assert names == ['Pos']
	hp := m.hp or { panic('hp was not filled') }
	assert hp.x == 3
	$for f in Moving.fields {
		$if f.is_option {
			m.$(f.name) = optional_ptr(m.$(f.name), unsafe { nil })
		}
	}
	assert m.hp == none
}

fn test_field_attrs() {
	mut attrs := map[string][]string{}
	$for f in Sys.fields {
		attrs[f.name] = f.attrs
	}
	assert attrs['time'] == ['optional']
	assert attrs['n'] == []string{}
}

fn test_struct_attribute_schemas() {
	mut sparse := false
	$for a in Marker.attributes {
		$if a is SparseSet {
			sparse = true
		}
	}
	assert sparse
	mut bundle := false
	$for a in Mover.attributes {
		$if a is Bundle {
			bundle = true
		}
	}
	assert bundle
	mut pos_bundle := false
	$for a in Pos.attributes {
		$if a is Bundle {
			pos_bundle = true
		}
	}
	assert !pos_bundle
}

fn test_methods_found_and_called() {
	mut h := Hooked{}
	mut found := false
	$for m in Hooked.methods {
		$if m.name == 'on_add' {
			h.$method()
			found = true
		}
	}
	assert found
	assert h.added == 1
}

fn test_isreftype() {
	assert !isreftype(Pos)
	assert !isreftype(Mover)
	assert !isreftype(Marker)
	assert isreftype(Name)
	assert isreftype(Holder)
	assert isreftype([]int)
}

fn test_typeof_idx() {
	a := typeof[Pos]().idx
	b := typeof[Vel]().idx
	assert a != b
	assert a == typeof[Pos]().idx
	// Not dense: registries must map it to dense component ids (D13).
	assert typeof[Pos]().name == 'Pos'
}

fn test_type_inferred_from_field_value() {
	p := Pos{}
	v := Vel{}
	m := Moving{
		vel: &v
		pos: &p
	}
	mut names := []string{}
	$for f in Moving.fields {
		$if f.typ is &Vel || f.typ is &Pos {
			names << type_name(m.$(f.name))
		}
	}
	assert names == ['Vel', 'Pos']
}

fn test_interface_match_on_generic_structs() {
	mut filters := []string{}
	$for f in Moving.fields {
		$if f.typ is Filter {
			filters << f.name
		}
	}
	assert filters == ['w']
	mut params := []string{}
	$for f in Sys.fields {
		$if f.typ is Param {
			params << f.name
		}
	}
	assert params == ['time']
}

fn test_method_call_on_field_value() {
	m := Moving{
		vel: &Vel{}
		pos: &Pos{}
	}
	mut kinds := []string{}
	$for f in Moving.fields {
		$if f.typ is Filter {
			kinds << m.$(f.name).filter_kind()
		}
	}
	assert kinds == ['with']
}

fn test_generic_base_type_does_not_match() {
	// Known limit: `$if f.typ is With` does not match `With[Pos]`. Classify
	// fields through an interface instead (test above).
	mut matched := false
	$for f in Moving.fields {
		$if f.typ is With {
			matched = true
		}
	}
	assert !matched
}

fn test_enum_values() {
	mut names := []string{}
	$for v in Kind.values {
		names << v.name
	}
	assert names == ['table', 'sparse']
}

fn test_flag_unset_by_default() {
	mut on := false
	$if volery_capability_probe ? {
		on = true
	}
	assert !on
}

fn name_of_ptr[B](_ &B) string {
	return B.name
}

fn infer_in_attribute_loop[T](c T) string {
	$for a in T.attributes {
		$if a is Bundle {
			return name_of_ptr(&c)
		}
	}
	return ''
}

fn test_inference_inside_attribute_loop_adds_a_pointer() {
	// Known bug: inside `$for a in T.attributes`, inferring a generic from
	// `&param` yields the pointer type. Pass type arguments explicitly there
	// (`f[T](&c)`); spike T6 hit this.
	assert infer_in_attribute_loop(Mover{}) == '&Mover'
	m := Mover{}
	assert name_of_ptr(&m) == 'Mover'
}

struct Twins {
	a Pos
	b Pos
}

fn count_same_type_pairs[B]() int {
	mut n := 0
	$for f in B.fields {
		$for g in B.fields {
			$if f.typ is g.typ {
				n++
			}
		}
	}
	return n
}

fn test_comparing_two_field_types_is_silently_false_in_generics() {
	// Known limit: `$if f.typ is g.typ` is "unknown type" in plain code and
	// silently never matches in generic code. Bundle duplicate checks run at
	// first use instead (spike T6).
	assert count_same_type_pairs[Twins]() == 0
}

@[attribute]
struct EcsMark {}

@[EcsMark]
struct PlainMarked {}

@[EcsMark]
struct GenericMarkedSchema[T] {
	v T
}

fn has_ecs_mark[T]() bool {
	$for a in T.attributes {
		$if a is EcsMark {
			return true
		}
	}
	return false
}

fn test_attributes_of_generic_struct_instances_are_not_visible() {
	// Known bug (Phase 2 T4b): `$for a in T.attributes` sees a struct
	// attribute on a plain struct but not on an instance of a generic
	// struct. Volery's `ResourceBundle[R]` builds its bundle info by hand.
	assert has_ecs_mark[PlainMarked]()
	assert !has_ecs_mark[GenericMarkedSchema[int]]()
}

@[heap]
struct ChainCounter {
mut:
	n int
}

fn (mut c ChainCounter) bump() &ChainCounter {
	c.n++
	return c
}

fn (mut c ChainCounter) bump_generic[T](_ T) &ChainCounter {
	c.n++
	return c
}

fn test_generic_mut_method_on_a_chained_result_runs_on_a_copy() {
	// Known bug (Phase 2 T11a): a generic method with a `mut` receiver,
	// called on the `&T` another method returned, gets a copy of the
	// receiver (C: `f(&((T[]){*g(a)})[0])`), so its change is lost. Plain
	// methods chain correctly. Volery's `App` is a handle over a shared
	// state, so a copy changes the same app.
	mut c := &ChainCounter{}
	c.bump().bump()
	assert c.n == 2
	c.bump().bump_generic(1)
	assert c.n == 3 // 4 if the generic call changed `c`
	c.bump_generic(1).bump()
	assert c.n == 5
}
