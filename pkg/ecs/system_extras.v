module ecs

// Piped systems, system inputs, one-shot systems, `Deferred` buffers and
// custom commands (Bevy's `system/combinator.rs`, `system/input.rs`,
// `system/system_registry.rs`, `system/system_param.rs` `Deferred`,
// `system/commands/command.rs`).

// In is a system's input (Bevy's `In<T>`): a field of this type receives the
// output of the system piped into it, or the value given to
// `run_system_with`.
pub struct In[T] {
pub mut:
	value T
}

// PipeInput is implemented by `In[T]`, which has `set_input(p voidptr)`;
// the input is passed as a pointer. It is a marker, like SystemParam: only
// `pipe_input`, which nothing calls, is declared.
pub interface PipeInput {
	pipe_input()
}

// pipe_input marks `In` as PipeInput; it is never called.
pub fn (_ In[T]) pipe_input() {}

// set_input copies the value `p` points at into the input.
pub fn (mut i In[T]) set_input(p voidptr) {
	unsafe {
		i.value = *(&T(p))
	}
}

// set_system_input sets the `In` field of the system state `state` points
// at (an `S`) from `p`. It is a `BoxedSystem.input_fn`.
fn set_system_input[S](state voidptr, p voidptr) {
	mut s := unsafe { &S(state) }
	$for f in S.fields {
		$if f.typ is PipeInput {
			s.$(f.name).set_input(p)
			return
		}
	}
}

// pipe runs `a`, then `b` with `a`'s result as `b`'s `In` field (Bevy's
// `a.pipe(b)`). `a`'s `run()` returns `!T`, `b` has an `In[T]` field. The
// pair is one system: its access is the union of both, and it runs as a
// unit.
pub fn pipe[A, B](a A, b B) SystemConfig {
	state := &PipeState[A, B]{
		a:  &A{
			...a
		}
		b:  &B{
			...b
		}
		ma: &SystemMeta{
			name: A.name
		}
		mb: &SystemMeta{
			name: B.name
		}
	}
	return SystemConfig{
		system: &BoxedSystem{
			meta:     SystemMeta{
				name: '${A.name} | ${B.name}'
			}
			type_idx: typeof[B]().idx
			state:    voidptr(state)
			init_fn:  pipe_init[A, B]
			run_fn:   pipe_run[A, B]
		}
	}
}

// PipeState is a piped pair's state: both systems and their metas.
struct PipeState[A, B] {
mut:
	a  &A
	b  &B
	ma &SystemMeta
	mb &SystemMeta
}

fn pipe_init[A, B](state voidptr, mut w World, mut meta SystemMeta) ! {
	mut p := unsafe { &PipeState[A, B](state) }
	mut sa := p.a
	mut sb := p.b
	mut ma := p.ma
	mut mb := p.mb
	init_params(mut sa, mut w, mut ma, '')!
	init_params(mut sb, mut w, mut mb, '')!
	meta.access.extend(ma.access)
	meta.access.extend(mb.access)
	meta.has_deferred = ma.has_deferred || mb.has_deferred
	meta.queues << ma.queues
	meta.queues << mb.queues
	meta.buffers << ma.buffers
	meta.buffers << mb.buffers
	meta.main_thread = ma.main_thread || mb.main_thread
}

fn pipe_run[A, B](state voidptr, mut w World, meta &SystemMeta) ! {
	mut p := unsafe { &PipeState[A, B](state) }
	mut sa := p.a
	mut sb := p.b
	mut ma := p.ma
	mut mb := p.mb
	ma.last_run, ma.this_run = meta.last_run, meta.this_run
	mb.last_run, mb.this_run = meta.last_run, meta.this_run
	fetch_params(mut sa, mut w, ma, '')!
	out := sa.run()!
	set_system_input[B](sb, &out)
	fetch_params(mut sb, mut w, mb, '')!
	sb.run()!
}

// Deferred holds a system-local buffer applied at the next sync point
// (Bevy's `Deferred<T: SystemBuffer>`): `T` has
// `fn (mut t T) apply(mut w World)`.
pub struct Deferred[T] {
pub mut:
	value T
}

// system_param marks `Deferred` as SystemParam; it is never called.
pub fn (_ Deferred[T]) system_param() {}

// init_param registers the buffer with the system.
pub fn (mut d Deferred[T]) init_param(mut _ World, mut meta SystemMeta, _ FieldInfo) ! {
	p := unsafe { &Deferred[T](&d) }
	meta.has_deferred = true
	meta.buffers << SystemBuffer{
		apply_fn: deferred_apply[T]
		data:     voidptr(p)
	}
}

fn deferred_apply[T](data voidptr, mut w World) {
	mut d := unsafe { &Deferred[T](data) }
	d.value.apply(mut w)
}

// fetch_param does nothing; the buffer lives in the system.
pub fn (mut d Deferred[T]) fetch_param(mut _ World, _ &SystemMeta, _ FieldInfo) ! {}

// get_mut returns the buffer.
pub fn (mut d Deferred[T]) get_mut() &T {
	return &d.value
}

// queue_command queues a custom command: a value with
// `fn (mut c K) apply(mut w World) !` (Bevy's `Command`). The value is
// copied; no closure is made.
pub fn (mut c Commands) queue_command[K](cmd K) {
	c.queue.push_plain(K.name, Entity{}, cmd_world_command[K], &K{
		...cmd
	})
}

fn cmd_world_command[K](arg voidptr, _ Entity, mut w World) ! {
	mut k := unsafe { &K(arg) }
	k.apply(mut w)!
}

// SystemId names a registered one-shot system (Bevy's `SystemId`): the
// entity that holds it.
pub struct SystemId {
pub:
	entity Entity
}

// RegisteredSystem is the component holding a one-shot system.
pub struct RegisteredSystem {
mut:
	sys     &BoxedSystem = unsafe { nil }
	running bool
}

// RegisteredSystemErrorKind is the kind of a one-shot failure (Bevy's
// `RegisteredSystemError`).
pub enum RegisteredSystemErrorKind {
	not_registered
	recursive
	failed
	skipped
}

// RegisteredSystemError explains why a one-shot system did not run.
pub struct RegisteredSystemError {
	Error
pub:
	kind  RegisteredSystemErrorKind
	id    SystemId
	cause string
}

// msg describes the error.
pub fn (e RegisteredSystemError) msg() string {
	return match e.kind {
		.not_registered { 'System ${e.id.entity} was not registered' }
		.recursive { 'System ${e.id.entity} tried to run itself recursively' }
		.failed { 'System ${e.id.entity} failed: ${e.cause}' }
		.skipped {
			'System ${e.id.entity} did not run due to failed parameter validation: ${e.cause}'
		}
	}
}

// register_system stores system `s` in an entity and returns its id
// (Bevy's `World::register_system`).
pub fn (mut w World) register_system[S](s S) SystemId {
	cfg := system(s)
	e := w.spawn(RegisteredSystem{
		sys: cfg.system
	})
	return SystemId{e}
}

// unregister_system removes a registered system.
pub fn (mut w World) unregister_system(id SystemId) ! {
	if !w.contains(id.entity) || w.get[RegisteredSystem](id.entity) == none {
		return RegisteredSystemError{
			kind: .not_registered
			id:   id
		}
	}
	w.despawn(id.entity)
}

// run_system runs a registered system once and applies its commands
// (Bevy's `World::run_system`).
pub fn (mut w World) run_system(id SystemId) ! {
	w.run_system_input(id, unsafe { nil })!
}

// run_system_with runs a registered system with `input` in its `In` field
// (Bevy's `World::run_system_with`).
pub fn (mut w World) run_system_with[I](id SystemId, input I) ! {
	w.run_system_input(id, &input)!
}

fn (mut w World) run_system_input(id SystemId, input voidptr) ! {
	mut rs := w.get[RegisteredSystem](id.entity) or {
		return RegisteredSystemError{
			kind: .not_registered
			id:   id
		}
	}
	if rs.running {
		return RegisteredSystemError{
			kind: .recursive
			id:   id
		}
	}
	mut sys := rs.sys
	unsafe {
		mut r := rs
		r.running = true
	}
	defer {
		if mut r2 := w.get[RegisteredSystem](id.entity) {
			unsafe {
				mut r := r2
				r.running = false
			}
		}
	}
	if input != unsafe { nil } {
		sys.set_input(input)
	}
	sys.run(mut w) or {
		sys.apply_deferred(mut w)
		if err is Skipped {
			return RegisteredSystemError{
				kind:  .skipped
				id:    id
				cause: err.msg()
			}
		}
		return RegisteredSystemError{
			kind:  .failed
			id:    id
			cause: err.msg()
		}
	}
	sys.apply_deferred(mut w)
}

// CachedSystemIds maps system types to their registered ids (Bevy keeps
// one entity per cached system type).
struct CachedSystemIds {
mut:
	ids map[int]SystemId
}

// register_system_cached registers system `S` once and returns its id.
pub fn (mut w World) register_system_cached[S](s S) SystemId {
	if !w.contains_resource[CachedSystemIds]() {
		w.insert_resource(CachedSystemIds{})
	}
	key := typeof[S]().idx
	if id := w.resource[CachedSystemIds]().ids[key] {
		if w.contains(id.entity) {
			return id
		}
	}
	id := w.register_system(s)
	mut c := w.resource_mut[CachedSystemIds]()
	unsafe {
		mut p := c.value
		p.ids[key] = id
	}
	return id
}

// run_system_cached runs system `S`, registering it on first use (Bevy's
// `World::run_system_cached`).
pub fn (mut w World) run_system_cached[S](s S) ! {
	id := w.register_system_cached(s)
	w.run_system(id)!
}

// run_system_cached_with is `run_system_cached` with an input.
pub fn (mut w World) run_system_cached_with[S, I](s S, input I) ! {
	id := w.register_system_cached(s)
	w.run_system_with(id, input)!
}

// register_system queues the registration of system `s` and returns its
// id at once (Bevy's `Commands::register_system`).
pub fn (mut c Commands) register_system[S](s S) SystemId {
	cfg := system(s)
	e := c.spawn(RegisteredSystem{
		sys: cfg.system
	}).id()
	return SystemId{e}
}

// run_system queues a run of a registered system.
pub fn (mut c Commands) run_system(id SystemId) {
	c.queue_command(RunSystemCommand{id})
}

// run_system_with queues a run with an input.
pub fn (mut c Commands) run_system_with[I](id SystemId, input I) {
	c.queue_command(RunSystemWithCommand[I]{id, input})
}

// run_system_cached queues `run_system_cached`.
pub fn (mut c Commands) run_system_cached[S](s S) {
	c.queue_command(RunSystemCachedCommand[S]{s})
}

// unregister_system queues the removal of a registered system.
pub fn (mut c Commands) unregister_system(id SystemId) {
	c.queue_command(UnregisterSystemCommand{id})
}

struct RunSystemCommand {
	id SystemId
}

fn (c RunSystemCommand) apply(mut w World) ! {
	w.run_system(c.id)!
}

struct RunSystemWithCommand[I] {
	id    SystemId
	input I
}

fn (c RunSystemWithCommand[I]) apply(mut w World) ! {
	w.run_system_with(c.id, c.input)!
}

struct RunSystemCachedCommand[S] {
	s S
}

fn (c RunSystemCachedCommand[S]) apply(mut w World) ! {
	w.run_system_cached(c.s)!
}

struct UnregisterSystemCommand {
	id SystemId
}

fn (c UnregisterSystemCommand) apply(mut w World) ! {
	w.unregister_system(c.id)!
}
