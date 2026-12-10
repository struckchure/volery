module ecs

// Systems as structs (D1). A system is a struct with a `run() !` method.
// Its fields are classified once, when it is initialised:
//
// - a field whose type implements `SystemParam` is a param, fetched before
//   every run (comptime field access may write any field, so params can sit
//   in any section; the section matters for `ecs.WorldAccess`);
// - a struct field that is not a param is searched for params recursively,
//   so a struct of params is a param group (Bevy's `#[derive(SystemParam)]`);
// - every other field is local state (Bevy's `Local`). A local whose type
//   has a method `from_world(mut w World)` is initialised with it (Bevy's
//   `FromWorld`).

// FieldInfo tells a param about the field that holds it.
pub struct FieldInfo {
pub:
	name     string
	write    bool // the field is in the `mut:` section
	optional bool // the field has `@[optional]`
}

// SystemMeta is what the scheduler knows about a system: its name, access
// and change ticks.
pub struct SystemMeta {
pub mut:
	name     string
	access   SystemAccess
	world_id WorldId
	last_run u32
	this_run u32
	// has_deferred is set by params that queue work for later (`Commands`).
	has_deferred bool
	// queues are the command queues of the system's `Commands` params.
	queues []&CommandQueue
	// buffers are the system's `Deferred` params.
	buffers []SystemBuffer
	// main_thread makes the multi-threaded executor run the system on the
	// thread that runs the schedule (Bevy's `NonSend` params).
	main_thread bool
	// ambiguous_with_all hides the system from ambiguity reports.
	ambiguous_with_all bool
}

// SystemParam is implemented by every param type, which has
// `init_param(mut w World, mut meta SystemMeta, field FieldInfo) !` and
// `fetch_param(mut w World, meta &SystemMeta, field FieldInfo) !`.
// The interface is a marker: code tests `$if T is SystemParam` and calls the
// methods on the concrete type. It declares only `system_param`, which nothing
// calls, because the compiler checks every used generic method whose name
// an interface declares by scanning all used functions per specialization
// (see QueryTerm).
pub interface SystemParam {
	system_param()
}

fn field_info(name string, write bool, attrs []string) FieldInfo {
	return FieldInfo{
		name:     name
		write:    write
		optional: 'optional' in attrs
	}
}

// init_params classifies the fields of a param group `S` (or of a system
// held by a pipe, condition or `SystemState`). `system_init` does the same
// for a boxed system's own fields.
fn init_params[S](mut s S, mut w World, mut meta SystemMeta, prefix string) ! {
	$for f in S.fields {
		info := field_info(prefix + f.name, f.is_mut, f.attrs)
		$if f.typ is SystemParam {
			s.$(f.name).init_param(mut w, mut meta, info)!
		} $else $if f.typ is $struct {
			init_params(mut s.$(f.name), mut w, mut meta, info.name + '.')!
			init_local(mut s.$(f.name), mut w)
		}
	}
}

// init_group is what `init_params` does with a struct field that is not a
// param. `system_init` calls it because the pinned V loses a `$for`
// variable after a call to another generic function that has a `$for`, so
// it cannot make the two calls itself.
fn init_group[G](mut g G, mut w World, mut meta SystemMeta, prefix string) ! {
	init_params(mut g, mut w, mut meta, prefix)!
	init_local(mut g, mut w)
}

// init_local runs `from_world` on a local of type `L` when it has one.
fn init_local[L](mut l L, mut w World) {
	$for m in L.methods {
		$if m.name == 'from_world' {
			l.from_world(mut w)
		}
	}
}

// fetch_params fetches every param of `S` before a run (`system_run` does
// the same for a boxed system's own fields).
fn fetch_params[S](mut s S, mut w World, meta &SystemMeta, prefix string) ! {
	$for f in S.fields {
		$if f.typ is SystemParam {
			info := field_info(prefix + f.name, f.is_mut, f.attrs)
			s.$(f.name).fetch_param(mut w, meta, info)!
		} $else $if f.typ is $struct {
			fetch_params(mut s.$(f.name), mut w, meta, prefix + f.name + '.')!
		}
	}
}

// add_param_access adds a param's filtered access to the system, failing
// with Bevy's B0001 message (B0002 for resources) when it conflicts with a
// param declared before it.
fn (mut meta SystemMeta) add_param_access(w &World, f FilteredAccess, param string, field string, resource bool) ! {
	meta.access.require_shared_access(param, meta.name)!
	conflicts := meta.access.get_conflicts_single(&f)
	if !conflicts.is_empty() {
		names := if conflicts.all {
			'all components'
		} else {
			conflicts.ids.map(w.components.info(it).name).join(', ')
		}
		if resource {
			return EcsError{
				message: 'error[B0002]: ${param} (field `${field}`) in system ${meta.name} conflicts with a previous access to ${names}. Consider removing the duplicate access. See: https://bevy.org/learn/errors/b0002'
			}
		}
		return EcsError{
			message: 'error[B0001]: ${param} (field `${field}`) in system ${meta.name} accesses component(s) ${names} in a way that conflicts with a previous system parameter. Consider using `Without<T>` to create disjoint Queries. See: https://bevy.org/learn/errors/b0001'
		}
	}
	meta.access.ensure_filtered_access(f)
}

// Skipped is returned when a param cannot be fetched this run (`Single`
// with no match, an empty `Populated`). The system does not run; this is
// not a failure (D8, Bevy's skipped `SystemParamValidationError`).
pub struct Skipped {
	Error
pub:
	param   string
	field   string
	message string
}

// msg is Bevy's message.
pub fn (s Skipped) msg() string {
	return 'Parameter `${s.param}${field_suffix(s.field)}` failed validation: ${s.message}'
}

// ParamValidationError is returned when a param is invalid this run (a
// missing resource). The system does not run, and the error goes to the
// error handler (Bevy's non-skipped `SystemParamValidationError`).
pub struct ParamValidationError {
	Error
pub:
	param   string
	field   string
	message string
}

// msg is Bevy's message.
pub fn (e ParamValidationError) msg() string {
	return 'Parameter `${e.param}${field_suffix(e.field)}` failed validation: ${e.message}'
}

fn field_suffix(field string) string {
	return if field == '' { '' } else { '::${field}' }
}

// SystemBuffer is a `Deferred` param: its apply function and the param.
pub struct SystemBuffer {
	apply_fn fn (data voidptr, mut w World) @[required]
	data     voidptr
}

// apply applies the buffer to `w`.
pub fn (b SystemBuffer) apply(mut w World) {
	b.apply_fn(b.data, mut w)
}
