module audio

import math
import os
import time
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.ecs

// The ECS path with the mixer rendered by hand (`AudioBackend.manual`): an
// `AudioPlayer` queued until its asset loads, its `AudioSink`, completion,
// and stopping on removal.

const assets_dir = os.real_path(os.join_path(@DIR, '..', '..', 'assets'))
const fixture_path = 'fixtures/audio/sine440.ogg'

fn stats(x []f32) (f64, f64) {
	mut peak := f64(0)
	mut sum := f64(0)
	for s in x {
		peak = math.max(peak, math.abs(f64(s)))
		sum += f64(s) * f64(s)
	}
	return peak, math.sqrt(sum / f64(x.len))
}

fn audio_app(p AudioPlugin) &app.App {
	mut a := app.App.new()
	a.add_plugins(asset.AssetPlugin{
		file_path: assets_dir
	})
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
	return assets.get_mut().add(AudioSource.from_pcm(samples, 1, 48000) or { panic(err) })
}

fn spawn_player(mut a app.App, h asset.Handle[AudioSource]) ecs.Entity {
	mut w := a.world_mut()
	return w.spawn(AudioPlayer.new(h))
}

fn test_queued_load_plays_once_and_leaves_the_entity() {
	mut a := audio_app(AudioPlugin{
		backend: .manual
	})
	server := a.world().resource[asset.AssetServer]()
	e := spawn_player(mut a, server.load[AudioSource](fixture_path))
	// Required component.
	assert a.world().get[PlaybackSettings](e)?.mode == .once
	mut first := -1
	mut done := -1
	for i in 0 .. 3000 {
		frame(mut a)
		if s := sink(a, e) {
			if first < 0 {
				first = i
			}
			if s.empty() {
				done = i
				break
			}
		} else {
			time.sleep(time.millisecond)
		}
	}
	// The sink appears in the PostUpdate before the frame's render, so the
	// clip (24000 frames) spans 24 1024-frame renders; the next update
	// retires it.
	assert first >= 0 && done - first == 24, '${first} ${done}'
	assert a.world().contains(e)
	assert a.world().get[AudioPlayer](e) != none
	// Once: no replay.
	for _ in 0 .. 3 {
		frame(mut a)
	}
	assert mixer_of(a).active_voices() == 0
	a.shutdown()
}

fn test_fixture_through_ecs_matches_reference_stats() {
	mut a := audio_app(AudioPlugin{
		backend: .manual
	})
	server := a.world().resource[asset.AssetServer]()
	h := server.load[AudioSource](fixture_path)
	e := spawn_player(mut a, h)
	for _ in 0 .. 2000 {
		a.update()
		if _ := sink(a, e) {
			break
		}
		time.sleep(time.millisecond)
	}
	assert sink(a, e) != none
	mut m := mixer_of(a)
	mut out := []f32{len: 30 * 1024 * 2}
	m.render(mut out)
	a.update()
	assert sink(a, e)?.empty()
	peak, rms := stats(out[..24000 * 2])
	assert math.abs(peak - 0.505354) < 1e-5
	assert math.abs(rms - 0.353457) < 1e-5
	for x in out[24000 * 2..] {
		assert x == 0
	}
	a.shutdown()
}

fn test_volume_and_speed_apply_at_start() {
	mut a := audio_app(AudioPlugin{
		backend: .manual
	})
	h := add_clip(mut a, [f32(0.5), 0.5, 0.5, 0.5])
	mut w := a.world_mut()
	e := w.spawn(AudioPlayer.new(h))
	w.insert(e, PlaybackSettings.once().with_volume(Volume.linear(0.5)).with_speed(2))!
	out := frame(mut a)
	assert out[..4] == [f32(0.25), 0.25, 0.25, 0.25]
	assert out[4] == 0
	a.shutdown()
}

fn test_despawn_stops_the_voice() {
	mut a := audio_app(AudioPlugin{
		backend: .manual
	})
	h := add_clip(mut a, []f32{len: 48000, init: 0.1})
	e := spawn_player(mut a, h)
	out := frame(mut a)
	assert out[0] == f32(0.1)
	mut w := a.world_mut()
	w.despawn(e)
	silent := frame(mut a)
	assert silent.all(it == 0)
	frame(mut a)
	assert mixer_of(a).active_voices() == 0
	a.shutdown()
}

fn test_removing_player_and_sink_stops() {
	mut a := audio_app(AudioPlugin{
		backend: .manual
	})
	h := add_clip(mut a, []f32{len: 48000, init: 0.1})
	e := spawn_player(mut a, h)
	frame(mut a)
	mut w := a.world_mut()
	w.remove[AudioSink](e)!
	w.remove[AudioPlayer](e)!
	assert frame(mut a).all(it == 0)
	frame(mut a)
	assert mixer_of(a).active_voices() == 0
	assert a.world().contains(e)
	a.shutdown()
}

fn test_removing_only_the_sink_plays_again() {
	// As in Bevy: the player is still there, so it is queued again.
	mut a := audio_app(AudioPlugin{
		backend: .manual
	})
	h := add_clip(mut a, []f32{len: 48000, init: 0.1})
	e := spawn_player(mut a, h)
	frame(mut a)
	first := sink(a, e)?.voice()
	mut w := a.world_mut()
	w.remove[AudioSink](e)!
	frame(mut a)
	second := sink(a, e)?.voice()
	assert second.generation != first.generation
	frame(mut a) // retires the stopped first voice
	assert mixer_of(a).active_voices() == 1
	a.shutdown()
}

fn test_voice_saturation_keeps_players_pending() {
	mut a := audio_app(AudioPlugin{
		backend: .manual
		voices:  1
	})
	h := add_clip(mut a, []f32{len: 1500, init: 0.1})
	e1 := spawn_player(mut a, h)
	e2 := spawn_player(mut a, h)
	frame(mut a)
	one := (sink(a, e1) != none) != (sink(a, e2) != none)
	assert one
	// 1500 frames take two callbacks; the second player starts after.
	frame(mut a)
	frame(mut a)
	assert sink(a, e1) != none && sink(a, e2) != none
	assert sink(a, e1)?.empty() || sink(a, e2)?.empty()
	a.shutdown()
}

fn test_stop_survives_a_full_queue() {
	mut a := audio_app(AudioPlugin{
		backend:          .manual
		voices:           8
		command_capacity: 2
	})
	h := add_clip(mut a, []f32{len: 48000, init: 0.1})
	e1 := spawn_player(mut a, h)
	e2 := spawn_player(mut a, h)
	e3 := spawn_player(mut a, h)
	a.update() // two plays fill the ring; the third waits
	mut w := a.world_mut()
	w.despawn(e1)
	w.despawn(e2)
	m := mixer_of(a)
	assert m.pending_stop_count() == 2
	for _ in 0 .. 6 {
		frame(mut a)
	}
	assert m.pending_stop_count() == 0
	assert m.active_voices() == 1 // e3 only
	assert sink(a, e3) != none
	a.shutdown()
}

fn test_forced_asset_removal_and_replacement_keep_playing_samples() {
	mut a := audio_app(AudioPlugin{
		backend: .manual
	})
	h := add_clip(mut a, []f32{len: 48000, init: 0.25})
	spawn_player(mut a, h)
	frame(mut a)
	mut w := a.world_mut()
	mut assets := w.resource_mut[asset.Assets[AudioSource]]()
	assets.get_mut().insert(h.id, AudioSource.from_pcm([f32(0.75)], 1, 48000)!)
	assets.get_mut().remove(h.id)
	gc_collect()
	// Garbage that would show up if the old block had been reused.
	for _ in 0 .. 100 {
		_ = []f32{len: 48000, init: 9}
	}
	out := frame(mut a)
	assert out.all(it == 0.25)
	a.shutdown()
}

fn test_failed_load_stays_pending() {
	mut a := audio_app(AudioPlugin{
		backend: .manual
	})
	server := a.world().resource[asset.AssetServer]()
	e := spawn_player(mut a, server.load[AudioSource]('fixtures/audio/missing.ogg'))
	for _ in 0 .. 50 {
		frame(mut a)
		time.sleep(time.millisecond)
	}
	assert server.load_state('fixtures/audio/missing.ogg') == .failed
	assert sink(a, e) == none
	a.shutdown()
}

fn test_world_clear_then_shutdown_is_safe() {
	mut a := audio_app(AudioPlugin{
		backend: .manual
	})
	h := add_clip(mut a, []f32{len: 48000, init: 0.1})
	spawn_player(mut a, h)
	frame(mut a)
	mut m := mixer_of(a)
	mut w := a.world_mut()
	// Bypasses hooks and drops resources, AudioOutput (and the schedules)
	// included, so the app cannot update any more.
	w.clear_entities()
	mut out := []f32{len: 2048}
	m.render(mut out)
	assert out[0] == f32(0.1) // still playing; the mixer holds its samples
	a.shutdown()
	assert m.is_shut_down()
	assert m.active_voices() == 0
}

fn test_app_shutdown_is_one_shot_for_audio() {
	mut a := audio_app(AudioPlugin{
		backend: .manual
	})
	h := add_clip(mut a, []f32{len: 100, init: 0.1})
	a.shutdown()
	e := spawn_player(mut a, h)
	frame(mut a)
	frame(mut a)
	assert sink(a, e) == none
	assert mixer_of(a).is_shut_down()
	// AudioPlugin.shutdown is idempotent too.
	AudioPlugin{}.shutdown(mut a)
}

fn test_no_device_keeps_players_pending() {
	os.setenv('SDL_AUDIO_DRIVER', 'volery_no_such_driver', true)
	defer {
		os.unsetenv('SDL_AUDIO_DRIVER')
	}
	mut a := audio_app(AudioPlugin{})
	h := add_clip(mut a, []f32{len: 100, init: 0.1})
	e := spawn_player(mut a, h)
	for _ in 0 .. 3 {
		a.update()
	}
	assert sink(a, e) == none
	assert mixer_of(a).output_state() == .disabled
	a.shutdown()
}
