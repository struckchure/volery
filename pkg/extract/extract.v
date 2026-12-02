// Module extract is Volery's counterpart of Bevy 0.20.1's `bevy_extract`:
// a sub-app fed from the main world each frame. `ExtractPlugin` creates the
// sub-app; entity sync mirrors marked main entities into it; systems in
// `extract_schedule` read the main world and write the sub world.
// Spec: docs/phases/phase-05-window-input-render-core.md (§3.3).
module extract

import volery.pkg.app
import volery.pkg.ecs

// extract_schedule runs in the sub world during extract, with the main
// world readable through `ExtractContext` and `Extract[P]` (Bevy's
// `ExtractSchedule`).
pub const extract_schedule = ecs.schedule_label('ExtractSchedule')

// ExtractContext is the sub world's handle on the main world during
// extract. Bevy swaps the main world into the sub world as the `MainWorld`
// resource; Volery's resource holds a pointer instead, set for the
// duration of `extract_schedule` (spec §7).
pub struct ExtractContext {
pub:
	state &SyncState = unsafe { nil }
}

// main_world returns the main world; it panics outside extract.
pub fn (c &ExtractContext) main_world() &ecs.World {
	return c.state.main_world()
}

// sub_entity returns the sub-world mirror of main entity `e`, if synced.
pub fn (c &ExtractContext) sub_entity(e ecs.Entity) ?ecs.Entity {
	return c.state.sub_entity(e)
}

// ExtractPlugin creates the sub-app labelled `label` and feeds it from the
// main world (Bevy's `ExtractPlugin<L>`). Each update: `pre_extract`, then
// entity sync, then `extract_schedule`, then the sub-app's update schedule
// (set it with `SubApp.set_update_schedule`; Bevy's render plugin does).
pub struct ExtractPlugin {
pub:
	label app.AppLabel @[required]
	// pre_extract runs first (render's device-error and `RenderStartup`
	// hook).
	pre_extract ?app.ExtractFn
	// base_schedule builds the sub-app's main schedule.
	base_schedule ?fn () &ecs.Schedule
	// schedule_label is the schedule that holds `extract_set` and
	// `despawn_set`.
	schedule_label ecs.ScheduleLabel @[required]
	// extract_set holds Bevy's `apply_extract_commands`.
	extract_set ecs.SystemSet @[required]
	// despawn_set holds `despawn_temporary_entities`.
	despawn_set ecs.SystemSet @[required]
}

// is_unique is false: one plugin per label.
pub fn (p ExtractPlugin) is_unique() bool {
	return false
}

// name includes the label.
pub fn (p ExtractPlugin) name() string {
	return 'ExtractPlugin(${p.label})'
}

// build creates the sub-app, its extract schedule and sync observers.
pub fn (p ExtractPlugin) build(mut a app.App) {
	_ = ecs.system(DespawnTemporaryEntities{})
	_ = ecs.system(ApplyExtractCommands{})
	state := SyncState.new()
	for o in sync_observers(state) {
		a.add_observer(o)
	}
	mut sub := app.SubApp.new()
	mut es := ecs.Schedule.new(extract_schedule)
	// Commands from extract systems are not applied between them (Bevy
	// turns off automatic sync points); volery.ecs has no
	// `apply_final_deferred`, so they apply at the schedule's end, which on
	// one thread is the same as in `extract_set`.
	es.set_build_settings(ecs.ScheduleBuildSettings{
		auto_insert_apply_deferred: false
	})
	sub.add_schedule(es)
	if f := p.base_schedule {
		sub.add_schedule(f())
	}
	sub.insert_resource(ExtractContext{state})
	sub.add_systems(p.schedule_label, ecs.system(ApplyExtractCommands{}).in_set(p.extract_set),
		ecs.system(DespawnTemporaryEntities{}).in_set(p.despawn_set))
	pre := p.pre_extract
	sub.set_extract(fn [state, pre] (mut main ecs.World, mut sub ecs.World) {
		if f := pre {
			f(mut main, mut sub)
		}
		mut st := unsafe { state }
		st.entity_sync(mut main, mut sub)
		run_extract(mut st, mut main, mut sub)
	})
	a.insert_sub_app(p.label, sub)
}

// run_extract runs `extract_schedule` on `sub` with `main` reachable
// through `ExtractContext` (Bevy's `extract`).
fn run_extract(mut st SyncState, mut main ecs.World, mut sub ecs.World) {
	st.main = unsafe { main }
	sub.run_schedule(extract_schedule)
	st.main = unsafe { nil }
}

// ApplyExtractCommands stands for Bevy's `apply_extract_commands`; the
// commands were already applied at the end of `extract_schedule`.
struct ApplyExtractCommands {}

fn (mut s ApplyExtractCommands) run() ! {}

// sync_state returns the sync state of the sub-app labelled `label`.
pub fn sync_state(a &app.App, label app.AppLabel) ?&SyncState {
	sub := a.get_sub_app(label)?
	ctx := sub.world().get_resource[ExtractContext]()?
	return ctx.state
}

// Extract reads the main world from an extract system (Bevy's
// `Extract<P>`): `P` is a param struct (queries, `Res`, …) fetched from the
// main world; its fields must not be in `mut:`, so extract systems cannot
// change the main world.
pub struct Extract[P] {
mut:
	st      &ecs.SystemState[P] = unsafe { nil }
	ctx_id  ecs.ComponentId
	current &P = unsafe { nil }
}

// system_param marks `Extract` as SystemParam; it is never called.
pub fn (_ Extract[P]) system_param() {}

// init_param checks that `P` is read-only.
pub fn (mut x Extract[P]) init_param(mut w ecs.World, mut _ ecs.SystemMeta, _ ecs.FieldInfo) ! {
	$for f in P.fields {
		$if f.is_mut {
			return error('Extract[${P.name}]: field `${f.name}` is in `mut:`; extract params are read-only')
		}
	}
	x.ctx_id = w.register_component[ExtractContext]()
}

// fetch_param fetches `P` from the main world.
pub fn (mut x Extract[P]) fetch_param(mut w ecs.World, _ &ecs.SystemMeta, _ ecs.FieldInfo) ! {
	re := w.resource_entity[ExtractContext]() or {
		return error('Extract: no ExtractContext (not a sub-app with an ExtractPlugin)')
	}
	p := w.get_by_id(re, x.ctx_id) or { return error('Extract: no ExtractContext') }
	ctx := unsafe { &ExtractContext(p) }
	mut main := unsafe { ctx.state.main_world() }
	if isnil(x.st) {
		x.st = &ecs.SystemState[P]{}
		unsafe {
			*x.st = ecs.SystemState.new[P](mut main)!
		}
	}
	x.current = x.st.get(mut main)!
}

// get returns the params fetched from the main world.
pub fn (x &Extract[P]) get() &P {
	return x.current
}
