// spatial_audio_3d: Bevy's `examples/audio/spatial_audio_3d.rs`, adapted.
// A looping sound circles a `SpatialListener` (ears 4 apart) at radius 3;
// Space toggles the emitter's movement, the arrow keys move the listener,
// M toggles mute. Changes from Bevy:
// - audio only: Bevy's 3D scene (emitter sphere, ear cubes, light, camera
//   and instruction text) is left out, so the example runs headless like
//   the other audio ports; the positions and per-ear levels are printed
//   every 10 frames instead;
// - the sound is a generated 2 s, 440 Hz tone (`audio.Pitch`); Bevy plays
//   "sounds/Windless Slopes.ogg", which Volery does not ship;
// - the key presses are scripted (see `script`);
// - by default it renders offline through the production mixer, one
//   1024-frame callback per frame, and `t` is the rendered time, so the
//   output is the same on every run; VOLERY_AUDIO_DEVICE=1 plays it on the
//   default playback device in real time instead.
import os
import math
import time
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.audio
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.transform

const callback_frames = 1024

const sample_rate = 48000

const frame_secs = f32(callback_frames) / sample_rate

const frames = 160

// script is the held keys, by frame range: [first, last, key].
const script = [
	[40, 49, int(input.KeyCode.arrow_right)],
	[60, 60, int(input.KeyCode.space)], // stop the emitter
	[70, 89, int(input.KeyCode.arrow_up)],
	[100, 100, int(input.KeyCode.space)], // move it again
	[120, 120, int(input.KeyCode.key_m)], // mute
	[140, 140, int(input.KeyCode.key_m)], // unmute
]

// Emitter circles the listener (Bevy's, with its `Stopwatch`).
struct Emitter {
mut:
	elapsed f32
	paused  bool
}

@[volery.ecs.Bundle]
struct EmitterBundle {
	place    transform.Transform
	emitter  Emitter
	player   audio.AudioPlayer
	settings audio.PlaybackSettings
}

@[volery.ecs.Bundle]
struct ListenerBundle {
	place    transform.Transform
	listener audio.SpatialListener
}

struct Setup {
mut:
	commands ecs.Commands
	sources  ecs.ResMut[asset.Assets[audio.AudioSource]]
}

fn (mut s Setup) run() ! {
	// Space between the two ears.
	gap := f32(4)
	src := audio.Pitch.new(440, 2 * time.second).source()!
	s.commands.spawn(EmitterBundle{
		place:    transform.from_xyz(0, 0, 0)
		player:   audio.AudioPlayer.new(s.sources.get_mut().add(src))
		settings: audio.PlaybackSettings.looping().with_spatial(true)
	})
	s.commands.spawn(ListenerBundle{
		place:    transform.from_xyz(0, 0, 0)
		listener: audio.SpatialListener.new(gap)
	})
}

struct MovingEmitterItem {
mut:
	tf      &transform.Transform
	emitter &Emitter
}

struct UpdatePositions {
mut:
	emitters ecs.Query[MovingEmitterItem]
	keys     ecs.Res[input.ButtonInput[input.KeyCode]]
}

fn (mut s UpdatePositions) run() ! {
	for mut row in s.emitters.iter_mut() {
		if s.keys.get().just_pressed(.space) {
			row.emitter.paused = !row.emitter.paused
		}
		if !row.emitter.paused {
			row.emitter.elapsed += frame_secs
			row.tf.translation.x = f32(math.sin(row.emitter.elapsed)) * 3
			row.tf.translation.z = f32(math.cos(row.emitter.elapsed)) * 3
		}
	}
}

struct ListenerItem {
	listener ecs.With[audio.SpatialListener]
mut:
	tf &transform.Transform
}

struct UpdateListener {
mut:
	listeners ecs.Query[ListenerItem]
	keys      ecs.Res[input.ButtonInput[input.KeyCode]]
}

fn (mut s UpdateListener) run() ! {
	mut row := s.listeners.single_mut() or { return }
	speed := f32(2)
	keys := s.keys.get()
	if keys.pressed(.arrow_right) {
		row.tf.translation.x += speed * frame_secs
	}
	if keys.pressed(.arrow_left) {
		row.tf.translation.x -= speed * frame_secs
	}
	if keys.pressed(.arrow_down) {
		row.tf.translation.z += speed * frame_secs
	}
	if keys.pressed(.arrow_up) {
		row.tf.translation.z -= speed * frame_secs
	}
}

struct SinkItem {
mut:
	sink &audio.SpatialAudioSink
}

struct Mute {
mut:
	sinks ecs.Query[SinkItem]
	keys  ecs.Res[input.ButtonInput[input.KeyCode]]
}

fn (mut s Mute) run() ! {
	if s.keys.get().just_pressed(.key_m) {
		for mut row in s.sinks.iter_mut() {
			row.sink.toggle_mute()
		}
	}
}

fn main() {
	device := os.getenv('VOLERY_AUDIO_DEVICE') == '1'
	mut a := app.App.new()
	a.add_plugins(app.TaskPoolPlugin{})
		.add_plugins(asset.AssetPlugin{})
		.add_plugins(transform.TransformPlugin{})
		.add_plugins(audio.AudioPlugin{
			backend: if device { .device } else { .manual }
		})
	a.insert_resource(input.ButtonInput[input.KeyCode]{})
	a.add_systems(app.startup, ecs.system(Setup{}))
	a.add_systems(app.update, ecs.group([ecs.system(UpdatePositions{}), ecs.system(UpdateListener{}),
		ecs.system(Mute{})]))
	// This program drives `update` itself, so it shuts the app down itself
	// (closing the audio device) on every path.
	defer {
		a.shutdown()
	}
	mut m := a.world().resource[audio.AudioOutput]().mixer
	mut chunk := []f32{len: callback_frames * 2}
	mut sum_l := f64(0)
	mut sum_r := f64(0)
	mut n := 0
	for i in 0 .. frames {
		mut w := a.world_mut()
		mut keys := w.resource_mut[input.ButtonInput[input.KeyCode]]()
		for s in script {
			if i >= s[0] && i <= s[1] {
				keys.get_mut().press(unsafe { input.KeyCode(s[2]) })
			} else if i == s[1] + 1 {
				keys.get_mut().release(unsafe { input.KeyCode(s[2]) })
			}
		}
		a.update()
		w = a.world_mut()
		keys = w.resource_mut[input.ButtonInput[input.KeyCode]]()
		keys.get_mut().clear()
		if device {
			if m.output_state() == .disabled {
				eprintln('audio: no playback device; nothing played')
				a.shutdown()
				exit(1)
			}
			time.sleep(time.second * callback_frames / sample_rate)
			continue
		}
		m.render(mut chunk)
		for f in 0 .. callback_frames {
			sum_l += f64(chunk[2 * f]) * f64(chunk[2 * f])
			sum_r += f64(chunk[2 * f + 1]) * f64(chunk[2 * f + 1])
		}
		n += callback_frames
		if i % 10 == 9 {
			report(mut a, i, math.sqrt(sum_l / n), math.sqrt(sum_r / n))
			sum_l, sum_r, n = 0, 0, 0
		}
	}
}

// report prints the emitter and ear positions (scaled) and the last 10
// frames' RMS per ear.
fn report(mut a app.App, i int, l f64, r f64) {
	mut w := a.world_mut()
	for item in w.entities_with[audio.SpatialAudioSink]() {
		s := item.component
		e := s.emitter_position()
		le, re := s.ears_position()
		println('frame ${i + 1:3}: emitter (${e.x:5.2f}, ${e.z:5.2f}), ears (${le.x:5.2f}, ${le.z:5.2f}) (${re.x:5.2f}, ${re.z:5.2f}), RMS left ${l:.4f} right ${r:.4f}${if s.is_muted() {
			', muted'
		} else {
			''
		}}')
	}
}
