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
