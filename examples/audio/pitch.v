// pitch: Bevy's `examples/audio/pitch.rs`, adapted. Space plays a 1 s tone
// (`audio.Pitch`) at the current frequency, despawned when it ends
// (`PlaybackSettings.despawn()`); the up and down arrows move the
// frequency by a semitone. Changes from Bevy:
// - `Pitch` renders to an `AudioSource` asset (Bevy plays it as its own
//   `Decodable` asset type), so the count printed is of `AudioSource`s;
// - there is no window: the key presses are scripted (see `script`): the
//   220 Hz start, an octave up, then two semitones down;
// - by default it renders offline through the production mixer, one
//   1024-frame callback per frame, and prints each tone's level;
//   VOLERY_AUDIO_DEVICE=1 plays them on the default playback device.
import os
import math
import time
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.audio
import volery.pkg.ecs
import volery.pkg.input

const callback_frames = 1024

const sample_rate = 48000

// script is the key presses, by frame (a 1 s tone is about 47 frames).
const script = {
	0:   [input.KeyCode.space]
	60:  []input.KeyCode{len: 12, init: input.KeyCode.arrow_up}
	61:  [input.KeyCode.space]
	120: [input.KeyCode.arrow_down, input.KeyCode.arrow_down]
	121: [input.KeyCode.space]
}

struct PlayPitch {}

struct PitchFrequency {
mut:
	hz f32
}

struct Setup {
mut:
	commands ecs.Commands
}

fn (mut s Setup) run() ! {
	s.commands.insert_resource(PitchFrequency{220})
}

@[volery.ecs.Bundle]
struct Tone {
	player   audio.AudioPlayer
	settings audio.PlaybackSettings
}

struct PlayPitchSystem {
mut:
	sources   ecs.ResMut[asset.Assets[audio.AudioSource]]
	frequency ecs.Res[PitchFrequency]
	reader    ecs.MessageReader[PlayPitch]
	commands  ecs.Commands
}

fn (mut s PlayPitchSystem) run() ! {
	for _ in s.reader.read() {
		hz := s.frequency.get().hz
		println('playing pitch with frequency: ${hz:.2f}')
		src := audio.Pitch.new(hz, time.second).source()!
		mut sources := s.sources.get_mut()
		s.commands.spawn(Tone{
			player:   audio.AudioPlayer.new(sources.add(src))
			settings: audio.PlaybackSettings.despawn()
		})
		println('number of pitch assets: ${sources.len()}')
	}
}

struct KeyboardInputSystem {
mut:
	keys      ecs.Res[input.ButtonInput[input.KeyCode]]
	frequency ecs.ResMut[PitchFrequency]
	writer    ecs.MessageWriter[PlayPitch]
}

fn (mut s KeyboardInputSystem) run() ! {
	keys := s.keys.get()
	semitone := f32(math.pow(2, 1.0 / 12))
	// Several presses of one key in a frame are one press, as in Bevy; the
	// script presses the arrows on separate updates below.
	if keys.just_pressed(.arrow_up) {
		s.frequency.get_mut().hz *= semitone
	}
	if keys.just_pressed(.arrow_down) {
		s.frequency.get_mut().hz /= semitone
	}
	if keys.just_pressed(.space) {
		s.writer.write(PlayPitch{})
	}
}

// tones returns how many tones are playing or waiting to.
fn tones(mut a app.App) int {
	mut w := a.world_mut()
	return w.entities_with[audio.AudioPlayer]().len
}

fn main() {
	device := os.getenv('VOLERY_AUDIO_DEVICE') == '1'
	mut a := app.App.new()
	a.add_plugins(app.TaskPoolPlugin{})
		.add_plugins(asset.AssetPlugin{})
		.add_plugins(audio.AudioPlugin{
			backend: if device { .device } else { .manual }
		})
	a.add_message[PlayPitch]()
	a.insert_resource(input.ButtonInput[input.KeyCode]{})
	a.add_systems(app.startup, ecs.system(Setup{}))
	a.add_systems(app.update, ecs.chain([ecs.system(KeyboardInputSystem{}),
		ecs.system(PlayPitchSystem{})]))
	// This program drives `update` itself, so it shuts the app down itself
	// (closing the audio device) on every path.
	defer {
		a.shutdown()
	}
	mut m := a.world().resource[audio.AudioOutput]().mixer
	mut chunk := []f32{len: callback_frames * 2}
	mut peak := f64(0)
	mut sum := f64(0)
	mut frames := 0
	for i in 0 .. 400 {
		presses := script[i] or { []input.KeyCode{} }
		// One update per press, so repeated presses all count.
		for j, key in presses {
			mut w := a.world_mut()
			mut keys := w.resource_mut[input.ButtonInput[input.KeyCode]]()
			keys.get_mut().press(key)
			if j < presses.len - 1 {
				a.update()
				w = a.world_mut()
				keys = w.resource_mut[input.ButtonInput[input.KeyCode]]()
				keys.get_mut().reset_all()
			}
		}
		a.update()
		mut w := a.world_mut()
		mut keys := w.resource_mut[input.ButtonInput[input.KeyCode]]()
		keys.get_mut().reset_all()
		playing := tones(mut a)
		if device {
			if m.output_state() == .disabled {
				eprintln('audio: no playback device; nothing played')
				a.shutdown()
				exit(1)
			}
			time.sleep(time.second * callback_frames / sample_rate)
		} else {
			m.render(mut chunk)
			for x in chunk {
				peak = math.max(peak, math.abs(f64(x)))
				sum += f64(x) * f64(x)
			}
			if playing > 0 {
				frames += callback_frames
			}
		}
		if playing == 0 && i > 121 {
			println('All tones played and despawned after ${i} frames.')
			break
		}
	}
	if !device && frames > 0 {
		println('Rendered offline: ${frames} frames with a tone at ${sample_rate} Hz, peak ${peak:.4f}, RMS ${math.sqrt(sum / f64(2 * frames)):.4f}.')
	}
}
