module audio

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.log as vlog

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

// AudioPlugin registers `AudioSource` and its loader, the playback system
// and the mixer (Bevy's `AudioPlugin`). Its sizes are fixed for the app's
// life: a sound that finds every voice or the command queue full is not
// started that frame (warning) and is retried on later frames.
pub struct AudioPlugin {
pub:
	voices           int          = 32
	command_capacity int          = 256
	sample_rate      int          = 48000
	backend          AudioBackend = .device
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
	a.add_systems(app.post_update, ecs.system(PlayQueuedAudio{}))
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

// PlayQueuedAudio retires finished voices, marking their sinks empty, then
// starts every `AudioPlayer` without a sink whose source has loaded and
// gives it an `AudioSink` (Bevy's `play_queued_audio_system` and
// `cleanup_finished_audio`, in `PostUpdate`). It is the only producer of
// mixer commands besides `AudioSink`'s removal hook, both on the main
// thread.
pub struct PlayQueuedAudio {
mut:
	world          ecs.WorldAccess
	warned_output  bool
	warned_full    bool
	warned_invalid map[u64]bool
}

// run retires and starts sounds.
pub fn (mut s PlayQueuedAudio) run() ! {
	mut w := s.world.get_mut()
	out := w.get_resource[AudioOutput]() or { return }
	mut m := out.mixer
	sink_id := w.register_component[AudioSink]()
	for r in m.poll() {
		e := ecs.Entity.from_bits(r.owner)
		if p := w.get_mut_by_id(e, sink_id) {
			mut snk := unsafe { &AudioSink(p) }
			if snk.voice == r.voice {
				snk.finished = true
			}
		}
	}
	if m.is_shut_down() {
		return
	}
	assets := w.get_resource[asset.Assets[AudioSource]]() or { return }
	player_id := w.register_component[AudioPlayer]()
	for e in w.entities_with_id(player_id) {
		if _ := w.get_by_id(e, sink_id) {
			continue
		}
		player := w.get[AudioPlayer](e) or { continue }
		src := assets.get_handle(player.handle) or { continue }
		settings := w.get[PlaybackSettings](e) or { &PlaybackSettings{} }
		voice := m.play(src, settings.volume.to_linear(), settings.speed, e.to_bits()) or {
			s.rejected(err, e)
			if m.output_state() in [.disabled, .shut_down] {
				// Nothing will play this frame; keep players pending.
				break
			}
			continue
		}
		s.warned_full = false
		w.insert(e, AudioSink{
			voice: voice
		})!
	}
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
