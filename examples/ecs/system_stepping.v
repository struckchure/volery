// system_stepping: Bevy's `examples/ecs/system_stepping.rs`, adapted to a
// scripted sequence of step and continue actions.
import volery.pkg.app
import volery.pkg.ecs

struct UpdateOne {}

fn (mut s UpdateOne) run() ! {
	println('    update_system_one')
}

struct UpdateTwo {}

fn (mut s UpdateTwo) run() ! {
	println('    update_system_two')
}

struct UpdateThree {}

fn (mut s UpdateThree) run() ! {
	println('    update_system_three')
}

fn frame(mut a app.App, label string) {
	println(label)
	a.update()
}

fn main() {
	mut a := app.App.new()
	a.add_systems(app.update, ecs.chain([
		ecs.IntoSystemConfigs(ecs.system(UpdateOne{})),
		ecs.system(UpdateTwo{}),
		ecs.system(UpdateThree{}),
	]))
	frame(mut a, 'Stepping disabled, all systems run:')
	mut w := a.world_mut()
	mut st := ecs.Stepping.new()
	st.add_schedule(app.update)
	st.enable()
	w.set_stepping(st)
	frame(mut a, 'Stepping enabled, no systems run:')
	w.stepping().step_frame()
	frame(mut a, 'step_frame runs one system:')
	w.stepping().continue_frame()
	frame(mut a, 'continue_frame runs the rest of the frame:')
	w.stepping().always_run[UpdateTwo](app.update)
	frame(mut a, 'always_run lets UpdateTwo run while stepping:')
	w.stepping().set_breakpoint[UpdateThree](app.update)
	w.stepping().continue_frame()
	frame(mut a, 'continue_frame stops at the breakpoint:')
	w.stepping().disable()
	frame(mut a, 'Stepping disabled again:')
}
