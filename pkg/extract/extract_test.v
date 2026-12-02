module extract

import volery.pkg.app
import volery.pkg.ecs

// Ports of `bevy_extract`'s tests: `sync_world.rs` `sync_world`,
// `extract_plugin.rs` `extraction_works` and `dual_extraction_works`,
// `sync_component.rs` `remove_synced_component_without_render_world`.

const extract_app = app.app_label('ExtractApp')
const extract_app_a = app.app_label('ExtractAppA')
const extract_app_b = app.app_label('ExtractAppB')
const my_schedule = ecs.schedule_label('MySchedule')

enum MyScheduleSystems {
	extract_commands
	post_cleanup
}

fn base_schedule() &ecs.Schedule {
	mut s := ecs.Schedule.new(my_schedule)
	s.configure_sets(ecs.chain_sets([ecs.set(MyScheduleSystems.extract_commands),
		ecs.set(MyScheduleSystems.post_cleanup)]))
	return s
}

fn extract_plugin(label app.AppLabel) ExtractPlugin {
	return ExtractPlugin{
		label:          label
		base_schedule:  base_schedule
		schedule_label: my_schedule
		extract_set:    ecs.set(MyScheduleSystems.extract_commands)
		despawn_set:    ecs.set(MyScheduleSystems.post_cleanup)
	}
}

struct SubDataComponent {}

fn test_sync_world() {
	mut main := ecs.World.new()
	mut sub := ecs.World.new()
	mut st := SyncState.new()
	for o in sync_observers(st) {
		main.add_observer(o)
	}
	for _ in 0 .. 99 {
		main.spawn_empty()
	}
	e := main.spawn(SubDataComponent{})
	main.insert(e, SyncToSubWorld{})!
	st.entity_sync(mut main, mut sub)
	mut q := sub.query[MainOnly]()
	assert q.count(sub) == 1
	se := q.single(sub)!.e
	assert st.sub_entity(e)? == se
	assert sub.get[MainEntity](se)?.id() == e
	main.despawn(e)
	st.entity_sync(mut main, mut sub)
	assert q.count(sub) == 0
	assert st.synced_count() == 0
}

struct MainOnly {
	e ecs.Entity
	m &MainEntity
}

struct RenderComponent {}

struct RenderComponentExtra {}

struct RenderComponentSeparate {}

struct RenderComponentNoExtract {}

@[volery.ecs.Bundle]
struct RenderTarget {
	a RenderComponent
	b RenderComponentExtra
}

struct SubItem {
	m  &MainEntity
	rc ?&RenderComponent
	re ?&RenderComponentExtra
	rs ?&RenderComponentSeparate
	rn ?&RenderComponentNoExtract
}

@[volery.ecs.Bundle]
struct Spawned {
	a RenderComponent
	b RenderComponentSeparate
}

struct SpawnBoth {
mut:
	cmds ecs.Commands
}

fn (mut s SpawnBoth) run() ! {
	s.cmds.spawn(Spawned{})
}

struct AddNoExtract {
mut:
	ev   ecs.On[ecs.Add[RenderComponent]]
	cmds ecs.Commands
}

fn (mut o AddNoExtract) run() ! {
	o.cmds.entity(o.ev.entity()).insert(RenderComponentNoExtract{})
}

fn has[K](v ?&K) bool {
	if _ := v {
		return true
	}
	return false
}

fn sub_single(mut a app.App, label app.AppLabel) SubItem {
	mut sub := a.sub_app_mut(label)
	mut w := sub.world_mut()
	mut q := w.query[SubItem]()
	return q.single(w) or { panic(err) }
}

fn test_extraction_works() {
	mut a := app.App.new()
	a.add_plugins(extract_plugin(extract_app))
	a.add_plugins(extract_component_as[RenderComponent, RenderTarget](extract_app, fn (_ &RenderComponent) ?RenderTarget {
		return RenderTarget{}
	}))
	a.add_plugins(extract_component[RenderComponentSeparate](extract_app))
	a.add_systems(app.startup, ecs.system(SpawnBoth{}))
	mut sub := a.sub_app_mut(extract_app)
	sub.set_update_schedule(my_schedule)
	sub.add_observer(ecs.observer(AddNoExtract{}))
	a.update()
	mut it := sub_single(mut a, extract_app)
	assert has(it.rc) && has(it.re) && has(it.rs) && has(it.rn)
	// Remove RenderComponent in the main world.
	mut w := a.world_mut()
	for e in w.entities_with_id(w.component_id[RenderComponent]()?) {
		w.remove[RenderComponent](e)!
	}
	a.update()
	it = sub_single(mut a, extract_app)
	assert !has(it.rc) && !has(it.re) && has(it.rs) && has(it.rn)
}

struct SepA {}

struct SepB {}

struct SepBoth {}

struct Dual {}

@[volery.ecs.Bundle]
struct DualSpawn {
	a  SepA
	b  SepB
	ab SepBoth
	d  Dual
}

struct SpawnDual {
mut:
	cmds ecs.Commands
}

fn (mut s SpawnDual) run() ! {
	s.cmds.spawn(DualSpawn{})
}

struct DualItem {
	m  &MainEntity
	a  ?&SepA
	b  ?&SepB
	ab ?&SepBoth
	d  ?&Dual
}

fn dual_single(mut a app.App, label app.AppLabel) DualItem {
	mut sub := a.sub_app_mut(label)
	mut w := sub.world_mut()
	mut q := w.query[DualItem]()
	return q.single(w) or { panic(err) }
}

fn test_dual_extraction_works() {
	mut a := app.App.new()
	a.add_plugins(extract_plugin(extract_app_a))
	a.add_plugins(extract_plugin(extract_app_b))
	a.add_plugins(extract_component[SepA](extract_app_a))
	a.add_plugins(extract_component[SepB](extract_app_b))
	a.add_plugins(extract_component[SepBoth](extract_app_a))
	a.add_plugins(extract_component[SepBoth](extract_app_b))
	a.add_plugins(extract_component[Dual](extract_app_a))
	a.add_plugins(extract_component[Dual](extract_app_b))
	a.add_systems(app.startup, ecs.system(SpawnDual{}))
	mut sa := a.sub_app_mut(extract_app_a)
	sa.set_update_schedule(my_schedule)
	mut sb := a.sub_app_mut(extract_app_b)
	sb.set_update_schedule(my_schedule)
	a.update()
	mut ia := dual_single(mut a, extract_app_a)
	assert has(ia.a) && !has(ia.b) && has(ia.ab) && has(ia.d)
	mut ib := dual_single(mut a, extract_app_b)
	assert !has(ib.a) && has(ib.b) && has(ib.ab) && has(ib.d)
	mut w := a.world_mut()
	for e in w.entities_with_id(w.component_id[SepA]()?) {
		w.remove[SepA](e)!
	}
	a.update()
	ia = dual_single(mut a, extract_app_a)
	assert !has(ia.a) && !has(ia.b) && has(ia.ab) && has(ia.d)
	ib = dual_single(mut a, extract_app_b)
	assert !has(ib.a) && has(ib.b) && has(ib.ab) && has(ib.d)
}

struct TestSyncComponent {}

fn test_remove_synced_component_without_render_world() {
	mut a := app.App.new()
	a.add_plugins(SyncComponentPlugin[TestSyncComponent, TestSyncComponent]{
		label: extract_app
	})
	mut w := a.world_mut()
	e := w.spawn(TestSyncComponent{})
	w.despawn(e)
	assert !w.contains(e)
}

struct Score {
mut:
	n int
}

struct Level {
mut:
	n int
}

struct ScoreItem {
	s &Score
}

struct ExtractedScore {
mut:
	total int
}

// SumScores reads the main world through `Extract`.
struct SumScores {
mut:
	main Extract[ScoreParams]
	out  ecs.ResMut[ExtractedScore]
}

struct ScoreParams {
	scores ecs.Query[ScoreItem]
}

fn (mut s SumScores) run() ! {
	mut t := 0
	p := s.main.get()
	mut q := p.scores
	for it in q.iter() {
		t += it.s.n
	}
	s.out.get_mut().total = t
}

struct SpawnTemp {
mut:
	cmds ecs.Commands
}

fn (mut s SpawnTemp) run() ! {
	s.cmds.spawn(TemporaryEntity{})
}

fn test_extract_param_resource_and_temporary_entities() {
	mut a := app.App.new()
	a.add_plugins(extract_plugin(extract_app))
	a.add_plugins(ExtractResourcePlugin[Level]{
		label: extract_app
	})
	mut sub := a.sub_app_mut(extract_app)
	sub.set_update_schedule(my_schedule)
	sub.init_resource[ExtractedScore]()
	sub.add_systems(extract_schedule, ecs.system(SumScores{}), ecs.system(SpawnTemp{}))
	mut w := a.world_mut()
	w.insert_resource(Level{3})
	w.spawn(Score{4})
	w.spawn(Score{5})
	a.update()
	mut sw := sub.world_mut()
	assert sw.resource[ExtractedScore]().total == 9
	assert sw.resource[Level]().n == 3
	// Temporary entities are gone after the sub-app's update.
	assert sw.entities_with_id(sw.register_component[TemporaryEntity]()).len == 0
	w = a.world_mut()
	mut r := w.resource_mut[Level]()
	r.get_mut().n = 7
	a.update()
	assert sub.world().resource[Level]().n == 7
}

fn is_system_param[T]() bool {
	$if T is ecs.SystemParam {
		return true
	}
	return false
}

// SystemParam is a marker (see ecs.QueryTerm); Extract must declare it.
fn test_extract_is_a_system_param() {
	assert is_system_param[Extract[ecs.Commands]]()
}
