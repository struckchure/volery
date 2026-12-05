module app

import volery.pkg.ecs
import volery.pkg.log as vlog

// Sub-apps (Bevy's `bevy_app/src/sub_app.rs`): a world with its own
// schedules, updated after the main app's update. Before each update, its
// extract function copies what it needs from the main world (the render
// world is the main user, Phase 5).

// AppLabel names a sub-app; two labels with the same name are the same
// sub-app (Bevy's interned `AppLabel`).
pub struct AppLabel {
pub:
	name string
}

// app_label returns the label `name`.
pub fn app_label(name string) AppLabel {
	return AppLabel{name}
}

// str returns the label's name.
pub fn (l AppLabel) str() string {
	return l.name
}

// ExtractFn copies data from the main world (first) into a sub-app's world
// (second), before the sub-app updates (Bevy's `ExtractFn`).
pub type ExtractFn = fn (mut main ecs.World, mut sub ecs.World)

// SubApp is Bevy's `SubApp`: a world, the schedule `update` runs and an
// optional extract function. It is a handle, like `App`: copies share one
// state.
@[heap]
pub struct SubApp {
mut:
	s &SubAppState = unsafe { nil }
}

struct SubAppState {
mut:
	world           &ecs.World = unsafe { nil }
	update_schedule ?ecs.ScheduleLabel
	extract         ?ExtractFn
}

// SubApp.new returns a sub-app with an empty world whose `First` schedule
// swaps the message buffers, and no update schedule (Bevy's
// `SubApp::new`).
pub fn SubApp.new() &SubApp {
	mut w := ecs.World.new()
	w.schedules()
	mut s := &SubApp{
		s: &SubAppState{
			world: w
		}
	}
	s.add_systems(first, ecs.message_update_system())
	return s
}

// world returns the sub-app's world.
pub fn (s &SubApp) world() &ecs.World {
	return s.s.world
}

// world_mut returns the sub-app's world for changes.
pub fn (mut s SubApp) world_mut() &ecs.World {
	return s.s.world
}

// update_schedule returns the schedule `update` runs, if any.
pub fn (s &SubApp) update_schedule() ?ecs.ScheduleLabel {
	return s.s.update_schedule
}

// set_update_schedule sets the schedule `update` runs (Bevy's public
// `update_schedule` field); none runs no schedule.
pub fn (mut s SubApp) set_update_schedule(label ?ecs.ScheduleLabel) &SubApp {
	s.s.update_schedule = label
	return s
}

// run_default_schedule runs the update schedule, if one is set, without
// clearing the change trackers.
pub fn (mut s SubApp) run_default_schedule() {
	if label := s.s.update_schedule {
		s.s.world.run_schedule(label)
	}
}

// update runs the update schedule, then clears the change trackers.
pub fn (mut s SubApp) update() {
	s.run_default_schedule()
	s.s.world.clear_trackers()
}

// extract runs the extract function on `main` and this sub-app's world;
// it does nothing when no function is set.
pub fn (mut s SubApp) extract(mut main ecs.World) {
	if f := s.s.extract {
		f(mut main, mut s.s.world)
	}
}

// traced_update extracts from `main` and updates the sub-app inside Bevy's
// `sub app` and `extract` spans (recorded only with `-d volery_trace`).
fn (mut s SubApp) traced_update(label AppLabel, mut main ecs.World) {
	span := vlog.trace_span('sub app', 'volery.app', label.name)
	defer {
		span.end()
	}
	extract_span := vlog.trace_span('extract', 'volery.app', label.name)
	s.extract(mut main)
	extract_span.end()
	s.update()
}

// set_extract sets the function `extract` calls.
pub fn (mut s SubApp) set_extract(f ExtractFn) &SubApp {
	s.s.extract = f
	return s
}

// take_extract removes the extract function and returns it.
pub fn (mut s SubApp) take_extract() ?ExtractFn {
	f := s.s.extract or { return none }
	s.s.extract = none
	return f
}

// add_systems adds systems to schedule `label` of the sub-app's world.
pub fn (mut s SubApp) add_systems(label ecs.ScheduleLabel, configs ...ecs.IntoSystemConfigs) &SubApp {
	mut ss := s.s.world.schedules()
	ss.add_systems(label, ...configs)
	return s
}

// configure_sets configures sets in schedule `label` of the sub-app's
// world.
pub fn (mut s SubApp) configure_sets(label ecs.ScheduleLabel, configs ...ecs.IntoSetConfigs) &SubApp {
	mut ss := s.s.world.schedules()
	ss.configure_sets(label, ...configs)
	return s
}

// add_schedule adds or replaces a schedule of the sub-app's world.
pub fn (mut s SubApp) add_schedule(sch &ecs.Schedule) &SubApp {
	s.s.world.add_schedule(sch)
	return s
}

// init_schedule creates schedule `label` if it does not exist.
pub fn (mut s SubApp) init_schedule(label ecs.ScheduleLabel) &SubApp {
	mut ss := s.s.world.schedules()
	ss.entry(label)
	return s
}

// get_schedule returns schedule `label`, if it exists.
pub fn (mut s SubApp) get_schedule(label ecs.ScheduleLabel) ?&ecs.Schedule {
	ss := s.s.world.schedules()
	return ss.get(label)
}

// insert_resource inserts or replaces resource `value`.
pub fn (mut s SubApp) insert_resource[H](value H) &SubApp {
	s.s.world.insert_resource(value)
	return s
}

// init_resource inserts resource `H` with its default value, unless it
// exists.
pub fn (mut s SubApp) init_resource[H]() &SubApp {
	s.s.world.init_resource[H]()
	return s
}

// add_message registers message type `M` in the sub-app's world.
pub fn (mut s SubApp) add_message[M]() &SubApp {
	s.s.world.add_message[M]()
	return s
}

// add_observer adds an observer to the sub-app's world.
pub fn (mut s SubApp) add_observer(o ecs.ObserverConfig) &SubApp {
	s.s.world.add_observer(o)
	return s
}

// SubAppEntry is a labelled sub-app, in insertion order.
struct SubAppEntry {
	label AppLabel
	sub   &SubApp
}

// insert_sub_app adds sub-app `sub` under `label`, replacing any sub-app
// with that label (Bevy's `App::insert_sub_app`). Sub-apps update in the
// order they were inserted.
pub fn (mut a App) insert_sub_app(label AppLabel, sub &SubApp) &App {
	for i, e in a.s.sub_apps {
		if e.label == label {
			a.s.sub_apps[i] = SubAppEntry{label, sub}
			return a
		}
	}
	a.s.sub_apps << SubAppEntry{label, sub}
	return a
}

// remove_sub_app removes the sub-app labelled `label` and returns it.
pub fn (mut a App) remove_sub_app(label AppLabel) ?&SubApp {
	for i, e in a.s.sub_apps {
		if e.label == label {
			a.s.sub_apps.delete(i)
			return e.sub
		}
	}
	return none
}

// get_sub_app returns the sub-app labelled `label`, if there is one.
pub fn (a &App) get_sub_app(label AppLabel) ?&SubApp {
	for e in a.s.sub_apps {
		if e.label == label {
			return e.sub
		}
	}
	return none
}

// get_sub_app_mut returns the sub-app labelled `label` for changes, if
// there is one.
pub fn (mut a App) get_sub_app_mut(label AppLabel) ?&SubApp {
	for e in a.s.sub_apps {
		if e.label == label {
			return e.sub
		}
	}
	return none
}

// sub_app_mut returns the sub-app labelled `label` for changes; it panics
// when there is none.
pub fn (mut a App) sub_app_mut(label AppLabel) &SubApp {
	return a.get_sub_app_mut(label) or { panic('No sub-app with label ${label} exists.') }
}

// sub_app returns the sub-app labelled `label`; it panics when there is
// none (Bevy's `App::sub_app`).
pub fn (a &App) sub_app(label AppLabel) &SubApp {
	return a.get_sub_app(label) or { panic('No sub-app with label ${label} exists.') }
}

// sub_app_labels returns the labels of the sub-apps, in update order.
pub fn (a &App) sub_app_labels() []AppLabel {
	return a.s.sub_apps.map(it.label)
}

// update_sub_apps extracts into each sub-app, then updates it (Bevy's
// `SubApps::update` after the main schedule).
fn (mut a App) update_sub_apps() {
	for e in a.s.sub_apps {
		mut sub := e.sub
		sub.traced_update(e.label, mut a.s.world)
	}
}

// update_sub_app_by_label extracts into the sub-app labelled `label` and
// updates it, if it exists.
pub fn (mut a App) update_sub_app_by_label(label AppLabel) {
	for e in a.s.sub_apps {
		if e.label == label {
			mut sub := e.sub
			sub.traced_update(e.label, mut a.s.world)
			return
		}
	}
}
