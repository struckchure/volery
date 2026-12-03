module audio

import math
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.math as vmath
import volery.pkg.transform

// Spatial audio (T10j): rodio's two-ear formula, the downmix, and offline
// per-ear statistics through `SpatialListener` / `SpatialAudioSink`.

fn v3(x f32, y f32, z f32) vmath.Vec3 {
	return vmath.Vec3{x, y, z}
}

fn near(a f64, b f64) bool {
	return math.abs(a - b) < 1e-6
}

fn ear_rms(out []f32) (f64, f64) {
	mut l := f64(0)
	mut r := f64(0)
	n := out.len / 2
	for i in 0 .. n {
		l += f64(out[2 * i]) * f64(out[2 * i])
		r += f64(out[2 * i + 1]) * f64(out[2 * i + 1])
	}
	return math.sqrt(l / f64(n)), math.sqrt(r / f64(n))
}

// Hand-computed with rodio 0.22's `Spatial::set_positions`.
fn test_ear_gains_formula() {
	// Centred: 1/5 falloff, 0.75 level each.
	l, r := ear_gains(v3(0, 0, 1), v3(-2, 0, 0), v3(2, 0, 0))
	assert near(l, 0.15) && near(r, 0.15)
	// To the right: left 6 away (1/36, level clamped to 1), right 2 away
	// (1/4, level 0.5).
	l2, r2 := ear_gains(v3(4, 0, 0), v3(-2, 0, 0), v3(2, 0, 0))
	assert near(l2, 1.0 / 36) && near(r2, 0.125)
	// Closer than 1 to the right ear: its falloff is clamped at 1.
	l3, r3 := ear_gains(v3(2.5, 0, 0), v3(-2, 0, 0), v3(2, 0, 0))
	assert near(l3, 1 / 20.25) && near(r3, 0.5)
	// Mirror image.
	l4, r4 := ear_gains(v3(-4, 0, 0), v3(-2, 0, 0), v3(2, 0, 0))
	assert near(l4, 0.125) && near(r4, 1.0 / 36)
}

fn test_spatial_downmix_sums_stereo() {
	mut m := Mixer.new()!
	src := AudioSource.from_pcm([f32(0.4), 0.2, 0.4, 0.2], 2, 48000)!
	m.play_with(&src, 0, gain_l: 0.5, gain_r: 0.25, spatial: true)!
	mut out := []f32{len: 4}
	m.render(mut out)
	// 0.4 + 0.2 = 0.6, as rodio sums (Bevy's behaviour, D21).
	assert math.abs(out[0] - 0.3) < 1e-7 && math.abs(out[1] - 0.15) < 1e-7
	m.shutdown()
}

fn spatial_app(p AudioPlugin) &app.App {
	mut a := app.App.new()
	a.add_plugins(asset.AssetPlugin{})
	a.add_plugins(transform.TransformPlugin{})
	a.add_plugins(p)
	return a
}

fn spatial_clip(mut a app.App, samples []f32) asset.Handle[AudioSource] {
	mut w := a.world_mut()
	mut assets := w.resource_mut[asset.Assets[AudioSource]]()
	return assets.get_mut().add(AudioSource.from_pcm(samples, 1, 48000) or { panic(err) })
}

fn spawn_emitter(mut a app.App, h asset.Handle[AudioSource], at transform.Transform, s PlaybackSettings) ecs.Entity {
	mut w := a.world_mut()
	e := w.spawn(AudioPlayer.new(h))
	w.insert(e, s) or { panic(err) }
	w.insert(e, at) or { panic(err) }
	return e
}

fn spawn_listener(mut a app.App, at transform.Transform) ecs.Entity {
	mut w := a.world_mut()
	e := w.spawn(SpatialListener.new(4))
	w.insert(e, at) or { panic(err) }
	return e
}

fn spatial_frame(mut a app.App) []f32 {
	a.update()
	mut m := a.world().resource[AudioOutput]().mixer
	mut out := []f32{len: 2048}
	m.render(mut out)
	return out
}

fn sine_clip(n int) []f32 {
	return []f32{len: n, init: f32(0.8 * math.sin(2 * math.pi * 440 * f64(index) / 48000))}
}

// sine_rms is the RMS of `sine_clip` over 1024 frames from `start`.
fn sine_rms(start int) f64 {
	mut s := f64(0)
	for i in start .. start + 1024 {
		x := f64(f32(0.8 * math.sin(2 * math.pi * 440 * f64(i) / 48000)))
		s += x * x
	}
	return math.sqrt(s / 1024)
}

fn test_spatial_ear_statistics_for_known_positions() {
	mut a := spatial_app(AudioPlugin{
		backend: .manual
	})
	spawn_listener(mut a, transform.from_xyz(0, 0, 0))
	h := spatial_clip(mut a, sine_clip(48000))
	e := spawn_emitter(mut a, h, transform.from_xyz(4, 0, 0), PlaybackSettings.looping().with_spatial(true))
	out := spatial_frame(mut a)
	assert a.world().get[SpatialAudioSink](e) != none
	assert a.world().get[AudioSink](e) == none
	l, r := ear_rms(out)
	base := sine_rms(0)
	assert math.abs(l - base / 36) < 1e-5, '${l} ${base / 36}'
	assert math.abs(r - base * 0.125) < 1e-5, '${r} ${base * 0.125}'
	a.shutdown()
}

fn test_listener_and_emitter_moves_update_the_ears() {
	mut a := spatial_app(AudioPlugin{
		backend: .manual
	})
	lst := spawn_listener(mut a, transform.from_xyz(0, 0, 0))
	h := spatial_clip(mut a, []f32{len: 48000, init: 1})
	e := spawn_emitter(mut a, h, transform.from_xyz(4, 0, 0), PlaybackSettings.looping().with_spatial(true))
	first := spatial_frame(mut a)
	assert near(first[0], 1.0 / 36) && near(first[1], 0.125)
	// The listener moves to x = 8: the emitter is now 2 from its left ear.
	mut w := a.world_mut()
	w.insert(lst, transform.from_xyz(8, 0, 0))!
	moved := spatial_frame(mut a)
	// The old gains last until the next 10 ms poll (source frame 1440, 416
	// frames in), then the mirror image.
	assert near(moved[2 * 415], 1.0 / 36) && near(moved[2 * 415 + 1], 0.125)
	assert near(moved[2 * 416], 0.125) && near(moved[2 * 416 + 1], 1.0 / 36)
	s := a.world().get[SpatialAudioSink](e)?
	le, re := s.ears_position()
	assert le == v3(6, 0, 0) && re == v3(10, 0, 0)
	// The emitter moves next to the right ear (x = 10.5).
	w = a.world_mut()
	w.insert(e, transform.from_xyz(10.5, 0, 0))!
	near_right := spatial_frame(mut a)
	// Polled at source frame 2400, 352 frames in.
	assert near(near_right[2 * 352], 1 / 20.25) && near(near_right[2 * 352 + 1], 0.5)
	assert a.world().get[SpatialAudioSink](e)?.emitter_position() == v3(10.5, 0, 0)
	a.shutdown()
}

fn test_spatial_scale_default_and_per_sound() {
	mut a := spatial_app(AudioPlugin{
		backend:               .manual
		default_spatial_scale: SpatialScale.new(0.5)
	})
	spawn_listener(mut a, transform.from_xyz(0, 0, 0))
	h := spatial_clip(mut a, []f32{len: 48000, init: 1})
	// Scaled by 0.5: emitter at 4, ears at ±1.
	spawn_emitter(mut a, h, transform.from_xyz(8, 0, 0), PlaybackSettings.looping().with_spatial(true))
	out := spatial_frame(mut a)
	assert near(out[0], 0.04) && near(out[1], 0.5 / 9)
	a.shutdown()
	mut b := spatial_app(AudioPlugin{
		backend:               .manual
		default_spatial_scale: SpatialScale.new(0.5)
	})
	spawn_listener(mut b, transform.from_xyz(0, 0, 0))
	h2 := spatial_clip(mut b, []f32{len: 48000, init: 1})
	// Its own scale of 1 wins over the default.
	spawn_emitter(mut b, h2, transform.from_xyz(4, 0, 0), PlaybackSettings.looping().with_spatial(true).with_spatial_scale(SpatialScale.new(1)))
	out2 := spatial_frame(mut b)
	assert near(out2[0], 1.0 / 36) && near(out2[1], 0.125)
	b.shutdown()
}

fn test_spatial_without_listener_uses_default_ears() {
	mut a := spatial_app(AudioPlugin{
		backend: .manual
	})
	h := spatial_clip(mut a, []f32{len: 48000, init: 1})
	spawn_emitter(mut a, h, transform.from_xyz(0, 0, 1), PlaybackSettings.looping().with_spatial(true))
	out := spatial_frame(mut a)
	assert near(out[0], 0.15) && near(out[1], 0.15)
	a.shutdown()
}

fn test_spatial_sink_controls_combine_with_ears() {
	mut a := spatial_app(AudioPlugin{
		backend: .manual
	})
	spawn_listener(mut a, transform.from_xyz(0, 0, 0))
	h := spatial_clip(mut a, []f32{len: 48000, init: 1})
	e := spawn_emitter(mut a, h, transform.from_xyz(4, 0, 0), PlaybackSettings.looping().with_spatial(true).with_volume(Volume.linear(2)))
	out := spatial_frame(mut a)
	assert near(out[0], 2.0 / 36) && near(out[1], 0.25)
	mut w := a.world_mut()
	mut s := w.get_mut[SpatialAudioSink](e) or { panic('no sink') }.get_mut()
	s.toggle_mute()
	muted := spatial_frame(mut a)
	assert muted[2 * 240..].all(it == 0)
	a.shutdown()
}
