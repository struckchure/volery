// startup_system (Bevy's `examples/ecs/startup_system.rs`): Startup systems run
// once, before the first Update.
import volery.pkg.app
import volery.pkg.ecs

struct StartupSystem {}

fn (mut s StartupSystem) run() ! {
	println('startup system ran first')
}

struct NormalSystem {}

fn (mut s NormalSystem) run() ! {
	println('normal system ran second')
}

fn main() {
	mut a := app.App.new()
	a.add_systems(app.startup, ecs.system(StartupSystem{}))
		.add_systems(app.update, ecs.system(NormalSystem{}))
		.run()
}
