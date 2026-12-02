// audio_control: Bevy's `examples/audio/audio_control.rs`, adapted. It
// plays a sound and controls it through its `AudioSink`: the speed follows
// `sin(t / 5) + 1` (at least 0.1), Space toggles playback, M toggles mute,
// `-` / `=` lower and raise the volume by 10 %. Changes from Bevy:
// - the music is a generated 4 s, 220 Hz tone (`audio.Pitch`); Bevy plays
//   "sounds/Windless Slopes.ogg", which Volery does not ship;
// - there is no window: the key presses are scripted (see `script`) and
//   the progress Bevy shows as on-screen text is printed every 20 frames;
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

const callback_frames = 1024

const sample_rate = 48000

// script is the key presses, by frame.
const script = {
	40:  input.KeyCode.space // pause
	60:  input.KeyCode.space // resume
	80:  input.KeyCode.key_m // mute
	100: input.KeyCode.key_m // unmute
	120: input.KeyCode.minus // 90 %
	121: input.KeyCode.minus // 81 %
	140: input.KeyCode.equal // 89.1 %
}

struct MyMusic {}

@[volery.ecs.Bundle]
struct Music {
	player audio.AudioPlayer
	music  MyMusic
}

// Clock is the elapsed time the speed follows (Bevy's `Time`): rendered
// audio time offline, so the run is deterministic.
struct Clock {
mut:
	elapsed f32
}

struct Setup {
mut:
	commands ecs.Commands
	sources  ecs.ResMut[asset.Assets[audio.AudioSource]]
}

fn (mut s Setup) run() ! {
	src := audio.Pitch.new(220, 4 * time.second).source()!
	h := s.sources.get_mut().add(src)
	s.commands.spawn(Music{
		player: audio.AudioPlayer.new(h)
	})
}

struct MusicSink {
	music ecs.With[MyMusic]
mut:
	sink &audio.AudioSink
}

struct UpdateProgressText {
mut:
	music ecs.Query[MusicSink]
	frame int
}

fn (mut s UpdateProgressText) run() ! {
	row := s.music.single() or { return }
	if s.frame % 20 == 0 {
		println('frame ${s.frame:3}: Progress: ${row.sink.position().seconds():.3f}s, speed ${row.sink.speed():.3f}, volume ${row.sink.volume().to_linear():.3f}${if row.sink.is_paused() {
			', paused'
		} else {
			''
		}}${if row.sink.is_muted() { ', muted' } else { '' }}')
	}
	s.frame++
}

struct UpdateSpeed {
mut:
	music ecs.Query[MusicSink]
	clock ecs.Res[Clock]
}

fn (mut s UpdateSpeed) run() ! {
	mut row := s.music.single_mut() or { return }
	if row.sink.is_paused() {
		return
	}
	row.sink.set_speed(math.max(f32(math.sin(s.clock.get().elapsed / 5)) + 1, 0.1))
}

struct Pause {
mut:
	keys  ecs.Res[input.ButtonInput[input.KeyCode]]
	music ecs.Query[MusicSink]
}

fn (mut s Pause) run() ! {
	mut row := s.music.single_mut() or { return }
	if s.keys.get().just_pressed(.space) {
		row.sink.toggle_playback()
	}
}

struct Mute {
mut:
	keys  ecs.Res[input.ButtonInput[input.KeyCode]]
	music ecs.Query[MusicSink]
}

fn (mut s Mute) run() ! {
	mut row := s.music.single_mut() or { return }
	if s.keys.get().just_pressed(.key_m) {
		row.sink.toggle_mute()
	}
}

struct ChangeVolume {
mut:
	keys  ecs.Res[input.ButtonInput[input.KeyCode]]
	music ecs.Query[MusicSink]
}

fn (mut s ChangeVolume) run() ! {
	mut row := s.music.single_mut() or { return }
	keys := s.keys.get()
	if keys.just_pressed(.equal) {
		row.sink.set_volume(row.sink.volume().increase_by_percentage(10))
	} else if keys.just_pressed(.minus) {
		row.sink.set_volume(row.sink.volume().increase_by_percentage(-10))
	}
}

struct AdvanceClock {
mut:
	clock ecs.ResMut[Clock]
}

fn (mut s AdvanceClock) run() ! {
	s.clock.get_mut().elapsed += f32(callback_frames) / sample_rate
}

// music_state returns whether the music has a sink yet and whether it is
// empty (finished).
fn music_state(mut a app.App) (bool, bool) {
	mut w := a.world_mut()
	for item in w.entities_with[audio.AudioSink]() {
		return true, item.component.empty()
	}
	return false, false
}

fn main() {
	device := os.getenv('VOLERY_AUDIO_DEVICE') == '1'
	mut a := app.App.new()
	a.add_plugins(app.TaskPoolPlugin{})
		.add_plugins(asset.AssetPlugin{})
		.add_plugins(audio.AudioPlugin{
			backend: if device { .device } else { .manual }
		})
	a.insert_resource(input.ButtonInput[input.KeyCode]{})
	a.insert_resource(Clock{})
	a.add_systems(app.startup, ecs.system(Setup{}))
	a.add_systems(app.update, ecs.chain([
		ecs.system(UpdateProgressText{}),
		ecs.system(UpdateSpeed{}),
		ecs.system(Pause{}),
		ecs.system(Mute{}),
		ecs.system(ChangeVolume{}),
		ecs.system(AdvanceClock{}),
	]))
	// This program drives `update` itself, so it shuts the app down itself
	// (closing the audio device) on every path.
	defer {
		a.shutdown()
	}
	mut m := a.world().resource[audio.AudioOutput]().mixer
	mut chunk := []f32{len: callback_frames * 2}
	mut rendered := 0
	mut peak := f64(0)
	mut sum := f64(0)
	for i in 0 .. 2000 {
		if key := script[i] {
			mut w := a.world_mut()
			mut keys := w.resource_mut[input.ButtonInput[input.KeyCode]]()
			keys.get_mut().press(key)
		}
		a.update()
		mut w := a.world_mut()
		mut keys := w.resource_mut[input.ButtonInput[input.KeyCode]]()
		keys.get_mut().reset_all()
		started, finished := music_state(mut a)
		if finished {
			println('The music finished after ${i} frames.')
			break
		}
		if device {
			if m.output_state() == .disabled {
				eprintln('audio: no playback device; nothing played')
				a.shutdown()
				exit(1)
			}
			time.sleep(time.second * callback_frames / sample_rate)
		} else if started {
			m.render(mut chunk)
			for x in chunk {
				peak = math.max(peak, math.abs(f64(x)))
				sum += f64(x) * f64(x)
			}
			rendered++
		}
	}
	if !device && rendered > 0 {
		println('Rendered offline: ${rendered} callbacks of ${callback_frames} frames at ${sample_rate} Hz, peak ${peak:.4f}, RMS ${math.sqrt(sum / f64(rendered * callback_frames * 2)):.4f}.')
	}
}
