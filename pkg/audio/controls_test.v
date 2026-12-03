module audio

import math
import time
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.ecs

// Live controls (T10h): volume and ear-gain polls, speed, pause, seek and position in the
// kernel, then through `AudioSink` in an app.

fn close(a f32, b f32) bool {
	return math.abs(a - b) < 1e-5
}

fn new_mixer(cfg MixerConfig) &Mixer {
	return Mixer.new(cfg) or { panic(err) }
}

fn mono(samples []f32, rate int) AudioSource {
	return AudioSource.from_pcm(samples, 1, rate) or { panic(err) }
}

fn render(mut m Mixer, frames int) []f32 {
	mut out := []f32{len: frames * 2}
	m.render(mut out)
	return out
}

fn audio_app(p AudioPlugin) &app.App {
	mut a := app.App.new()
	a.add_plugins(asset.AssetPlugin{})
	a.add_plugins(p)
	return a
}

fn mixer_of(a &app.App) &Mixer {
	return a.world().resource[AudioOutput]().mixer
}

// frame runs one app update, then renders one 1024-frame callback.
fn frame(mut a app.App) []f32 {
	a.update()
	mut m := mixer_of(a)
	mut out := []f32{len: 2048}
	m.render(mut out)
	return out
}

fn sink(a &app.App, e ecs.Entity) ?AudioSink {
	s := a.world().get[AudioSink](e)?
	return *s
}

fn add_clip(mut a app.App, samples []f32) asset.Handle[AudioSource] {
	mut w := a.world_mut()
	mut assets := w.resource_mut[asset.Assets[AudioSource]]()
	return assets.get_mut().add(mono(samples, 48000))
}

fn spawn_player(mut a app.App, h asset.Handle[AudioSource]) ecs.Entity {
	mut w := a.world_mut()
	return w.spawn(AudioPlayer.new(h))
}

// near compares a position with seconds, to the nanosecond.
fn near(d time.Duration, secs f64) bool {
	return math.abs(d.seconds() - secs) < 2e-9
}

fn test_volume_change_steps_at_the_next_5_ms_poll() {
	mut m := new_mixer()
	src := mono([]f32{len: 4800, init: 1}, 48000)
	id := m.play(&src, 1, 1, 0)!
	render(mut m, 16)
	assert m.set_volume(id, 0.5)
	out := render(mut m, 300)
	// rodio polls every 5 ms of the source (240 frames at 48 kHz), the first
	// before frame 0: the volume steps at frame 240, 224 frames into `out`.
	for f in 0 .. 224 {
		assert out[2 * f] == 1 && out[2 * f + 1] == 1
	}
	for f in 224 .. 300 {
		assert out[2 * f] == 0.5 && out[2 * f + 1] == 0.5
	}
	m.shutdown()
}

fn test_ear_gains_step_at_the_next_10_ms_poll() {
	mut m := new_mixer()
	src := mono([]f32{len: 4800, init: 1}, 48000)
	id := m.play_with(&src, 0, gain_l: 0, gain_r: 1)!
	render(mut m, 16)
	assert m.set_ear_gains(id, 1, 0)
	out := render(mut m, 500)
	// Ear gains are polled every 10 ms (480 frames): they step at frame 480.
	assert out[0] == 0 && out[1] == 1
	assert out[2 * 463] == 0 && out[2 * 463 + 1] == 1
	assert out[2 * 464] == 1 && out[2 * 464 + 1] == 0
	m.shutdown()
}

fn test_polls_follow_the_source_rate_and_speed() {
	assert poll_period(48000, 1, volume_poll_ms) == 240
	// 441 samples of a 44.1 kHz stereo source are 220.5 frames.
	assert poll_period(44100, 2, volume_poll_ms) == 220.5
	assert poll_period(44100, 2, spatial_poll_ms) == 441
	mut m := new_mixer()
	src := mono([]f32{len: 4800, init: 1}, 48000)
	id := m.play_with(&src, 0, speed: 2)!
	render(mut m, 1)
	assert m.set_volume(id, 0.25)
	out := render(mut m, 200)
	// At speed 2 the source's 5 ms pass in 120 output frames: the poll at
	// source frame 240 comes 119 frames into `out`.
	assert out[2 * 118] == 1 && out[2 * 119] == 0.25
	m.shutdown()
}

fn test_speed_change_resamples_and_changes_pitch() {
	mut m := new_mixer()
	// A ramp clip: the output value is the frame position read.
	src := mono([]f32{len: 1000, init: f32(index) / 1000}, 48000)
	id := m.play(&src, 1, 1, 0)!
	a := render(mut m, 10)
	assert close(a[18], 0.009)
	assert m.set_speed(id, 2)
	b := render(mut m, 10)
	// Twice the step: frames 10, 12, 14, ...
	assert close(b[0], 0.010) && close(b[2], 0.012) && close(b[18], 0.028)
	assert m.set_speed(id, 0.5)
	c := render(mut m, 4)
	// Half steps interpolate: 30, 30.5, 31, 31.5.
	assert close(c[0], 0.030) && close(c[2], 0.0305) && close(c[6], 0.0315)
	assert math.abs(m.position(id) - 32.0 / 48000) < 1e-9
	// Invalid speeds are ignored.
	assert m.set_speed(id, 0)
	assert m.set_speed(id, f32(math.inf(1)))
	d := render(mut m, 1)
	assert close(d[0], 0.032)
	m.shutdown()
}

fn test_pause_holds_position_and_resumes() {
	mut m := new_mixer()
	src := mono([]f32{len: 1000, init: f32(index) / 1000}, 48000)
	id := m.play(&src, 1, 1, 0)!
	render(mut m, 100)
	assert m.set_paused(id, true)
	assert render(mut m, 50).all(it == 0)
	assert math.abs(m.position(id) - 100.0 / 48000) < 1e-9
	assert m.set_paused(id, false)
	out := render(mut m, 1)
	assert close(out[0], 0.100)
	m.shutdown()
}

fn test_seek_and_position() {
	mut m := new_mixer()
	src := mono([]f32{len: 48000, init: f32(index) / 48000}, 48000)
	id := m.play(&src, 1, 1, 0)!
	render(mut m, 480)
	assert math.abs(m.position(id) - 0.01) < 1e-9
	assert m.seek(id, 0.5)
	// Read back at once, confirmed by the callback.
	assert m.position(id) == 0.5
	out := render(mut m, 2)
	assert close(out[0], 0.5) && close(out[2], f32(24001) / 48000)
	assert math.abs(m.position(id) - (0.5 + 2.0 / 48000)) < 1e-9
	// Past the end: the voice ends.
	assert m.seek(id, 2)
	assert render(mut m, 4).all(it == 0)
	r := m.poll()
	assert r.len == 1 && !r[0].stopped
	m.shutdown()
}

fn test_stop_resets_position() {
	mut m := new_mixer()
	src := mono([]f32{len: 4800, init: 0.5}, 48000)
	id := m.play(&src, 1, 1, 0)!
	render(mut m, 480)
	m.stop(id)
	render(mut m, 1)
	r := m.poll()
	assert r.len == 1 && r[0].stopped && r[0].position == 0
	// Controls on a stale voice do nothing and are not retried.
	assert m.set_volume(id, 0) && m.set_ear_gains(id, 0, 0) && m.set_speed(id, 2) && m.seek(id, 0)
	assert m.position(id) == 0
	m.shutdown()
}

fn test_controls_report_a_full_queue() {
	mut m := new_mixer(command_capacity: 2)
	src := mono([]f32{len: 4800, init: 0.5}, 48000)
	id := m.play(&src, 1, 1, 0)!
	assert m.set_volume(id, 0.5)
	assert !m.set_speed(id, 2)
	render(mut m, 1)
	assert m.set_speed(id, 2)
	m.shutdown()
}

fn test_kernel_with_controls_does_not_allocate() {
	mut m := new_mixer()
	src := mono([]f32{len: 48000, init: f32(index % 100) / 100}, 44100)
	mut ids := []VoiceId{}
	for i in 0 .. 8 {
		ids << m.play_with(&src, 0, gain_l: 0.5, gain_r: 0.25, speed: 1.5, looping: i % 2 == 0)!
	}
	mut out := []f32{len: 2048}
	m.render(mut out)
	before := gc_heap_usage().total_bytes
	for i in 0 .. 200 {
		id := ids[i % ids.len]
		match i % 4 {
			0 {
				m.core.commands.push(Command{ kind: .set_ears, slot: id.slot, generation: id.generation, gain: 0.1, gain_r: 0.9 })
			}
			1 {
				m.core.commands.push(Command{ kind: .set_speed, slot: id.slot, generation: id.generation, speed: 0.7 })
			}
			2 {
				m.core.commands.push(Command{ kind: .pause, slot: id.slot, generation: id.generation, flag: i % 8 == 2 })
			}
			else {
				m.core.commands.push(Command{ kind: .seek, slot: id.slot, generation: id.generation, value: 100 })
			}
		}
		m.core.mix(out.data, 1024)
	}
	after := gc_heap_usage().total_bytes
	assert after == before, 'the kernel allocated ${after - before} bytes'
	m.shutdown()
}

// The ECS side.

fn controlled_app() (&app.App, ecs.Entity) {
	mut a := audio_app(AudioPlugin{
		backend: .manual
	})
	h := add_clip(mut a, []f32{len: 48000, init: f32(index) / 48000})
	e := spawn_player(mut a, h)
	return a, e
}

fn sink_mut(mut a app.App, e ecs.Entity) &AudioSink {
	mut w := a.world_mut()
	return w.get_mut[AudioSink](e) or { panic('no sink') }.get_mut()
}

fn test_sink_defaults_match_bevy() {
	mut a, e := controlled_app()
	frame(mut a)
	s := sink(a, e)?
	assert s.volume() == Volume.linear(1)
	assert s.speed() == 1
	assert !s.is_paused() && !s.is_muted() && !s.empty()
	a.shutdown()
}

fn test_sink_volume_and_mute() {
	mut a, e := controlled_app()
	frame(mut a)
	mut s := sink_mut(mut a, e)
	s.set_volume(Volume.linear(0.5))
	assert s.volume() == Volume.linear(0.5)
	out := frame(mut a)
	// Ramped down over the first 240 frames of the callback, then 0.5×.
	f := 1024 + 500
	assert close(out[2 * 500], 0.5 * f32(f) / 48000)
	s = sink_mut(mut a, e)
	s.mute()
	assert s.is_muted()
	// Bevy: the volume is kept while muted, and set_volume applies on unmute.
	assert s.volume() == Volume.linear(0.5)
	s.set_volume(Volume.linear(0.25))
	silent := frame(mut a)
	assert silent[2 * 240..].all(it == 0)
	s = sink_mut(mut a, e)
	s.toggle_mute()
	assert !s.is_muted()
	back := frame(mut a)
	g := 3 * 1024 + 300
	assert close(back[2 * 300], 0.25 * f32(g) / 48000)
	a.shutdown()
}

fn test_sink_pause_play_and_toggle() {
	mut a, e := controlled_app()
	frame(mut a)
	mut s := sink_mut(mut a, e)
	s.pause()
	assert s.is_paused()
	assert frame(mut a).all(it == 0)
	frame(mut a)
	assert near(sink(a, e)?.position(), 1024.0 / 48000)
	s = sink_mut(mut a, e)
	s.toggle_playback()
	assert !s.is_paused()
	out := frame(mut a)
	assert close(out[0], f32(1024) / 48000)
	s = sink_mut(mut a, e)
	s.play()
	assert !s.is_paused()
	a.shutdown()
}

fn test_sink_speed_and_seek() {
	mut a, e := controlled_app()
	frame(mut a)
	mut s := sink_mut(mut a, e)
	s.set_speed(2)
	assert s.speed() == 2
	out := frame(mut a)
	assert close(out[2], f32(1026) / 48000)
	s = sink_mut(mut a, e)
	s.try_seek(250 * time.millisecond)!
	assert s.position() == 250 * time.millisecond
	mut failed := false
	s.try_seek(-1) or { failed = true }
	assert failed
	seeked := frame(mut a)
	assert close(seeked[0], 0.25)
	// At speed 2, 1024 output frames advance 2048 clip frames.
	p := sink(a, e)?.position().seconds()
	a.update()
	assert math.abs(sink(a, e)?.position().seconds() - (0.25 + 2048.0 / 48000)) < 1e-6
	assert p == 0.25
	a.shutdown()
}

fn test_sink_stop_empties_and_keeps_the_entity() {
	mut a, e := controlled_app()
	frame(mut a)
	mut s := sink_mut(mut a, e)
	s.stop()
	assert !s.empty()
	assert frame(mut a).all(it == 0)
	frame(mut a)
	assert sink(a, e)?.empty()
	assert sink(a, e)?.position() == 0
	assert a.world().contains(e)
	assert mixer_of(a).active_voices() == 0
	// Stopped for good: no replay while the sink stays.
	frame(mut a)
	assert mixer_of(a).active_voices() == 0
	a.shutdown()
}

fn test_finished_sink_keeps_its_end_position() {
	mut a := audio_app(AudioPlugin{
		backend: .manual
	})
	h := add_clip(mut a, []f32{len: 1000, init: 0.1})
	e := spawn_player(mut a, h)
	frame(mut a)
	frame(mut a)
	s := sink(a, e)?
	assert s.empty()
	assert near(s.position(), 1000.0 / 48000)
	a.shutdown()
}
