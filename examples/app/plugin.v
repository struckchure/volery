// plugin is Bevy's `examples/app/plugin.rs`: a custom plugin with
// configuration that logs a message every `wait_duration`.
//
// Bevy's runs forever on the wall clock. The port advances time by a fixed
// 1/60 s per frame (`TimeUpdateStrategy`) and exits after the third message,
// so its output is the same on every run.
import time
import volery
import volery.app
import volery.ecs
import volery.log as vlog
import volery.time as vtime

const log = vlog.target('plugin')

// PrintMessagePlugin prints `message` every `wait_duration`.
struct PrintMessagePlugin {
	// Put your plugin configuration here
	wait_duration time.Duration
	message       string
}

// build sets up the plugin.
fn (p PrintMessagePlugin) build(mut a app.App) {
	state := PrintMessageState{
		message: p.message
		timer:   vtime.new_timer(p.wait_duration, .repeating)
	}
	a.insert_resource(state)
		.add_systems(app.update, ecs.system(PrintMessageSystem{}))
}

struct PrintMessageState {
	message string
mut:
	timer vtime.Timer
	// Not in Bevy: how many times the message was printed.
	printed int
}

struct PrintMessageSystem {
mut:
	state ecs.ResMut[PrintMessageState]
	time  ecs.Res[vtime.Time[vtime.Empty]]
	exits ecs.MessageWriter[app.AppExit]
}

fn (mut s PrintMessageSystem) run() ! {
	mut state := s.state.get_mut()
	if state.timer.tick(s.time.get().delta()).is_finished() {
		log.info(state.message)
		// Not in Bevy: stop after the third message.
		state.printed++
		if state.printed == 3 {
			s.exits.write(app.AppExit.success())
		}
	}
}

fn main() {
	mut a := app.App.new()
	// plugins are registered as part of the "app building" process
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(PrintMessagePlugin{
			wait_duration: time.second
			message:       'This is an example plugin'
		})
		.insert_resource(
		// Not in Bevy: fixed time steps, for the same output on every run.
		vtime.TimeUpdateStrategy(vtime.ManualDuration{time.second / 60}))
		.run()
}
