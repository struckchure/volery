// hello_world (Bevy's `examples/hello_world.rs`): one Startup system that logs
// "Hello, World!".
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.log as vlog

const log = vlog.target('hello_world')

struct HelloWorldSystem {}

fn (mut s HelloWorldSystem) run() ! {
	log.info('Hello, World!')
}

fn main() {
	mut a := app.App.new()
	a.add_systems(app.startup, ecs.system(HelloWorldSystem{})).run()
}
