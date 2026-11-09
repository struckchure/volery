module ecs

import os

struct Pos {
mut:
	x f32
	y f32
}

struct Vel {
	x f32
	y f32
}

struct Health {
mut:
	hp int
}

struct Player {}

struct Enemy {}

struct Time {
	delta f32
}

fn (t &Time) delta_secs() f32 {
	return t.delta
}

struct Stats {
mut:
	runs    int
	enemies int
	frames  int
	seen    []string
}

// The spec §3.6 example, with two spike findings applied: `Opt[Health]`
// replaces `?&Health`, and `s.time.get()` replaces `s.time` (no deref in V).
struct Moving {
	id          Entity
	vel         &Vel
	hp          Opt[Health]
	with_player With[Player]
	moved       Changed[Vel]
mut:
	pos &Pos
}

struct Movement {
mut:
	q     Query[Moving]
	time  Res[Time]
	stats ResMut[Stats]
	count int // not a param: local state
}

fn (mut s Movement) run() ! {
	for mut m in s.q.iter_mut() {
		m.pos.x += m.vel.x * s.time.get().delta_secs()
	}
	s.count++
	s.stats.get_mut().runs = s.count
}

fn new_runner() &Runner {
	mut r := Runner.new()
	r.world.insert_resource(Time{0.5})
	r.world.insert_resource(Stats{})
	for i in 0 .. 3 {
		e := r.world.spawn(Pos{f32(i), 0})
		r.world.insert(e, Vel{2, 0}) or { panic(err) }
		r.world.insert(e, Player{}) or { panic(err) }
	}
	return r
}

fn stats(mut r Runner) &Stats {
	return r.world.resource[Stats]() or { panic('no Stats') }
}

fn test_spec_example_runs_and_keeps_local_state() {
	mut r := new_runner()
	r.add_systems[Movement](.update)!
	r.update()
	r.update()
	assert r.errors.len == 0, r.errors.str()
	assert stats(mut r).runs == 2
	mut xs := []f32{}
	mut q := Query.new[Moving](mut r.world)
	for m in q.iter() {
		xs << m.pos.x
	}
	xs.sort()
	// `moved Changed[Vel]`: the first run sees every Vel as new (spawned before
	// the system ever ran); the second sees no change, so rows move once.
	assert xs == [f32(1), 2, 3]
	meta := r.meta(.update)[0]
	assert meta.name == 'ecs.Movement'
	assert meta.params.map(it.name) == ['q', 'time', 'stats']
}

// A param group: a plain struct whose fields are params.
struct Lookups {
mut:
	time    Res[Time]
	enemies Query[EnemyView]
}

struct EnemyView {
	e     Entity
	enemy With[Enemy]
}

struct CountEnemies {
mut:
	look  Lookups
	stats ResMut[Stats]
	note  string = 'local default'
}

fn (mut s CountEnemies) run() ! {
	s.stats.get_mut().enemies = s.look.enemies.count()
	s.stats.get_mut().seen << s.note
}

fn test_param_group_and_field_defaults() {
	mut r := new_runner()
	e := r.world.spawn(Enemy{})
	_ = e
	r.add_systems[CountEnemies](.update)!
	r.update()
	assert r.errors.len == 0, r.errors.str()
	assert stats(mut r).enemies == 1
	assert stats(mut r).seen == ['local default']
	assert r.meta(.update)[0].params.map(it.name) == ['look.time', 'look.enemies', 'stats']
}

struct SpawnOnStartup {
mut:
	world WorldAccess
}

fn (mut s SpawnOnStartup) run() ! {
	mut w := s.world.get()
	w.spawn(Enemy{})
	w.spawn(Enemy{})
}

// A `WorldAccess` outside the `mut:` section: read access to everything.
struct ReadAll {
	world WorldAccess
}

fn (mut s ReadAll) run() ! {
	_ = s.world.get().entity_count()
}

fn test_world_access_exclusive_and_startup() {
	mut r := new_runner()
	r.add_systems[SpawnOnStartup](.startup)!
	r.add_systems[CountEnemies](.update)!
	r.update()
	r.update()
	assert stats(mut r).enemies == 2
	assert r.meta(.startup)[0].exclusive
}

fn test_world_access_read_only() {
	mut r := new_runner()
	r.add_systems[ReadAll](.update)!
	r.update()
	meta := r.meta(.update)[0]
	assert meta.reads_all && !meta.exclusive
}

struct ExclusiveWithQuery {
mut:
	world WorldAccess
	q     Query[Moving]
}

fn (mut s ExclusiveWithQuery) run() ! {}

fn test_exclusive_system_with_other_params_is_rejected() {
	mut r := new_runner()
	r.add_systems[ExclusiveWithQuery](.update) or {
		assert err.msg().contains('exclusive')
		return
	}
	assert false, 'expected an error'
}

struct UsesOptionalTime {
mut:
	time  Res[Time] @[optional]
	stats ResMut[Stats]
}

fn (mut s UsesOptionalTime) run() ! {
	if _ := s.time.opt() {
		s.stats.get_mut().seen << 'time'
	} else {
		s.stats.get_mut().seen << 'no time'
	}
}

struct RequiresTime {
mut:
	time Res[Time]
}

fn (mut s RequiresTime) run() ! {}

fn test_optional_and_missing_resources() {
	mut r := Runner.new()
	r.world.insert_resource(Stats{})
	r.add_systems[UsesOptionalTime](.update)!
	r.add_systems[RequiresTime](.update)!
	r.update()
	assert stats(mut r).seen == ['no time']
	assert r.errors.len == 1
	assert r.errors[0].msg().contains('resource ecs.Time does not exist')
	r.world.insert_resource(Time{1})
	r.update()
	assert stats(mut r).seen == ['no time', 'time']
	assert r.errors.len == 1
}

struct OnlyPlayer {
	p &Pos
	w With[Player]
}

struct UsesSingle {
mut:
	player Single[OnlyPlayer]
	stats  ResMut[Stats]
}

fn (mut s UsesSingle) run() ! {
	s.stats.get_mut().frames++
	_ = s.player.get().p.x
}

fn test_single_skips_when_not_exactly_one() {
	mut r := new_runner() // three players
	r.add_systems[UsesSingle](.update)!
	r.update()
	assert r.skipped == 1
	assert stats(mut r).frames == 0
	assert r.errors.len == 0
	mut one := Runner.new()
	one.world.insert_resource(Stats{})
	e := one.world.spawn(Pos{})
	one.world.insert(e, Player{})!
	one.add_systems[UsesSingle](.update)!
	one.update()
	assert one.skipped == 0
	assert stats(mut one).frames == 1
}

struct WritePos {
mut:
	pos &Pos
}

struct ReadPos {
	pos &Pos
}

struct Conflicting {
mut:
	a Query[WritePos]
	b Query[ReadPos]
}

fn (mut s Conflicting) run() ! {}

struct WritePlayerPos {
	w With[Player]
mut:
	pos &Pos
}

struct ReadEnemyPos {
	pos &Pos
	n   Without[Player]
}

struct Disjoint {
mut:
	a Query[WritePlayerPos]
	b Query[ReadEnemyPos]
}

fn (mut s Disjoint) run() ! {}

fn test_conflicting_queries_rejected_disjoint_allowed() {
	mut r := new_runner()
	r.add_systems[Conflicting](.update) or {
		assert err.msg().contains('`a` and `b` conflict on ecs.Pos'), err.msg()
		r.add_systems[Disjoint](.update)!
		return
	}
	assert false, 'expected a conflict'
}

fn test_writing_read_only_query_field_does_not_compile() {
	os.setenv('V_MACOS_V3_NO_FALLBACK', '1', true)
	src := os.join_path(os.dir(@FILE), 'testdata', 'readonly_system.v')
	res := os.exec([@VEXE, '-o', os.join_path(os.vtmp_dir(), 'readonly_system'), src])
	assert res.exit_code != 0
	assert res.output.contains('field `vel` of struct `Moving` is immutable'), res.output
}
