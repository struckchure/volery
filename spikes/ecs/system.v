// Systems as structs (D1, spec §3.7 Q3). A system is any struct with a
// `run() !` method. Its fields are classified once, when it is added:
//
// - a field whose type implements `SystemParam` is a param, fetched before
//   every run (params must sit in the `mut:` section, because fetching
//   writes them);
// - a struct field that is not a param is searched for params recursively,
//   so a struct of params is a param group; one without params is local
//   state;
// - every other field is local state, initialised from its default.
module ecs

// FieldInfo tells a param about the field that holds it.
pub struct FieldInfo {
pub:
	name     string
	write    bool // the field is in the `mut:` section
	optional bool // the field has `@[optional]`
}

// ParamAccess records the access of one param, for conflict checks.
pub struct ParamAccess {
pub:
	name   string
	access Access
	query  bool // a query: its `with`/`without` sets can prove disjointness
}

// SystemMeta is what the scheduler knows about a system.
pub struct SystemMeta {
pub mut:
	name      string
	params    []ParamAccess
	exclusive bool // writes the whole world
	reads_all bool // reads the whole world
}

// SystemParam is implemented by every param type.
pub interface SystemParam {
mut:
	init_param(mut w World, mut meta SystemMeta, field FieldInfo) !
	fetch_param(mut w World, field FieldInfo) !
}

// Skipped is returned by a param that cannot be fetched this run (for
// example `Single` with no match). The system does not run; this is not a
// failure (D8).
pub struct Skipped {
	Error
pub:
	param  string
	reason string
}

// msg describes why the run was skipped.
pub fn (s Skipped) msg() string {
	return 'skipped: param `${s.param}`: ${s.reason}'
}

// EcsError is a system or param failure (D8).
pub struct EcsError {
	Error
pub:
	message string
}

// msg returns the error message.
pub fn (e EcsError) msg() string {
	return e.message
}

fn field_info(name string, write bool, attrs []string) FieldInfo {
	return FieldInfo{
		name:     name
		write:    write
		optional: 'optional' in attrs
	}
}

// init_params classifies the fields of a system (or param group) `S`.
fn init_params[S](mut s S, mut w World, mut meta SystemMeta, prefix string) ! {
	$for f in S.fields {
		info := field_info(prefix + f.name, f.is_mut, f.attrs)
		$if f.typ is SystemParam {
			s.$(f.name).init_param(mut w, mut meta, info)!
		} $else $if f.typ is $struct {
			init_params(mut s.$(f.name), mut w, mut meta, info.name + '.')!
		}
	}
}

// fetch_params fetches every param of `S` before a run.
fn fetch_params[S](mut s S, mut w World, prefix string) ! {
	$for f in S.fields {
		info := field_info(prefix + f.name, f.is_mut, f.attrs)
		$if f.typ is SystemParam {
			s.$(f.name).fetch_param(mut w, info)!
		} $else $if f.typ is $struct {
			fetch_params(mut s.$(f.name), mut w, info.name + '.')!
		}
	}
}

// conflicts returns the components two params both touch with at least one
// writing, unless their filters prove they never see the same entity.
fn conflicts(a ParamAccess, b ParamAccess) []ComponentId {
	mut out := []ComponentId{}
	for id in a.access.writes {
		if id in b.access.reads || id in b.access.writes {
			out << id
		}
	}
	for id in b.access.writes {
		if id in a.access.reads && id !in out {
			out << id
		}
	}
	if out.len > 0 && a.query && b.query {
		for id in a.access.with {
			if id in b.access.without {
				return []
			}
		}
		for id in b.access.with {
			if id in a.access.without {
				return []
			}
		}
	}
	return out
}

// check_conflicts rejects a system whose params conflict with each other
// (Bevy's B0001) or that mixes exclusive world access with other params.
fn (meta &SystemMeta) check_conflicts(w &World) ! {
	if meta.exclusive && meta.params.len > 1 {
		return EcsError{
			message: '${meta.name}: an exclusive system (mutable `WorldAccess`) cannot have other params'
		}
	}
	for i, a in meta.params {
		for b in meta.params[i + 1..] {
			ids := conflicts(a, b)
			if ids.len > 0 {
				names := ids.map(w.registry.infos[it].name).join(', ')
				return EcsError{
					message: '${meta.name}: params `${a.name}` and `${b.name}` conflict on ${names}; add a `Without` filter to one of them'
				}
			}
		}
	}
}
