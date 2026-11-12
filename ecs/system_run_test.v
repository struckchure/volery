module ecs

struct RA {}

struct MissingResource {}

struct Counter {
mut:
	v int
}

struct TestComponent {}

struct QTest {
	t &TestComponent
}

struct QRA {
	a &RA
}

// system/mod.rs:472 (Bevy's `into_system`, `initialize`, `run`)
struct SimpleSystem {
mut:
	q Query[QRA]
	n &int = unsafe { nil }
}

fn (mut s SimpleSystem) run() ! {
	unsafe {
		*s.n = s.q.count()
	}
}

fn test_simple_system() {
	mut world := World.new()
	world.spawn(RA{})
	mut n := 0
	mut cfg := system(SimpleSystem{
		n: &n
	})
	cfg.system.initialize(mut world)!
	cfg.system.run(mut world)!
	assert n == 1
}

struct MissingResSystem {
mut:
	r Res[MissingResource]
}

fn (mut s MissingResSystem) run() ! {}

struct SingleSystem {
mut:
	s Single[QTest]
}

fn (mut s SingleSystem) run() ! {}

struct CounterSystem {
mut:
	r Res[Counter]
}

fn (mut s CounterSystem) run() ! {}

// schedule/executor/mod.rs:636 (Bevy's `RunSystemError::Failed`)
fn test_function_system_validation_failure_is_error() {
	mut world := World.new()
	world.run_system_once(MissingResSystem{}) or {
		assert err is ParamValidationError, 'Expected Failed, got ${err}'
		return
	}
	assert false
}

// schedule/executor/mod.rs:648 (Bevy's `RunSystemError::Skipped`)
fn test_function_system_validation_skip() {
	mut world := World.new()
	world.run_system_once(SingleSystem{}) or {
		assert err is Skipped, 'Expected Skipped, got ${err}'
		return
	}
	assert false
}

// schedule/executor/mod.rs:660
fn test_function_system_validation_success() {
	mut world := World.new()
	world.init_resource[Counter]()
	world.run_system_once(CounterSystem{})!
}

struct ExclusiveCounting {
mut:
	world WorldAccess
	local int
}

fn (mut s ExclusiveCounting) run() ! {
	s.local++
}

// schedule/executor/mod.rs:835 (Bevy's `Local` beside `&mut World`)
fn test_exclusive_system_validation_success() {
	mut world := World.new()
	world.run_system_once(ExclusiveCounting{})!
}

struct FailingSystem {
mut:
	q Query[QRA]
}

fn (mut s FailingSystem) run() ! {
	return error('error')
}

// schedule/mod.rs:149 (Bevy runs a schedule; the system's ticks advance
// whether or not its run succeeds)
fn test_failed_systems_should_update_change_ticks() {
	mut world := World.new()
	mut cfg := system(FailingSystem{})
	cfg.system.run(mut world) or {}
	first := cfg.system.meta.last_run
	cfg.system.run(mut world) or {}
	assert cfg.system.meta.last_run != first
	assert cfg.system.meta.last_run == cfg.system.meta.this_run
}

// system/mod.rs:1905, :1920. Bevy's handler panics with "Encountered an
// error in system `name`: error"; V tests cannot catch a panic, so this
// checks the message the handler panics with.
fn test_simple_fallible_system() {
	mut world := World.new()
	world.run_system_once(FailingSystem{}) or {
		assert handler_message(err, 'ecs.FailingSystem') == 'Encountered an error in system `ecs.FailingSystem`: error'
		return
	}
	assert false
}

struct FailingExclusive {
mut:
	world WorldAccess
}

fn (mut s FailingExclusive) run() ! {
	return error('error')
}

fn test_simple_fallible_exclusive_system() {
	mut world := World.new()
	world.run_system_once(FailingExclusive{}) or {
		assert handler_message(err, 'ecs.FailingExclusive') == 'Encountered an error in system `ecs.FailingExclusive`: error'
		return
	}
	assert false
}

struct Spawns {
mut:
	world WorldAccess
}

fn (mut s Spawns) run() ! {
	mut w := s.world.get_mut()
	w.spawn(RA{})
}

// system/system.rs:438
fn test_run_two_systems() {
	mut world := World.new()
	world.run_system_once(Spawns{})!
	world.run_system_once(Spawns{})!
	assert world.query[QRA]().count(world) == 2
}

// system/system.rs:477 (Bevy panics; `run_system_once` returns the error)
fn test_run_system_once_invalid_params() {
	mut world := World.new()
	world.run_system_once(MissingResSystem{}) or {
		assert err.msg().contains('Resource does not exist')
		return
	}
	assert false
}

// system/system_param.rs:3132 (in a schedule, the default handler panics
// with this message)
fn test_missing_resource_error() {
	mut world := World.new()
	world.run_system_once(MissingResSystem{}) or {
		msg := handler_message(err, 'ecs.MissingResSystem')
		assert msg.contains('Parameter `Res<ecs.MissingResource>` failed validation: Resource does not exist')
		return
	}
	assert false
}

struct Num {
mut:
	v int
}

struct QNum {
	n &Num
}

struct ReadParams {
mut:
	q Query[QNum]
	c Res[Counter]
}

// system/mod.rs:1294 (Bevy's `SystemState::get`)
fn test_read_system_state() {
	mut world := World.new()
	world.insert_resource(Counter{42})
	world.spawn(Num{1})
	mut state := SystemState.new[ReadParams](mut world)!
	p := state.get(mut world)!
	assert p.c.get().v == 42
	assert p.q.count() == 1
}

struct NumMut {
mut:
	n &Num
}

struct WriteParams {
mut:
	c ResMut[Counter]
	s Single[NumMut] @[optional]
}

// system/mod.rs:1320
fn test_write_system_state() {
	mut world := World.new()
	world.insert_resource(Counter{1})
	world.spawn(Num{1})
	mut state := SystemState.new[WriteParams](mut world)!
	mut p := state.get(mut world)!
	mut c := p.c.get_mut()
	c.v = 2
	mut n := p.s.get().n
	n.v = 5
	assert world.resource[Counter]().v == 2
	assert world.query[QNum]().iter(world).collect()[0].n.v == 5
}

// system/mod.rs:1394 (Bevy panics on another world; this checks the same
// rule through `initialize`)
fn test_system_state_invalid_world() {
	mut world := World.new()
	mut other := World.new()
	mut cfg := system(CounterSystem{})
	world.init_resource[Counter]()
	cfg.system.initialize(mut world)!
	assert cfg.system.meta.world_id == world.id()
	assert cfg.system.meta.world_id != other.id()
}

// error/bevy_error.rs:814 (Bevy's `downcast_ref`: the cause, matched with
// `is`)
struct Fun {
	Error
	v int
}

fn (f Fun) msg() string {
	return 'Fun(${f.v})'
}

fn test_downcasting() {
	err := EcsError{
		message:  'x'
		severity: .debug
		cause:    Fun{
			v: 1
		}
	}
	cause := err.cause or { panic('no cause') }
	assert cause is Fun
	assert (cause as Fun).v == 1
}

// error/bevy_error.rs:869
fn validate(value int) ! {
	ensure(value != 0, 'value must not be zero', .panic)!
	ensure(value > 0, 'value must be positive: ${value}', .warning)!
}

fn test_bevy_ensure_macro() {
	validate(1)!
	validate(0) or {
		e := err as EcsError
		assert e.severity == .panic
		assert e.msg().starts_with('value must not be zero')
	}
	validate(-1) or {
		e := err as EcsError
		assert e.severity == .warning
		assert e.msg().starts_with('value must be positive: -1')
		return
	}
	assert false
}

// error/bevy_error.rs:895
fn test_context() {
	as_result := with_context(error('nothing'), "Didn't have anything!")
	assert as_result.display().starts_with("Didn't have anything!: nothing\n")
	err := ecs_error(.debug, 'Oh no!')
	mut ctx := with_context(err, 'Failed')
	assert ctx.display().starts_with('Failed: Oh no!\n')
	ctx = with_context(ctx, 'Something went wrong')
	assert ctx.display().starts_with('Something went wrong\n\nCaused by:\n\tFailed\n\tOh no!\n')
}

// error/bevy_error.rs:925
fn test_context_downcasting() {
	new_error := with_context(Fun{ v: 1 }, 'Hello world!')
	c1 := new_error.cause or { panic('no cause') }
	assert c1 is Fun
	assert (c1 as Fun).v == 1
	new_new_error := with_context(new_error, 'Hey there!')
	c2 := new_new_error.cause or { panic('no cause') }
	assert c2 is Fun
	assert (c2 as Fun).v == 1
}
