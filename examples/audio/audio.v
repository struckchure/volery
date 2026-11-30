// audio: Bevy's `examples/audio/audio.rs`, adapted: it plays the generated
// tone assets/fixtures/audio/sine440.ogg once (Bevy plays
// "sounds/Windless Slopes.ogg", which Volery does not ship). By default it
// renders the sound offline through the production mixer, prints its
// statistics and exits, with no audio device; VOLERY_AUDIO_DEVICE=1 plays
// it on the default playback device and exits once it has finished.
import os
import math
import time
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.audio
import volery.pkg.ecs

struct Setup {
mut:
	commands ecs.Commands
	server   ecs.Res[asset.AssetServer]
}

fn (mut s Setup) run() ! {
	s.commands.spawn(audio.AudioPlayer.new(s.server.get().load[audio.AudioSource]('fixtures/audio/sine440.ogg')))
}

// sink_state returns whether the player has a sink yet and whether it is
// empty (finished).
fn sink_state(mut a app.App) (bool, bool) {
	mut w := a.world_mut()
	for item in w.entities_with[audio.AudioSink]() {
		return true, item.component.empty()
	}
	return false, false
}

// clip_frames returns the loaded clip's length in frames.
fn clip_frames(a &app.App) int {
	assets := a.world().resource[asset.Assets[audio.AudioSource]]()
	for id in assets.ids() {
		if src := assets.get(id) {
			return src.frames
		}
	}
	return 0
}

fn main() {
	device := os.getenv('VOLERY_AUDIO_DEVICE') == '1'
	mut a := app.App.new()
	a.add_plugins(app.TaskPoolPlugin{})
		.add_plugins(asset.AssetPlugin{})
		.add_plugins(audio.AudioPlugin{
			backend: if device { .device } else { .manual }
		})
	a.add_systems(app.startup, ecs.system(Setup{}))
	// This program drives `update` itself, so it shuts the app down itself
	// (closing the audio device) on every path.
	defer {
		a.shutdown()
	}
	mut m := a.world().resource[audio.AudioOutput]().mixer
	mut chunk := []f32{len: 1024 * 2}
	mut frames := 0
	mut peak := f64(0)
	mut sum := f64(0)
	start := time.now()
	for {
		a.update()
		started, finished := sink_state(mut a)
		if finished {
			break
		}
		if device {
			if m.output_state() == .disabled {
				eprintln('audio: no playback device; nothing played')
				a.shutdown()
				exit(1)
			}
		} else if started {
			m.render(mut chunk)
			for x in chunk {
				peak = math.max(peak, math.abs(f64(x)))
				sum += f64(x) * f64(x)
			}
			frames += 1024
		}
		if time.since(start) > 10 * time.second {
			eprintln('audio: the sound did not finish within 10 s')
			a.shutdown()
			exit(1)
		}
		time.sleep(if device { 10 * time.millisecond } else { time.millisecond })
	}
	if device {
		println('Played sine440.ogg once on the `${m.device_driver()}` audio driver in ${time.since(start).milliseconds()} ms.')
	} else {
		// The renders end with silence after the clip; RMS covers the clip.
		n := clip_frames(a)
		println('Rendered sine440.ogg offline: ${n} frames at ${m.config.sample_rate} Hz in ${frames / 1024} callbacks, peak ${peak:.4f}, RMS ${math.sqrt(sum / f64(2 * n)):.4f}.')
	}
}
