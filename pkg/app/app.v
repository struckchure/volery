// Module app is Volery's counterpart of Bevy 0.20.1's `bevy_app`: `App`,
// plugins and plugin groups, the `Main` and `FixedMain` schedules, the
// schedule runner and `AppExit`. Spec:
// docs/phases/phase-02-ecs-core-and-headless-app.md (§3.9); Bevy test
// inventory: tests_inventory.md.
module app

import volery.pkg.ecs
import volery.pkg.log as vlog

const logger = vlog.target('volery.app')

// Generic parameter names: `P` for a plugin, `X` for a target plugin, `G`
// for a plugin group, `H` for a resource, `M` for a message (see ecs.v for
// the V bug that makes these choices matter).

// AppRunner runs an app; `App.run` calls it (Bevy's `set_runner` closure).
pub type AppRunner = fn (mut a App) AppExit

// App is Bevy's `App`: a world, its schedules and the plugins that built
// them. It is a handle: copies share one `AppState`. Its methods return the
// app so calls chain as in Bevy, and a V bug (pinned in
// spikes/v_capabilities) runs a generic `mut` method called on a chained
// result on a copy of the receiver; with a handle, the copy changes the same
// app.
@[heap]
pub struct App {
mut:
	s &AppState = unsafe { nil }
}

// AppState is an app's state: the main sub-app's state, and the other
// sub-apps (sub_app.v).
struct AppState {
mut:
	world              &ecs.World = unsafe { nil }
	runner             AppRunner  = run_once
	plugin_registry    []PluginEntry
	plugin_names       map[string]bool
	plugin_build_depth int
	plugins_state      PluginsState
	update_schedule    ?ecs.ScheduleLabel
	sub_apps           []SubAppEntry
	shutdown_hooks     []ShutdownHookEntry
	shut_down          bool
}

// ShutdownHook releases a runtime resource when the app shuts down (see
// `App.add_shutdown_hook`).
pub type ShutdownHook = fn (mut a App)

struct ShutdownHookEntry {
	key  string
	hook ShutdownHook = unsafe { nil }
}

// App.new returns an app with Bevy's defaults: the `Main` schedule (run
// each update), `AppExit` messages and the default runner, which runs one
// update (Bevy's `App::new`).
pub fn App.new() &App {
	mut a := App.empty()
	a.s.update_schedule = main_label
	a.add_plugins(MainSchedulePlugin{})
	a.add_message[AppExit]()
	return a
}

// App.empty returns an app with an empty world and no plugins (Bevy's
// `App::empty`).
pub fn App.empty() &App {
	mut w := ecs.World.new()
	w.schedules()
	mut a := &App{
		s: &AppState{
			world: w
		}
	}
	// A V bug drops the C types of a struct's generic-instance fields when
	// the code that instantiates them is unused, but still emits the struct
	// (pinned in spikes/v_capabilities/README.md). Building this module's
	// system configs here, in code every app runs, keeps them.
	_ = ecs.system(UpdateFrameCount{})
	_ = ecs.system(ExitOnCtrlC{})
	_ = ecs.system(TickGlobalTaskPools{})
	// Bevy's `SubApp::default` swaps the message buffers in `First`.
	a.add_systems(first, ecs.message_update_system())
	return a
}

// world returns the app's world.
pub fn (a &App) world() &ecs.World {
	return a.s.world
}

// world_mut returns the app's world for changes.
// Bind it before mutation (`mut w := a.world_mut(); w.spawn(...)`). On the
// pinned compiler, chaining a mutable World method onto this call copies the
// World header, sharing maps but losing array-header updates.
pub fn (mut a App) world_mut() &ecs.World {
	return a.s.world
}

// set_update_schedule sets the schedule `update` runs (Bevy's
// `SubApp::update_schedule`); none runs no schedule.
pub fn (mut a App) set_update_schedule(label ?ecs.ScheduleLabel) &App {
	a.s.update_schedule = label
	return a
}

// update runs the update schedule once, then extracts into and updates
// each sub-app, then clears the main world's change trackers (Bevy's
// `SubApps::update`). It panics while a plugin is building.
pub fn (mut a App) update() {
	if a.is_building_plugins() {
		panic('App::update() was called while a plugin was building.')
	}
	span := vlog.trace_span('frame', 'volery.app', '')
	defer {
		span.end()
	}
	if label := a.s.update_schedule {
		a.s.world.run_schedule(label)
	}
	a.update_sub_apps()
	a.s.world.clear_trackers()
	vlog.frame_mark()
}

// run runs the app's runner and returns how the app exited. It panics
// while a plugin is building. The default runner finishes the plugins,
// runs one update and returns. Unlike Bevy, the app is not consumed: the
// runner gets the app itself, and is reset to the default runner. The
// built-in runners shut the app down on every return path (see
// `shutdown`); `run` also calls `shutdown` after any runner returns, as a
// fallback for custom runners.
pub fn (mut a App) run() AppExit {
	if a.is_building_plugins() {
		panic('App::run() was called while a plugin was building.')
	}
	runner := a.s.runner
	a.s.runner = run_once
	result := runner(mut a)
	a.shutdown()
	return result
}

// add_shutdown_hook registers `hook` under a unique `key`, to run on the
// main thread when the app shuts down. Plugins call it from `build` for
// runtime resources that must be released before the process or a shared
// native provider (SDL) goes away, such as an audio device. Hooks run in
// reverse registration order, so dependents close before their providers.
// It fails for an empty or duplicate key, after `finish`/`cleanup`, or once
// the app has shut down. Hooks cannot fail: each must finish its own
// retirement and report problems itself. (Bevy has no counterpart; there,
// `Drop` releases devices when the app is dropped.)
pub fn (mut a App) add_shutdown_hook(key string, hook fn (mut a App)) ! {
	if key == '' {
		return error('a shutdown hook needs a key')
	}
	if a.s.shut_down {
		return error('shutdown hook `${key}`: the app has already shut down')
	}
	if a.s.plugins_state in [.finished, .cleaned] {
		return error('shutdown hook `${key}`: hooks cannot be added after App::finish()')
	}
	for e in a.s.shutdown_hooks {
		if e.key == key {
			return error('shutdown hook `${key}` is already registered')
		}
	}
	a.s.shutdown_hooks << ShutdownHookEntry{key, hook}
}

// shutdown runs the shutdown hooks, newest first, at most once per app;
// later calls do nothing. It does not clear the world, call plugin
// `cleanup`, or shut SDL down. The built-in runners call it on every
// return path (the SDL runner before it destroys windows and quits SDL);
// apps that drive `update()` themselves, and custom runners, call it
// before tearing down anything the hooks' resources depend on.
pub fn (mut a App) shutdown() {
	if a.s.shut_down {
		return
	}
	a.s.shut_down = true
	for i := a.s.shutdown_hooks.len - 1; i >= 0; i-- {
		e := a.s.shutdown_hooks[i]
		e.hook(mut a)
	}
}

// is_shut_down reports whether `shutdown` has run.
pub fn (a &App) is_shut_down() bool {
	return a.s.shut_down
}

// set_runner sets the function `run` calls.
pub fn (mut a App) set_runner(f AppRunner) &App {
	a.s.runner = f
	return a
}

// is_building_plugins reports whether a plugin's `build` is running.
pub fn (a &App) is_building_plugins() bool {
	return a.s.plugin_build_depth > 0
}

// plugins_state returns where the app is in the plugin lifecycle; while
// adding, it asks each plugin whether it is ready.
pub fn (mut a App) plugins_state() PluginsState {
	if a.s.plugins_state != .adding {
		return a.s.plugins_state
	}
	for e in a.s.plugin_registry {
		if !e.ready(a) {
			return .adding
		}
	}
	return .ready
}

// finish runs `finish` on every plugin, in the order they were added. A
// plugin may add plugins in `finish`; they are built at once and finished
// in turn. While a plugin's `finish` runs, it is not in the registry, as in
// Bevy.
pub fn (mut a App) finish() {
	a.each_plugin(fn (e &PluginEntry, mut a App) {
		e.finish(mut a)
	})
	a.s.plugins_state = .finished
}

// cleanup runs `cleanup` on every plugin, in the order they were added.
pub fn (mut a App) cleanup() {
	a.each_plugin(fn (e &PluginEntry, mut a App) {
		e.cleanup(mut a)
	})
	a.s.plugins_state = .cleaned
}

// each_plugin calls `f` on each registered plugin with the plugin taken
// out of the registry (Bevy's "hokey pokey"), so `get_added_plugins` does
// not see the plugin whose method is running.
fn (mut a App) each_plugin(f fn (e &PluginEntry, mut a App)) {
	for i := 0; i < a.s.plugin_registry.len; i++ {
		e := a.s.plugin_registry[i]
		a.s.plugin_registry[i] = PluginEntry{
			key:  'HokeyPokey'
			name: 'HokeyPokey'
		}
		f(&e, mut a)
		a.s.plugin_registry[i] = e
	}
}

// add_plugins adds a plugin, a function plugin, a `PluginGroup` or a
// `PluginGroupBuilder`, building each plugin at once. Bevy's tuples of
// plugins become repeated calls, which chain. It panics when a unique
// plugin is added twice, or after `finish` or `cleanup`.
pub fn (mut a App) add_plugins[P](plugin P) &App {
	// The body of `try_add_plugins`, not a call to it: one specialisation
	// per plugin type, not two.
	$if P is PluginGroupBuilder {
		a.check_plugins_can_be_added() or { panic(err) }
		plugin.finish(mut a)
	} $else $if P is PluginGroup {
		a.check_plugins_can_be_added() or { panic(err) }
		plugin.build().finish(mut a)
	} $else {
		a.add_plugin_entry(plugin_entry(plugin))
	}
	return a
}

// add_plugin_entry is `add_plugins` for one erased plugin: the check, the
// add and the two panics, kept out of the generic function so that they are
// compiled once.
fn (mut a App) add_plugin_entry(e PluginEntry) {
	a.check_plugins_can_be_added() or { panic(err) }
	a.add_new_entry(e) or { panic(err) }
}

// try_add_plugins is `add_plugins` returning the error instead of
// panicking.
pub fn (mut a App) try_add_plugins[P](plugin P) ! {
	a.check_plugins_can_be_added()!
	$if P is PluginGroupBuilder {
		plugin.finish(mut a)
	} $else $if P is PluginGroup {
		plugin.build().finish(mut a)
	} $else {
		a.add_new_entry(plugin_entry(plugin))!
	}
}

// check_plugins_can_be_added fails once the app has finished its plugins.
fn (mut a App) check_plugins_can_be_added() ! {
	state := a.plugins_state()
	if state == .cleaned || state == .finished {
		return error('Plugins cannot be added after App::cleanup() or App::finish() has been called.')
	}
}

// add_new_entry is `add_entry` with the error of `add_plugins`.
fn (mut a App) add_new_entry(e PluginEntry) ! {
	a.add_entry(e) or {
		return error('Error adding plugin ${e.name}: : plugin was already added in application')
	}
}

// add_entry builds plugin `e` and registers it (Bevy's `add_boxed_plugin`).
// The plugin's place in the registry is reserved first, so plugins it adds
// come after it; it counts as added only once its `build` has returned.
fn (mut a App) add_entry(e PluginEntry) ! {
	logger.debug('added plugin: ${e.name}')
	if e.unique && e.key in a.s.plugin_names {
		return error('duplicate plugin ${e.name}')
	}
	index := a.s.plugin_registry.len
	a.s.plugin_registry << PluginEntry{
		key:  'PlaceholderPlugin'
		name: 'PlaceholderPlugin'
	}
	a.s.plugin_build_depth++
	e.build(mut a)
	a.s.plugin_names[e.key] = true
	a.s.plugin_build_depth--
	a.s.plugin_registry[index] = e
}

// is_plugin_added reports whether a plugin of type `P` was added; during
// its own `build`, a plugin is not yet added.
pub fn (a &App) is_plugin_added[P]() bool {
	return type_idx_key(typeof[P]().idx) in a.s.plugin_names
}

// get_added_plugins returns the added plugins of type `P`, oldest first.
pub fn (a &App) get_added_plugins[P]() []&P {
	mut out := []&P{}
	for e in a.s.plugin_registry {
		if p := e.downcast[P]() {
			out << p
		}
	}
	return out
}

// plugin_names returns the names of the registered plugins, in the order
// they were added (Bevy's `plugin_registry[i].name()`).
pub fn (a &App) plugin_names() []string {
	return a.s.plugin_registry.map(it.name)
}

// add_systems adds systems to schedule `label`, creating the schedule if
// it does not exist.
pub fn (mut a App) add_systems(label ecs.ScheduleLabel, configs ...ecs.IntoSystemConfigs) &App {
	mut ss := a.schedules()
	ss.add_systems(label, ...configs)
	return a
}

// register_type registers component `T` for reflection (Bevy's
// `App::register_type`), so scenes and BRP can read and write it.
pub fn (mut a App) register_type[T]() &App {
	a.s.world.register_reflect[T]()
	return a
}

// register_resource_type registers resource `T` for reflection.
pub fn (mut a App) register_resource_type[T]() &App {
	a.s.world.register_reflect_resource[T]()
	return a
}

// add_observer adds an observer (Bevy's `App::add_observer`).
pub fn (mut a App) add_observer(o ecs.ObserverConfig) &App {
	a.s.world.add_observer(o)
	return a
}

// configure_sets configures sets in schedule `label`, creating the
// schedule if it does not exist.
pub fn (mut a App) configure_sets(label ecs.ScheduleLabel, configs ...ecs.IntoSetConfigs) &App {
	mut ss := a.schedules()
	ss.configure_sets(label, ...configs)
	return a
}

// add_schedule adds or replaces a schedule.
pub fn (mut a App) add_schedule(s &ecs.Schedule) &App {
	a.s.world.add_schedule(s)
	return a
}

// init_schedule creates schedule `label` if it does not exist.
pub fn (mut a App) init_schedule(label ecs.ScheduleLabel) &App {
	mut ss := a.schedules()
	ss.entry(label)
	return a
}

// get_schedule returns schedule `label`, if it exists.
pub fn (mut a App) get_schedule(label ecs.ScheduleLabel) ?&ecs.Schedule {
	ss := a.schedules()
	return ss.get(label)
}

// schedules returns the world's `Schedules` resource, without marking it
// changed.
fn (mut a App) schedules() &ecs.Schedules {
	return a.s.world.schedules()
}

// insert_resource inserts or replaces resource `value`.
pub fn (mut a App) insert_resource[H](value H) &App {
	a.s.world.insert_resource(value)
	return a
}

// init_resource inserts resource `H` with its default (or `from_world`)
// value, unless it exists.
pub fn (mut a App) init_resource[H]() &App {
	a.s.world.init_resource[H]()
	return a
}

// add_message registers message type `M`: its `Messages[M]` resource and
// the system that swaps its buffers each frame.
pub fn (mut a App) add_message[M]() &App {
	a.s.world.add_message[M]()
	return a
}

// run_once is the default runner: it waits until every plugin is ready,
// finishes and cleans them up, runs one update, shuts the app down and
// returns the exit the update asked for, or success.
pub fn run_once(mut a App) AppExit {
	defer {
		a.shutdown()
	}
	for a.plugins_state() == .adding {
	}
	a.finish()
	a.cleanup()
	a.update()
	return a.should_exit() or { AppExit.success() }
}
