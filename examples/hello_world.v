// hello_world is Bevy's `examples/hello_world.rs`: one Startup system that
// logs "Hello, World!".
//
// As in Bevy, it prints nothing: the app has no `LogPlugin`, so no logger
// is installed and `info` is dropped.
import volery.app
import volery.ecs
import volery.log as vlog

const log = vlog.target('hello_world')

struct HelloWorldSystem {}

fn (mut s HelloWorldSystem) run() ! {
	log.info('Hello, World!')
}

fn main() {
	mut a := app.App.new()
	a.add_systems(app.startup, ecs.system(HelloWorldSystem{})).run()
}
