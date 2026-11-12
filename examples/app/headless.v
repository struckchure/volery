// headless is Bevy's `examples/app/headless.rs`: `ScheduleRunnerPlugin`
// runs an app without a window, once or in a loop.
//
// Bevy's second app loops forever at 60 fps; the port's stops after the
// count reaches 180 (three seconds), so the example ends and its output can
// be checked. Bevy's `bevy_window` feature check is left out: Volery has no
// window yet.
import time
import volery
import volery.app
import volery.ecs
import volery.log.plugin as log_plugin

struct HelloWorldSystem {}

fn (mut s HelloWorldSystem) run() ! {
	println('hello world')
}

// CounterState is Bevy's `Local<CounterState>`: plain fields of a system
// struct are its local state.
struct CounterState {
mut:
	count u32
}

struct Counter {
mut:
	state CounterState
	exits ecs.MessageWriter[app.AppExit]
}

fn (mut s Counter) run() ! {
	if s.state.count % 60 == 0 {
		println(s.state.count)
	}
	// Not in Bevy: stop after three seconds.
	if s.state.count == 180 {
		s.exits.write(app.AppExit.success())
	}
	s.state.count++
}

fn main() {
	// This app runs once
	mut once := app.App.new()
	once.add_plugins(volery.default_plugins().set(app.ScheduleRunnerPlugin.run_once()))
		.add_systems(app.update, ecs.system(HelloWorldSystem{}))
		.run()

	// This app loops at 60 fps
	mut looping := app.App.new()
	looping.add_plugins(volery.default_plugins()
		.set(app.ScheduleRunnerPlugin.run_loop(time.second / 60))
		.disable[
	// The log plugin can only be registered once globally, which means we
	// need to disable it here, because it was already registered with the
	// app that runs once.
	log_plugin.LogPlugin]())
		.add_systems(app.update, ecs.system(Counter{}))
		.run()
}
