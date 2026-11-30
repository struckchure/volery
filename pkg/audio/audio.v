// Module audio is Volery's counterpart of Bevy 0.20's `bevy_audio`: audio
// clips as assets, `AudioPlayer` / `PlaybackSettings` components, the
// `AudioSink` inserted once a sound plays, and `AudioPlugin`. Bevy plays
// through rodio; Volery mixes in V and outputs through SDL3 (D21). First
// slice: Ogg Vorbis clips played once, at a fixed volume and speed. See
// README.md for what is supported and deferred.
module audio

import math
import volery.pkg.asset
import volery.pkg.ecs

// Volume is a sound's level (Bevy's `Volume`): linear amplitude, 1 being
// unchanged.
pub struct Volume {
	amplitude f32 = 1
}

// Volume.linear is a linear amplitude factor (Bevy's `Volume::Linear`).
pub fn Volume.linear(v f32) Volume {
	return Volume{
		amplitude: if v > 0 { v } else { 0 }
	}
}

// Volume.decibels is a level in dB (Bevy's `Volume::Decibels`); 0 dB is
// unchanged.
pub fn Volume.decibels(db f32) Volume {
	return Volume.linear(f32(math.pow(10, f64(db) / 20)))
}

// Volume.silent is no sound (Bevy's `Volume::SILENT`).
pub fn Volume.silent() Volume {
	return Volume{
		amplitude: 0
	}
}

// to_linear returns the linear amplitude.
pub fn (v Volume) to_linear() f32 {
	return v.amplitude
}

// to_decibels returns the level in dB (-inf when silent).
pub fn (v Volume) to_decibels() f32 {
	return f32(20 * math.log10(f64(v.amplitude)))
}

// PlaybackMode is what happens when a sound ends (Bevy's `PlaybackMode`).
// Only `once` exists in this slice; Bevy's `Loop`, `Despawn` and `Remove`
// come later.
pub enum PlaybackMode {
	// once plays the sound once and does nothing when it ends: the entity
	// and its `AudioSink` stay, and `AudioSink.empty()` becomes true.
	once
}

// PlaybackSettings sets how an `AudioPlayer` plays (Bevy's
// `PlaybackSettings`). Volume and speed apply when the sound starts; live
// changes, pause, mute, start position, duration and spatial playback come
// later.
pub struct PlaybackSettings {
pub:
	mode   PlaybackMode = .once
	volume Volume
	// speed changes pitch and tempo together, as in Bevy (1 is unchanged).
	speed f32 = 1
}

// PlaybackSettings.once plays once (Bevy's `PlaybackSettings::ONCE`, the
// default).
pub fn PlaybackSettings.once() PlaybackSettings {
	return PlaybackSettings{}
}

// with_volume returns the settings with `volume` (Bevy's `with_volume`).
pub fn (s PlaybackSettings) with_volume(volume Volume) PlaybackSettings {
	return PlaybackSettings{
		...s
		volume: volume
	}
}

// with_speed returns the settings with `speed` (Bevy's `with_speed`).
pub fn (s PlaybackSettings) with_speed(speed f32) PlaybackSettings {
	return PlaybackSettings{
		...s
		speed: speed
	}
}

// AudioPlayer plays an `AudioSource` (Bevy's `AudioPlayer`). It starts once
// its source has loaded; then `AudioPlugin` inserts an `AudioSink`. It
// requires `PlaybackSettings` (default: once).
pub struct AudioPlayer {
pub:
	handle asset.Handle[AudioSource]
}

// AudioPlayer.new plays `handle` (Bevy's `AudioPlayer::new`).
pub fn AudioPlayer.new(handle asset.Handle[AudioSource]) AudioPlayer {
	return AudioPlayer{handle}
}

// required returns the components `AudioPlayer` requires.
pub fn (p AudioPlayer) required() []ecs.Required {
	return [ecs.require(PlaybackSettings{})]
}

// AudioSink is the playing sound of an `AudioPlayer` entity (Bevy's
// `AudioSink`). Removing it (or despawning the entity) stops the sound.
// As in Bevy, an entity that keeps its `AudioPlayer` without a sink plays
// again: remove both, or despawn, to stop for good.
pub struct AudioSink {
mut:
	voice    VoiceId
	finished bool
}

// empty reports whether the sound has finished or been stopped (Bevy's
// `AudioSink::empty`).
pub fn (s &AudioSink) empty() bool {
	return s.finished
}

// voice returns the mixer voice the sink plays on.
pub fn (s &AudioSink) voice() VoiceId {
	return s.voice
}

// on_discard stops the voice when the sink is removed, replaced or
// despawned (Bevy stops it in the sink's `Drop`). The stop is never lost:
// see `Mixer.stop`.
pub fn (s &AudioSink) on_discard(mut dw ecs.DeferredWorld, _ ecs.HookContext) {
	if !s.voice.is_valid() || !dw.contains_resource[AudioOutput]() {
		return
	}
	mut m := dw.resource[AudioOutput]().mixer
	m.stop(s.voice)
}
