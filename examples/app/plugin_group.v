// plugin_group is Bevy's `examples/app/plugin_group.rs`: a custom plugin
// group adds its plugins together.
//
// Bevy's runs forever; the port exits after three frames, so its output can
// be checked.
import volery
import volery.app
import volery.ecs
import volery.log as vlog

const log = vlog.target('plugin_group')

fn main() {
	mut a := app.App.new()
	// Two PluginGroups that are included with Volery are DefaultPlugins and
	// MinimalPlugins
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(
		// Adding a plugin group adds all plugins in the group by default
		HelloWorldPlugins{})
		.add_systems(
		// You can also modify a PluginGroup (such as disabling plugins) like
		// this:
		// .add_plugins(HelloWorldPlugins{}.build().disable[PrintWorldPlugin]())
		// Not in Bevy: stop after three frames.
		app.update, ecs.system(ExitAfterThreeFrames{}))
		.run()
}

// HelloWorldPlugins is a group of plugins that produce the "hello world"
// behavior.
pub struct HelloWorldPlugins {}

// build returns the group's plugins.
pub fn (g HelloWorldPlugins) build() app.PluginGroupBuilder {
	return app.PluginGroupBuilder.start[HelloWorldPlugins]()
		.add(PrintHelloPlugin{})
		.add(PrintWorldPlugin{})
}

struct PrintHelloPlugin {}

fn (p PrintHelloPlugin) build(mut a app.App) {
	a.add_systems(app.update, ecs.system(PrintHelloSystem{}))
}

struct PrintHelloSystem {}

fn (mut s PrintHelloSystem) run() ! {
	log.info('hello')
}

struct PrintWorldPlugin {}

fn (p PrintWorldPlugin) build(mut a app.App) {
	a.add_systems(app.update, ecs.system(PrintWorldSystem{}))
}

struct PrintWorldSystem {}

fn (mut s PrintWorldSystem) run() ! {
	log.info('world')
}

struct ExitAfterThreeFrames {
mut:
	frames int
	exits  ecs.MessageWriter[app.AppExit]
}

fn (mut s ExitAfterThreeFrames) run() ! {
	s.frames++
	if s.frames == 3 {
		s.exits.write(app.AppExit.success())
	}
}
