module ecs

// Run-condition tests, adapted from Bevy's `schedule/condition.rs` and the
// `conditions` module of `schedule/mod.rs`. Each runs on both executors.

struct CondLog {
mut:
	items []string
}

struct CondFlag {
mut:
	on bool
}

struct PushSys {
	name string
mut:
	log ResMut[CondLog]
}

fn (mut s PushSys) run() ! {
	s.log.get_mut().items << s.name
}

struct FlagOn {
	flag Res[CondFlag]
}

fn (mut c FlagOn) run() !bool {
	return c.flag.get().on
}

struct SetFlag {
	value bool
mut:
	flag ResMut[CondFlag]
}

fn (mut s SetFlag) run() ! {
	s.flag.get_mut().on = s.value
}

enum CondSet {
	a
	b
}

fn cond_world() &World {
	mut w := World.new()
	w.insert_resource(CondLog{})
	w.insert_resource(CondFlag{})
	return w
}

fn cond_log(w &World) []string {
	return w.resource[CondLog]().items
}

fn executors() []ExecutorKind {
	return [.single_threaded, .multi_threaded]
}

fn test_system_with_condition() {
	for ex in executors() {
		mut w := cond_world()
		mut s := Schedule.new(schedule_label('C'))
		s.executor = ex
		s.add_systems(system(PushSys{ name: 'x' }).run_if(condition(FlagOn{})))
		s.run(mut w)
		assert cond_log(w) == []
		w.insert_resource(CondFlag{true})
		s.run(mut w)
		assert cond_log(w) == ['x']
	}
}

fn test_run_once_and_not() {
	for ex in executors() {
		mut w := cond_world()
		mut s := Schedule.new(schedule_label('C'))
		s.executor = ex
		s.add_systems(chain([
			IntoSystemConfigs(system(PushSys{ name: 'once' }).run_if(run_once())),
			system(PushSys{ name: 'not' }).run_if(not(condition(FlagOn{}))),
		]))
		s.run(mut w)
		s.run(mut w)
		assert cond_log(w) == ['once', 'not', 'not']
	}
}

fn test_combinators() {
	t := condition_fn('t', fn () bool {
		return true
	})
	f := condition_fn('f', fn () bool {
		return false
	})
	cases := [t.and(t), t.and(f), t.or(f), f.or(f), t.nand(t), f.nor(f), t.xor(f), t.xnor(f)]
	want := [true, false, true, false, false, true, true, false]
	mut w := World.new()
	for i, c in cases {
		mut inst := c.instance()
		assert inst.eval(mut w)! == want[i], 'case ${i}'
	}
}

fn test_set_condition_evaluated_once_and_gates_members() {
	for ex in executors() {
		mut w := cond_world()
		mut s := Schedule.new(schedule_label('C'))
		s.executor = ex
		s.configure_sets(set(CondSet.a).run_if(run_once()))
		s.add_systems(chain([
			IntoSystemConfigs(system(PushSys{ name: 'a1' }).in_set(set(CondSet.a))),
			system(PushSys{ name: 'a2' }).in_set(set(CondSet.a)),
		]))
		s.run(mut w)
		s.run(mut w)
		// run_once on the set is evaluated once per schedule run, so both
		// members run in the first run only.
		assert cond_log(w) == ['a1', 'a2']
	}
}

fn test_collective_vs_distributive_run_if() {
	for ex in executors() {
		mut w := cond_world()
		mut s := Schedule.new(schedule_label('C'))
		s.executor = ex
		s.add_systems(chain([
			IntoSystemConfigs(system(PushSys{ name: 'c1' })),
			system(PushSys{ name: 'c2' }),
		]).run_if(run_once()))
		s.add_systems(chain([
			IntoSystemConfigs(system(PushSys{ name: 'd1' })),
			system(PushSys{ name: 'd2' }),
		]).distributive_run_if(run_once()))
		s.run(mut w)
		s.run(mut w)
		mut got := cond_log(w)
		got.sort()
		assert got == ['c1', 'c2', 'd1', 'd2']
	}
}

fn test_condition_sees_changes_of_earlier_system() {
	for ex in executors() {
		mut w := cond_world()
		mut s := Schedule.new(schedule_label('C'))
		s.executor = ex
		s.add_systems(chain([
			IntoSystemConfigs(system(SetFlag{ value: true })),
			system(PushSys{ name: 'after' }).run_if(resource_changed[CondFlag]()),
		]))
		s.run(mut w)
		assert cond_log(w) == ['after']
	}
}

fn test_resource_conditions() {
	mut w := World.new()
	mut exists := resource_exists[CondFlag]().instance()
	assert !exists.eval(mut w)!
	w.insert_resource(CondFlag{true})
	assert exists.eval(mut w)!
	mut eq := resource_equals[CondFlag](CondFlag{true}).instance()
	assert eq.eval(mut w)!
	mut added := resource_added[CondFlag]().instance()
	assert added.eval(mut w)!
	assert !added.eval(mut w)!
}

struct NoopWriteLog {
mut:
	log ResMut[CondLog]
}

fn (mut s NoopWriteLog) run() ! {}

struct NoopWriteFlag {
mut:
	flag ResMut[CondFlag]
}

fn (mut s NoopWriteFlag) run() ! {}

fn test_chain_weak_orders_only_conflicting() {
	mut w := cond_world()
	mut s := Schedule.new(schedule_label('W'))
	s.add_systems(chain_weak([
		IntoSystemConfigs(system(NoopWriteLog{})),
		system(NoopWriteFlag{}),
		system(PushSys{ name: 'x' }),
	]))
	s.initialize(mut w)!
	// NoopWriteFlag does not conflict with either neighbour; the weak edges
	// through it are dropped, so the only edge left is none at all
	// (NoopWriteLog and PushSys are not neighbours).
	mut edges := 0
	for l in s.succ {
		edges += l.len
	}
	assert edges == 0
	mut s2 := Schedule.new(schedule_label('W2'))
	s2.add_systems(chain_weak([
		IntoSystemConfigs(system(NoopWriteLog{})),
		system(PushSys{ name: 'y' }),
	]))
	s2.initialize(mut w)!
	mut e2 := 0
	for l in s2.succ {
		e2 += l.len
	}
	assert e2 == 1
}

struct SpawnCmd {
mut:
	commands Commands
}

fn (mut s SpawnCmd) run() ! {
	s.commands.spawn(CondFlag{})
}

fn test_chain_ignore_deferred_has_no_sync_point() {
	mut w := cond_world()
	mut s := Schedule.new(schedule_label('D'))
	s.add_systems(chain_ignore_deferred([
		IntoSystemConfigs(system(SpawnCmd{})),
		system(PushSys{ name: 'x' }),
	]))
	s.initialize(mut w)!
	assert s.executable.len == 2
	mut s2 := Schedule.new(schedule_label('D2'))
	s2.add_systems(chain([
		IntoSystemConfigs(system(SpawnCmd{})),
		system(PushSys{ name: 'x' }),
	]))
	s2.initialize(mut w)!
	assert s2.executable.len == 3
}

struct FailSys {}

fn (mut s FailSys) run() ! {
	return error('boom')
}

@[heap]
struct SeenErrors {
mut:
	names []string
}

fn test_fallback_error_handler() {
	mut seen := &SeenErrors{}
	mut w := cond_world()
	w.insert_resource(FallbackErrorHandler{
		handler: fn [mut seen] (err IError, ctx ErrorContext) {
			seen.names << '${ctx.kind}:${err.msg()}'
		}
	})
	mut s := Schedule.new(schedule_label('E'))
	s.add_systems(system(FailSys{}))
	s.run(mut w)
	assert seen.names == ['system:boom']
}
