module app

import volery.pkg.ecs

// `App.add_shutdown_hook` / `App.shutdown` and the runners that call it
// (audio first slice, T10d). Not a Bevy port: Bevy releases devices with
// `Drop`.

@[heap]
struct Calls {
mut:
	log []string
}

fn record(mut c Calls, name string) fn (mut a App) {
	return fn [mut c, name] (mut a App) {
		c.log << name
	}
}

fn test_hooks_run_once_in_reverse_order() {
	mut c := &Calls{}
	mut a := App.new()
	a.add_shutdown_hook('first', record(mut c, 'first'))!
	a.add_shutdown_hook('second', record(mut c, 'second'))!
	assert !a.is_shut_down()
	a.shutdown()
	a.shutdown()
	assert a.is_shut_down()
	assert c.log == ['second', 'first']
}

fn test_duplicate_and_empty_keys_fail() {
	mut c := &Calls{}
	mut a := App.new()
	a.add_shutdown_hook('audio', record(mut c, 'a'))!
	a.add_shutdown_hook('audio', record(mut c, 'b')) or {
		assert err.msg().contains('already registered')
		a.add_shutdown_hook('', record(mut c, 'c')) or {
			a.shutdown()
			assert c.log == ['a']
			return
		}
	}
	assert false
}

fn test_no_hooks_after_shutdown_or_finish() {
	mut c := &Calls{}
	mut a := App.new()
	a.shutdown()
	a.add_shutdown_hook('late', record(mut c, 'late')) or {
		mut b := App.new()
		b.finish()
		b.add_shutdown_hook('late', record(mut c, 'late')) or { return }
	}
	assert false
}

struct HookPlugin {
mut:
	c &Calls = unsafe { nil }
}

fn (p HookPlugin) build(mut a App) {
	mut c := p.c
	a.add_shutdown_hook('hook_plugin', fn [mut c] (mut a App) {
		// The world is intact when hooks run.
		c.log << 'shutdown frames=${a.world().resource[FrameCount]().count}'
	}) or { panic(err) }
}

fn (mut p HookPlugin) cleanup(mut _ App) {
	p.c.log << 'cleanup'
}

struct CountUpdates {
mut:
	c ecs.ResMut[UpdateCount]
}

struct UpdateCount {
mut:
	n int
}

fn (mut s CountUpdates) run() ! {
	mut c := s.c.get_mut()
	c.n++
}

fn test_default_runner_shuts_down_after_its_update() {
	mut c := &Calls{}
	mut a := App.new()
	a.add_plugins(FrameCountPlugin{})
	a.add_plugins(HookPlugin{
		c: c
	})
	exit := a.run()
	assert exit.is_success()
	// Plugin cleanup is startup cleanup; shutdown comes after the update.
	assert c.log == ['cleanup', 'shutdown frames=1']
}

fn test_rerun_keeps_updating_but_hooks_run_once() {
	mut c := &Calls{}
	mut a := App.new()
	a.add_plugins(FrameCountPlugin{})
	a.add_plugins(HookPlugin{
		c: c
	})
	a.set_runner(fn (mut a App) AppExit {
		a.update()
		return AppExit.success()
	})
	a.run()
	a.set_runner(fn (mut a App) AppExit {
		a.update()
		return AppExit.success()
	})
	a.run()
	assert a.world().resource[FrameCount]().count == 2
	assert c.log == ['shutdown frames=1']
}

fn test_run_shuts_down_after_a_custom_runner() {
	mut c := &Calls{}
	mut a := App.new()
	a.add_shutdown_hook('x', record(mut c, 'x'))!
	a.set_runner(fn [mut c] (mut a App) AppExit {
		c.log << 'runner'
		return AppExit.error()
	})
	exit := a.run()
	assert !exit.is_success()
	assert c.log == ['runner', 'x']
}

fn test_schedule_runner_once_shuts_down() {
	mut c := &Calls{}
	mut a := App.new()
	a.add_plugins(ScheduleRunnerPlugin.run_once())
	a.init_resource[UpdateCount]()
	a.add_systems(update, ecs.system(CountUpdates{}))
	a.add_shutdown_hook('x', fn [mut c] (mut a App) {
		c.log << 'x updates=${a.world().resource[UpdateCount]().n}'
	})!
	a.run()
	assert c.log == ['x updates=1']
}

struct ExitAfterTwo {
mut:
	c    ecs.ResMut[UpdateCount]
	exit ecs.MessageWriter[AppExit]
}

fn (mut s ExitAfterTwo) run() ! {
	mut c := s.c.get_mut()
	c.n++
	if c.n == 2 {
		s.exit.write(AppExit.error())
	}
}

fn test_schedule_runner_loop_shuts_down_on_exit() {
	mut c := &Calls{}
	mut a := App.new()
	a.add_plugins(ScheduleRunnerPlugin{})
	a.init_resource[UpdateCount]()
	a.add_systems(update, ecs.system(ExitAfterTwo{}))
	a.add_shutdown_hook('x', fn [mut c] (mut a App) {
		c.log << 'x updates=${a.world().resource[UpdateCount]().n}'
	})!
	exit := a.run()
	assert !exit.is_success()
	assert c.log == ['x updates=2']
}

fn test_direct_update_callers_shut_down_explicitly() {
	mut c := &Calls{}
	mut a := App.new()
	a.add_shutdown_hook('x', record(mut c, 'x'))!
	a.update()
	a.update()
	assert c.log == []
	a.shutdown()
	assert c.log == ['x']
}
