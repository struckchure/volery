module audio

import math
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.log as vlog
import volery.pkg.math as vmath
import volery.pkg.transform

const log = vlog.target('volery.audio')

// AudioBackend is what drives the mixer.
pub enum AudioBackend {
	// device opens the default playback device through SDL3 at the first
	// sound. Without a device, a warning is logged, output stays disabled
	// and players stay pending (they never report completion).
	device
	// manual opens nothing: the app renders with
	// `AudioOutput.mixer.render` (tests, offline rendering).
	manual
}

// AudioPlugin registers `AudioSource` and its loader, the playback systems,
// `GlobalVolume`, `DefaultSpatialScale` and the mixer (Bevy's
// `AudioPlugin`). Its sizes are fixed for the app's life: a sound that
// finds every voice or the command queue full is not started that frame
// (warning) and is retried on later frames.
pub struct AudioPlugin {
pub:
	global_volume         GlobalVolume
	default_spatial_scale SpatialScale
	voices                int          = 32
	command_capacity      int          = 256
	sample_rate           int          = 48000
	backend               AudioBackend = .device
}

// AudioOutput holds the app's mixer (Bevy's `AudioOutput`, which holds
// rodio's stream).
pub struct AudioOutput {
pub:
	mixer &Mixer = unsafe { nil }
}

// build registers the asset, loader, components and system, creates the
// mixer (it opens no device until a sound plays) and registers the
// `volery.audio` shutdown hook that closes it.
pub fn (p AudioPlugin) build(mut a app.App) {
	asset.init_asset[AudioSource](mut a)
	asset.register_loader[AudioLoader, AudioSource, AudioLoaderSettings](mut a, AudioLoader{})
	mut w := a.world_mut()
	w.register_component[AudioPlayer]()
	w.register_component[PlaybackSettings]()
	w.register_component[AudioSink]()
	w.register_component[SpatialAudioSink]()
	w.register_component[SpatialListener]()
	w.register_component[PlaybackDespawnMarker]()
	w.register_component[PlaybackRemoveMarker]()
	a.insert_resource(p.global_volume)
	a.insert_resource(DefaultSpatialScale{p.default_spatial_scale})
	cfg := MixerConfig{
		voices:           p.voices
		command_capacity: p.command_capacity
		sample_rate:      p.sample_rate
	}
	mut mixer := new_mixer_for(p.backend, cfg) or {
		log.error('${err.msg()}; audio is off')
		return
	}
	a.insert_resource(AudioOutput{mixer})
	// Bevy's `AudioPlaybackSystems`, after transform propagation (for
	// spatial positions).
	propagate := ecs.set(transform.TransformSystems.propagate)
	a.add_systems(app.post_update, ecs.chain([
		ecs.group([ecs.system(UpdateEmitterPositions{}), ecs.system(UpdateListenerPositions{})]),
		ecs.system(PlayQueuedAudio{}),
	]).after(propagate))
	a.add_shutdown_hook('volery.audio', fn [mut mixer] (mut _ app.App) {
		mixer.shutdown()
	}) or { log.error('${err.msg()}') }
}

fn new_mixer_for(backend AudioBackend, cfg MixerConfig) !&Mixer {
	return match backend {
		.device { Mixer.new_device(cfg)! }
		.manual { Mixer.new(cfg)! }
	}
}

// shutdown closes the app's audio output now (also done by the app's
// `volery.audio` shutdown hook). Audio cannot be reopened in this app.
pub fn (p AudioPlugin) shutdown(mut a app.App) {
	if out := a.world().get_resource[AudioOutput]() {
		mut m := out.mixer
		m.shutdown()
	}
}

// PlayQueuedAudio retires finished voices, marking their sinks empty,
// despawns or strips finished `despawn` / `remove` players, sends each
// sink's changed controls to the mixer, then starts every `AudioPlayer`
// without a sink whose source has loaded and gives it an `AudioSink` or
// `SpatialAudioSink` (Bevy's `play_queued_audio_system` and
// `cleanup_finished_audio`, in `PostUpdate`; rodio's controls). It is the
// only producer of mixer commands besides the sinks' removal hooks, both
// on the main thread.
pub struct PlayQueuedAudio {
mut:
	world          ecs.WorldAccess
	warned_output  bool
	warned_full    bool
	warned_invalid map[u64]bool
	warned_spatial bool
}

// sink_at returns the controls of `e`'s sink of either kind, written
// without change marks (Bevy's sinks change inside rodio, not the ECS).
fn sink_at(w &ecs.World, e ecs.Entity, sink_id ecs.ComponentId, spatial_id ecs.ComponentId) ?voidptr {
	if p := w.get_by_id(e, sink_id) {
		return p
	}
	return w.get_by_id(e, spatial_id)
}

// run retires, cleans up, syncs and starts sounds.
pub fn (mut s PlayQueuedAudio) run() ! {
	mut w := s.world.get_mut()
	out := w.get_resource[AudioOutput]() or { return }
	mut m := out.mixer
	sink_id := w.register_component[AudioSink]()
	spatial_id := w.register_component[SpatialAudioSink]()
	for r in m.poll() {
		e := ecs.Entity.from_bits(r.owner)
		if p := sink_at(w, e, sink_id, spatial_id) {
			mut c := unsafe { &SinkControls(p) }
			if c.voice == r.voice {
				c.retire(r)
			}
		}
	}
	if m.is_shut_down() {
		return
	}
	player_id := w.register_component[AudioPlayer]()
	for e in w.entities_with_id(w.register_component[PlaybackDespawnMarker]()) {
		if _ := w.get_by_id(e, player_id) {
			if p := sink_at(w, e, sink_id, spatial_id) {
				if unsafe { &SinkControls(p) }.finished {
					w.despawn(e)
				}
			}
		}
	}
	for e in w.entities_with_id(w.register_component[PlaybackRemoveMarker]()) {
		if _ := w.get_by_id(e, player_id) {
			if p := sink_at(w, e, sink_id, spatial_id) {
				if unsafe { &SinkControls(p) }.finished {
					w.remove[RemoveOnEnd](e)!
				}
			}
		}
	}
	for id in [sink_id, spatial_id] {
		for e in w.entities_with_id(id) {
			if p := w.get_by_id(e, id) {
				mut c := unsafe { &SinkControls(p) }
				c.sync(mut m)
			}
		}
	}
	assets := w.get_resource[asset.Assets[AudioSource]]() or { return }
	global := w.get_resource[GlobalVolume]() or { &GlobalVolume{} }
	for e in w.entities_with_id(player_id) {
		if _ := sink_at(w, e, sink_id, spatial_id) {
			continue
		}
		player := w.get[AudioPlayer](e) or { continue }
		src := assets.get_handle(player.handle) or { continue }
		settings := w.get[PlaybackSettings](e) or { &PlaybackSettings{} }
		s.start(mut w, mut m, e, src, settings, global.volume) or {
			s.rejected(err, e)
			if m.output_state() in [.disabled, .shut_down] {
				// Nothing will play this frame; keep players pending.
				break
			}
			continue
		}
		s.warned_full = false
	}
}

// RemoveOnEnd is what `PlaybackMode.remove` removes (Bevy's tuple).
@[volery.ecs.Bundle]
struct RemoveOnEnd {
	player   AudioPlayer
	sink     AudioSink
	spatial  SpatialAudioSink
	settings PlaybackSettings
	marker   PlaybackRemoveMarker
}

// start plays `src` for `e` as its settings say and inserts its sink and
// mode marker. Volume is `settings.volume × global`, fixed at the start
// (Bevy's `GlobalVolume`).
fn (mut s PlayQueuedAudio) start(mut w ecs.World, mut m Mixer, e ecs.Entity, src &AudioSource, settings &PlaybackSettings, global Volume) ! {
	rate := f64(src.sample_rate)
	mut first := 0
	if sp := settings.start_position {
		first = int(math.round(sp.seconds() * rate))
	}
	mut last := 0 // the clip's end
	if d := settings.duration {
		last = first + int(math.round(d.seconds() * rate))
		if last <= first {
			last = first
		}
	}
	mut ctl := SinkControls{
		vol:         settings.volume * global
		spd:         settings.speed
		want_paused: settings.paused
		want_muted:  settings.muted
		sent_speed:  settings.speed
		sent_paused: settings.paused
	}
	mut spatial := SpatialAudioSink{}
	if settings.spatial {
		scale := s.spatial_scale(w, settings)
		left, right := s.ear_positions(mut w)
		mut emitter := vmath.vec3_zero
		if gt := w.get[transform.GlobalTransform](e) {
			emitter = gt.translation()
		} else {
			log.warn('spatial AudioPlayer ${e} has no GlobalTransform; using zero')
		}
		spatial.emitter = emitter * scale
		spatial.left_ear = left * scale
		spatial.right_ear = right * scale
		ctl.ear_l, ctl.ear_r = ear_gains(spatial.emitter, spatial.left_ear, spatial.right_ear)
	}
	ctl.sent_vol = ctl.mixer_volume()
	ctl.sent_l, ctl.sent_r = ctl.ear_l, ctl.ear_r
	if first >= src.frames || (last > 0 && last == first) {
		// Nothing to play: an empty range ends at once, as rodio's.
		first = src.frames
		last = src.frames
	}
	ctl.voice = m.play_with(src, e.to_bits(),
		volume:  ctl.sent_vol
		gain_l:  ctl.sent_l
		gain_r:  ctl.sent_r
		speed:   settings.speed
		start:   first
		end:     last
		looping: settings.mode == .loop
		spatial: settings.spatial
		paused:  settings.paused
	)!
	if settings.spatial {
		spatial.SinkControls = ctl
		w.insert(e, spatial)!
	} else {
		w.insert(e, AudioSink{
			SinkControls: ctl
		})!
	}
	match settings.mode {
		.despawn { w.insert(e, PlaybackDespawnMarker{})! }
		.remove { w.insert(e, PlaybackRemoveMarker{})! }
		else {}
	}
}

fn (s &PlayQueuedAudio) spatial_scale(w &ecs.World, settings &PlaybackSettings) vmath.Vec3 {
	if sc := settings.spatial_scale {
		return sc.scale
	}
	if d := w.get_resource[DefaultSpatialScale]() {
		return d.scale.scale
	}
	return vmath.vec3_one
}

// ear_positions returns the first `SpatialListener`'s ears in world space,
// or the default listener's offsets without one (Bevy's `EarPositions`).
fn (mut s PlayQueuedAudio) ear_positions(mut w ecs.World) (vmath.Vec3, vmath.Vec3) {
	// `register_component` (idempotent) and `get_by_id` instead of
	// `component_id[SpatialListener]` and `get[SpatialListener]`: V's unused-code
	// pass drops those instantiations in apps that never name `SpatialListener`
	// themselves (examples/audio/pitch.v failed to link).
	lid := w.register_component[SpatialListener]()
	ls := w.entities_with_id(lid)
	if ls.len > 1 && !s.warned_spatial {
		log.warn('multiple SpatialListeners found; using ${ls[0]}')
		s.warned_spatial = true
	}
	for le in ls {
		lp := w.get_by_id(le, lid) or { continue }
		l := unsafe { &SpatialListener(lp) }
		gt := w.get[transform.GlobalTransform](le) or { continue }
		return gt.transform_point(l.left_ear_offset), gt.transform_point(l.right_ear_offset)
	}
	d := SpatialListener{}
	return d.left_ear_offset, d.right_ear_offset
}

fn (mut s PlayQueuedAudio) rejected(err IError, e ecs.Entity) {
	if err is PlayError {
		match err.reason {
			.no_output, .closed {
				if !s.warned_output {
					log.warn('${err.msg()}; audio players stay pending')
					s.warned_output = true
				}
			}
			.voices_full, .queue_full {
				if !s.warned_full {
					log.warn('${err.msg()}; sounds wait for a free voice')
					s.warned_full = true
				}
			}
			.invalid {
				if !s.warned_invalid[e.to_bits()] {
					log.warn('${err.msg()} (entity ${e})')
					s.warned_invalid[e.to_bits()] = true
				}
			}
		}
		return
	}
	log.warn(err.msg())
}

// UpdateEmitterPositions moves spatial sounds whose `GlobalTransform` or
// settings changed (Bevy's `update_emitter_positions`).
pub struct UpdateEmitterPositions {
mut:
	emitters ecs.Query[EmitterItem]
	scale    ecs.Res[DefaultSpatialScale]
}

struct EmitterItem {
	gt       &transform.GlobalTransform
	settings &PlaybackSettings
	changed  ecs.Or[EmitterChanged]
mut:
	sink &SpatialAudioSink
}

struct EmitterChanged {
	gt       ecs.Changed[transform.GlobalTransform]
	settings ecs.Changed[PlaybackSettings]
}

fn (mut s UpdateEmitterPositions) run() ! {
	for mut row in s.emitters.iter_mut() {
		sc := scale_of(row.settings, s.scale.get())
		row.sink.set_emitter_position(row.gt.translation() * sc)
	}
}

fn scale_of(settings &PlaybackSettings, d &DefaultSpatialScale) vmath.Vec3 {
	if sc := settings.spatial_scale {
		return sc.scale
	}
	return d.scale.scale
}

// UpdateListenerPositions moves every spatial sound's ears when the
// listener (or the default scale) changed (Bevy's
// `update_listener_positions`).
pub struct UpdateListenerPositions {
mut:
	sinks     ecs.Query[ListenerSinkItem]
	changed   ecs.Query[ChangedListenerItem]
	listeners ecs.Query[ListenerItem]
	scale     ecs.Res[DefaultSpatialScale]
	warned    bool
}

struct ListenerSinkItem {
	settings &PlaybackSettings
mut:
	sink &SpatialAudioSink
}

struct ChangedListenerItem {
	entity  ecs.Entity
	with    ecs.With[SpatialListener]
	changed ecs.Or[ListenerChanged]
}

struct ListenerChanged {
	listener ecs.Changed[SpatialListener]
	gt       ecs.Changed[transform.GlobalTransform]
	settings ecs.Changed[PlaybackSettings]
}

struct ListenerItem {
	entity   ecs.Entity
	gt       &transform.GlobalTransform
	listener &SpatialListener
}

fn (mut s UpdateListenerPositions) run() ! {
	if !s.scale.is_changed() && s.changed.is_empty() {
		return
	}
	d := SpatialListener{}
	mut left := d.left_ear_offset
	mut right := d.right_ear_offset
	mut n := 0
	for l in s.listeners.iter() {
		if n == 0 {
			left = l.gt.transform_point(l.listener.left_ear_offset)
			right = l.gt.transform_point(l.listener.right_ear_offset)
		}
		n++
	}
	if n > 1 && !s.warned {
		log.warn('multiple SpatialListeners found; using the first')
		s.warned = true
	}
	for mut row in s.sinks.iter_mut() {
		sc := scale_of(row.settings, s.scale.get())
		row.sink.set_ears_position(left * sc, right * sc)
	}
}
