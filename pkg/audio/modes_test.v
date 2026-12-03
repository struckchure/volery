module audio

import math
import time
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.ecs

// Playback modes and settings (T10i): Loop, Despawn, Remove; paused, muted,
// start position, duration; GlobalVolume at start only; Pitch.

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

fn left_of(out []f32) []f32 {
	return []f32{len: out.len / 2, init: out[2 * index]}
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

fn spawn_with(mut a app.App, h asset.Handle[AudioSource], s PlaybackSettings) ecs.Entity {
	mut w := a.world_mut()
	e := w.spawn(AudioPlayer.new(h))
	w.insert(e, s) or { panic(err) }
	return e
}

fn sink_mut(mut a app.App, e ecs.Entity) &AudioSink {
	mut w := a.world_mut()
	return w.get_mut[AudioSink](e) or { panic('no sink') }.get_mut()
}

fn close(a f32, b f32) bool {
	return math.abs(a - b) < 1e-5
}

// The kernel.

fn test_loop_repeats_across_callbacks() {
	mut m := new_mixer()
	src := mono([f32(0.1), 0.2, 0.3, 0.4], 48000)
	id := m.play_with(&src, 0, looping: true)!
	a := left_of(render(mut m, 6))
	b := left_of(render(mut m, 7))
	assert a == [f32(0.1), 0.2, 0.3, 0.4, 0.1, 0.2]
	assert b == [f32(0.3), 0.4, 0.1, 0.2, 0.3, 0.4, 0.1]
	assert m.poll().len == 0
	// Position keeps counting through the loops, as rodio's.
	assert math.abs(m.position(id) - 13.0 / 48000) < 1e-12
	m.stop(id)
	render(mut m, 1)
	assert m.poll().len == 1
	m.shutdown()
}

fn test_loop_seam_interpolates_to_the_range_start() {
	mut m := new_mixer()
	src := mono([f32(0), 0.2, 0.4, 0.8], 48000)
	m.play_with(&src, 0, looping: true, speed: 0.5)!
	out := left_of(render(mut m, 10))
	// ..., 0.8, between 0.8 and the first sample (0), 0, ...
	assert close(out[6], 0.8) && close(out[7], 0.4) && close(out[8], 0)
	m.shutdown()
}

fn test_range_plays_once_and_loops() {
	mut m := new_mixer()
	src := mono([]f32{len: 10, init: f32(index) / 10}, 48000)
	m.play_with(&src, 0, start: 2, end: 5)!
	once := left_of(render(mut m, 5))
	assert once == [f32(0.2), 0.3, 0.4, 0, 0]
	assert m.poll().len == 1
	m.play_with(&src, 0, start: 7, looping: true)!
	looped := left_of(render(mut m, 7))
	assert looped == [f32(0.7), 0.8, 0.9, 0.7, 0.8, 0.9, 0.7]
	// An empty range ends at once.
	m.play_with(&src, 0, start: 10)!
	render(mut m, 1)
	assert m.poll().len == 1
	m.shutdown()
}

fn test_loop_seek_wraps() {
	mut m := new_mixer()
	src := mono([]f32{len: 4, init: f32(index) / 4}, 48000)
	id := m.play_with(&src, 0, looping: true)!
	// 6 frames into a 4-frame loop is frame 2.
	assert m.seek(id, 6.0 / 48000)
	out := left_of(render(mut m, 2))
	assert out == [f32(0.5), 0.75]
	m.shutdown()
}

// The ECS.

fn test_loop_mode_never_empties() {
	mut a := audio_app(AudioPlugin{
		backend: .manual
	})
	h := add_clip(mut a, []f32{len: 1000, init: 0.1})
	e := spawn_with(mut a, h, PlaybackSettings.looping())
	for _ in 0 .. 5 {
		out := frame(mut a)
		assert out.all(it == f32(0.1))
	}
	assert !sink(a, e)?.empty()
	assert sink(a, e)?.position().seconds() > 4000.0 / 48000
	a.shutdown()
}

fn test_despawn_mode_despawns_when_done() {
	mut a := audio_app(AudioPlugin{
		backend: .manual
	})
	h := add_clip(mut a, []f32{len: 1500, init: 0.1})
	e := spawn_with(mut a, h, PlaybackSettings.despawn())
	frame(mut a)
	assert a.world().get[PlaybackDespawnMarker](e) != none
	frame(mut a)
	assert a.world().contains(e)
	frame(mut a) // retired: despawned in the same update
	assert !a.world().contains(e)
	assert mixer_of(a).active_voices() == 0
	a.shutdown()
}

fn test_remove_mode_strips_the_audio_components() {
	mut a := audio_app(AudioPlugin{
		backend: .manual
	})
	h := add_clip(mut a, []f32{len: 500, init: 0.1})
	e := spawn_with(mut a, h, PlaybackSettings.remove())
	frame(mut a)
	assert a.world().get[PlaybackRemoveMarker](e) != none
	frame(mut a)
	w := a.world()
	assert w.contains(e)
	assert w.get[AudioPlayer](e) == none
	assert w.get[AudioSink](e) == none
	assert w.get[PlaybackSettings](e) == none
	assert w.get[PlaybackRemoveMarker](e) == none
	// Not played again.
	assert frame(mut a).all(it == 0)
	assert mixer_of(a).active_voices() == 0
	a.shutdown()
}

fn test_stopped_despawn_player_despawns() {
	mut a := audio_app(AudioPlugin{
		backend: .manual
	})
	h := add_clip(mut a, []f32{len: 48000, init: 0.1})
	e := spawn_with(mut a, h, PlaybackSettings.despawn())
	frame(mut a)
	mut s := sink_mut(mut a, e)
	s.stop()
	frame(mut a)
	frame(mut a)
	assert !a.world().contains(e)
	a.shutdown()
}

fn test_paused_setting_starts_paused() {
	mut a := audio_app(AudioPlugin{
		backend: .manual
	})
	h := add_clip(mut a, []f32{len: 4800, init: f32(index) / 4800})
	e := spawn_with(mut a, h, PlaybackSettings.once().paused())
	assert frame(mut a).all(it == 0)
	assert sink(a, e)?.is_paused()
	mut s := sink_mut(mut a, e)
	s.play()
	out := frame(mut a)
	assert out[0] == 0 && close(out[2], f32(1) / 4800)
	a.shutdown()
}

fn test_muted_setting_keeps_the_volume() {
	mut a := audio_app(AudioPlugin{
		backend:       .manual
		global_volume: GlobalVolume.new(Volume.linear(0.5))
	})
	h := add_clip(mut a, []f32{len: 4800, init: 0.5})
	e := spawn_with(mut a, h, PlaybackSettings.once().muted().with_volume(Volume.linear(0.5)))
	assert frame(mut a).all(it == 0)
	s := sink(a, e)?
	assert s.is_muted()
	// Bevy: `settings.volume × global volume`, kept while muted.
	assert s.volume() == Volume.linear(0.25)
	mut m := sink_mut(mut a, e)
	m.unmute()
	out := frame(mut a)
	assert out[2 * 240] == 0.125 && out[2 * 1023] == 0.125
	a.shutdown()
}

fn test_global_volume_applies_at_start_only() {
	mut a := audio_app(AudioPlugin{
		backend:       .manual
		global_volume: GlobalVolume.new(Volume.linear(0.5))
	})
	assert a.world().resource[GlobalVolume]().volume == Volume.linear(0.5)
	h := add_clip(mut a, []f32{len: 48000, init: 0.4})
	e1 := spawn_with(mut a, h, PlaybackSettings.once())
	assert frame(mut a).all(it == f32(0.2))
	mut w := a.world_mut()
	mut gv := w.resource_mut[GlobalVolume]()
	gv.get_mut().volume = Volume.linear(0.25)
	// The playing sound keeps its level.
	assert frame(mut a).all(it == f32(0.2))
	w = a.world_mut()
	w.despawn(e1)
	e2 := spawn_with(mut a, h, PlaybackSettings.once())
	assert frame(mut a).all(it == f32(0.1))
	assert sink(a, e2)?.volume() == Volume.linear(0.25)
	a.shutdown()
}

fn test_start_position_and_duration() {
	mut a := audio_app(AudioPlugin{
		backend: .manual
	})
	h := add_clip(mut a, []f32{len: 48000, init: f32(index) / 48000})
	e := spawn_with(mut a, h, PlaybackSettings.once().with_start_position(500 * time.millisecond).with_duration(10 * time.millisecond))
	out := frame(mut a)
	assert close(out[0], 0.5)
	assert close(out[2 * 479], f32(24479) / 48000)
	assert out[2 * 480..].all(it == 0)
	a.update()
	s := sink(a, e)?
	assert s.empty()
	// Position counts from the start position, as rodio's after a skip.
	assert math.abs(s.position().seconds() - 0.01) < 1e-9
	a.shutdown()
}

fn test_looped_range() {
	mut a := audio_app(AudioPlugin{
		backend: .manual
	})
	h := add_clip(mut a, []f32{len: 100, init: f32(index) / 100})
	spawn_with(mut a, h, PlaybackSettings.looping().with_start_position(time.Duration(i64(50 * f64(time.second) / 48000))).with_duration(time.Duration(i64(2 * f64(time.second) / 48000))))
	out := frame(mut a)
	assert close(out[0], 0.5) && close(out[2], 0.51) && close(out[4], 0.5) && close(out[6], 0.51)
	a.shutdown()
}

fn test_settings_builders_match_bevy() {
	assert PlaybackSettings.once().mode == .once
	assert PlaybackSettings.looping().mode == .loop
	assert PlaybackSettings.despawn().mode == .despawn
	assert PlaybackSettings.remove().mode == .remove
	s := PlaybackSettings{}
	assert s.volume == Volume.linear(1) && s.speed == 1 && !s.paused && !s.muted && !s.spatial
	if _ := s.spatial_scale {
		assert false
	}
	if _ := s.start_position {
		assert false
	}
	if _ := s.duration {
		assert false
	}
	assert PlaybackSettings.once().with_spatial(true).spatial
	assert Volume.linear(1).increase_by_percentage(100) == Volume.linear(2)
	assert Volume.linear(1).decrease_by_percentage(50) == Volume.linear(0.5)
	assert Volume.linear(1).decrease_by_percentage(150) == Volume.silent()
	assert Volume.linear(0.5) * Volume.linear(0.5) == Volume.linear(0.25)
	assert Volume.linear(0.5) / Volume.linear(0.5) == Volume.linear(1)
	assert Volume.linear(0).fade_towards(Volume.linear(1), 0.25) == Volume.linear(0.25)
}

fn test_pitch_is_a_48k_sine() {
	p := Pitch.new(440, time.second)
	src := p.source()!
	assert src.frames == 48000 && src.channels == 1 && src.sample_rate == 48000
	assert src.sample(0) == 0
	for i in [1, 12, 109, 47999] {
		want := math.sin(2 * math.pi * 440 * f64(i) / 48000)
		assert math.abs(f64(src.sample(i)) - want) < 1e-4
	}
	if _ := Pitch.new(0, time.second).source() {
		assert false
	}
}
