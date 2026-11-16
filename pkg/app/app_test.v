module app

import volery.pkg.ecs

// Ports of `bevy_app/src/app.rs` tests (T11a). Bevy's `#[should_panic]`
// tests check the error of the `try_` form, or record what the plugin saw,
// since a panic ends a V test process.

struct PluginA {}

fn (p PluginA) build(mut _ App) {}

struct PluginB {}

fn (p PluginB) build(mut _ App) {}

struct PluginC[T] {
	value T
}

fn (p PluginC[T]) build(mut _ App) {}

struct PluginD {}

fn (p PluginD) build(mut _ App) {}

fn (p PluginD) is_unique() bool {
	return false
}

// PluginE records whether PluginA was added when it finished (Bevy's
// PluginE panics if it was).
struct PluginE {
mut:
	saw_a &bool = unsafe { nil }
}

fn (p PluginE) build(mut _ App) {}

fn (mut p PluginE) finish(mut a App) {
	unsafe {
		*p.saw_a = a.is_plugin_added[PluginA]()
	}
}

struct PluginF {
mut:
	checks &int = unsafe { nil }
}

fn (p PluginF) build(mut _ App) {}

fn (mut p PluginF) finish(mut a App) {
	assert a.is_plugin_added[PluginA]() == (a.get_added_plugins[PluginA]().len > 0)
	unsafe {
		*p.checks += 1
	}
}

fn (mut p PluginF) cleanup(mut a App) {
	assert a.is_plugin_added[PluginA]() == (a.get_added_plugins[PluginA]().len > 0)
	unsafe {
		*p.checks += 1
	}
}

struct PluginG {}

fn (p PluginG) build(mut _ App) {}

fn (p PluginG) finish(mut a App) {
	a.add_plugins(PluginB{})
}

// app.rs:1693
fn test_can_add_two_plugins() {
	mut a := App.new()
	a.add_plugins(PluginA{}).add_plugins(PluginB{})
	assert a.is_plugin_added[PluginA]()
	assert a.is_plugin_added[PluginB]()
}

// app.rs:1699
fn test_cant_add_twice_the_same_plugin() {
	mut a := App.new()
	a.add_plugins(PluginA{})
	a.try_add_plugins(PluginA{}) or {
		assert err.msg() == 'Error adding plugin app.PluginA: : plugin was already added in application'
		return
	}
	assert false
}

// app.rs:1704
fn test_can_add_twice_the_same_plugin_with_different_type_param() {
	mut a := App.new()
	a.add_plugins(PluginC[int]{0}).add_plugins(PluginC[bool]{true})
}

// app.rs:1709
fn test_can_add_twice_the_same_plugin_not_unique() {
	mut a := App.new()
	a.add_plugins(PluginD{}).add_plugins(PluginD{})
	assert a.get_added_plugins[PluginD]().len == 2
}

struct InnerPlugin {}

fn (p InnerPlugin) build(mut _ App) {}

// PluginRun records whether `run` would panic inside its build.
struct PluginRun {
mut:
	building &bool = unsafe { nil }
}

fn (p PluginRun) build(mut a App) {
	a.add_plugins(InnerPlugin{})
	unsafe {
		*p.building = a.is_building_plugins()
	}
}

// app.rs:1715. Bevy's `run()` panics with "App::run() was called while a
// plugin was building."; this checks the condition `run` panics on.
fn test_cant_call_app_run_from_plugin_build() {
	mut building := false
	mut a := App.new()
	a.add_plugins(PluginRun{
		building: &building
	})
	assert building
	assert !a.is_building_plugins()
}

struct AComp {}

struct SpawnA {
mut:
	commands ecs.Commands
}

fn (mut s SpawnA) run() ! {
	s.commands.spawn(AComp{})
}

struct SpawnA2 {
mut:
	commands ecs.Commands
}

fn (mut s SpawnA2) run() ! {
	s.commands.spawn(AComp{})
}

struct QAComp {
	a &AComp
}

const enter_main_menu = ecs.schedule_label('EnterMainMenu')

// app.rs:1744
fn test_add_systems_should_create_schedule_if_it_does_not_exist() {
	mut a := App.new()
	a.add_systems(enter_main_menu, ecs.system(SpawnA{}), ecs.system(SpawnA2{}))
	mut w := a.world_mut()
	w.run_schedule(enter_main_menu)
	q := w.query[QAComp]()
	assert q.count(w) == 2
}

// app.rs:1754. Bevy's PluginE panics in `finish` because PluginA is added.
fn test_is_plugin_added_works_during_finish() {
	mut saw_a := false
	mut a := App.new()
	a.add_plugins(PluginA{})
	a.add_plugins(PluginE{
		saw_a: &saw_a
	})
	a.finish()
	assert saw_a
}

// app.rs:1762
fn test_get_added_plugins_works_during_finish_and_cleanup() {
	mut checks := 0
	mut a := App.new()
	a.add_plugins(PluginA{})
	a.add_plugins(PluginF{
		checks: &checks
	})
	a.finish()
	a.cleanup()
	assert checks == 2
}

// app.rs:1770
fn test_adding_plugin_works_during_finish() {
	mut a := App.new()
	a.add_plugins(PluginA{})
	a.add_plugins(PluginG{})
	a.finish()
	assert a.plugin_names() == ['app.MainSchedulePlugin', 'app.PluginA', 'app.PluginG', 'app.PluginB']
}

struct Foo {}

struct Bar {}

fn (b Bar) build(mut _ App) {}

fn (f Foo) build(mut a App) {
	a.add_plugins(Bar{})
	assert !a.is_plugin_added[Foo]()
	assert a.is_plugin_added[Bar]()
}

// app.rs:2046
fn test_plugin_should_not_be_added_during_build_time() {
	mut a := App.new()
	a.add_plugins(Foo{})
	assert a.is_plugin_added[Foo]()
}

// A function is a plugin (Bevy's `impl<T: Fn(&mut App)> Plugin for T`).
fn fn_plugin(mut a App) {
	a.insert_resource(Counter{7})
}

struct Counter {
	n int
}

fn test_function_plugin() {
	mut a := App.new()
	a.add_plugins(fn_plugin)
	assert a.world().resource[Counter]().n == 7
	a.try_add_plugins(fn_plugin) or { return }
	assert false
}

// A plugin's `name()` replaces the type name.
struct NamedPlugin {}

fn (p NamedPlugin) build(mut _ App) {}

fn (p NamedPlugin) name() string {
	return 'my_named_plugin'
}

fn test_plugin_name_method() {
	mut a := App.new()
	a.add_plugins(NamedPlugin{})
	assert a.plugin_names().last() == 'my_named_plugin'
}

// Plugins cannot be added once the app has finished.
fn test_add_plugins_after_finish_fails() {
	mut a := App.new()
	a.finish()
	a.try_add_plugins(PluginA{}) or {
		assert err.msg() == 'Plugins cannot be added after App::cleanup() or App::finish() has been called.'
		return
	}
	assert false
}
