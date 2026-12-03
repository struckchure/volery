// Module audio is Volery's counterpart of Bevy 0.20's `bevy_audio`: audio
// clips as assets, `AudioPlayer` / `PlaybackSettings` components, the
// `AudioSink` inserted once a sound plays, and `AudioPlugin`. Bevy plays
// through rodio; Volery mixes in V and outputs through SDL3 (D21). See
// README.md for what is supported and deferred.
module audio

import math
import time
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.math as vmath
import volery.pkg.transform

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

// increase_by_percentage scales the linear level by `1 + p / 100`.
pub fn (v Volume) increase_by_percentage(p f32) Volume {
	return Volume.linear(v.amplitude * (1 + p / 100))
}

// decrease_by_percentage scales the linear level by `1 - p / 100`, `p`
// clamped to 0–100.
pub fn (v Volume) decrease_by_percentage(p f32) Volume {
	c := if p < 0 {
		f32(0)
	} else if p > 100 {
		f32(100)
	} else {
		p
	}
	return Volume.linear(v.amplitude * (1 - c / 100))
}

// scale_to_factor scales the linear level by `factor`.
pub fn (v Volume) scale_to_factor(factor f32) Volume {
	return Volume.linear(v.amplitude * factor)
}

// fade_towards interpolates linearly towards `target` by `factor` (0–1).
pub fn (v Volume) fade_towards(target Volume, factor f32) Volume {
	f := if factor < 0 {
		f32(0)
	} else if factor > 1 {
		f32(1)
	} else {
		factor
	}
	return Volume.linear(v.amplitude + (target.amplitude - v.amplitude) * f)
}

// * multiplies two volumes (adds them in dB).
pub fn (a Volume) * (b Volume) Volume {
	return Volume.linear(a.amplitude * b.amplitude)
}

// / divides two volumes (subtracts them in dB).
pub fn (a Volume) / (b Volume) Volume {
	return Volume.linear(if b.amplitude > 0 { a.amplitude / b.amplitude } else { f32(0) })
}

// GlobalVolume scales every sound when it starts (Bevy's `GlobalVolume`).
// As in Bevy, changing it does not affect sounds already playing.
pub struct GlobalVolume {
pub mut:
	volume Volume
}

// GlobalVolume.new returns a global volume.
pub fn GlobalVolume.new(volume Volume) GlobalVolume {
	return GlobalVolume{volume}
}

// PlaybackMode is what happens when a sound ends (Bevy's `PlaybackMode`).
pub enum PlaybackMode {
	// once plays the sound once and does nothing when it ends: the entity
	// and its sink stay, and the sink's `empty()` becomes true.
	once
	// loop repeats the sound until it is stopped.
	loop
	// despawn despawns the entity when the sound ends.
	despawn
	// remove removes the audio components (`AudioPlayer`, the sink,
	// `PlaybackSettings`) when the sound ends.
	remove
}

// PlaybackSettings sets how an `AudioPlayer` plays (Bevy's
// `PlaybackSettings`). They apply when the sound starts; afterwards the
// sink controls it. `start_position` and `duration` are none when unset.
pub struct PlaybackSettings {
pub mut:
	mode   PlaybackMode = .once
	volume Volume
	// speed changes pitch and tempo together, as in Bevy (1 is unchanged).
	speed  f32 = 1
	paused bool
	muted  bool
	// spatial plays the sound from the entity's `GlobalTransform` to the
	// first `SpatialListener`'s ears (a `SpatialAudioSink`).
	spatial bool
	// spatial_scale overrides `DefaultSpatialScale` for this sound.
	spatial_scale ?SpatialScale
	// start_position skips that much of the clip; duration plays at most
	// that much from there (looping repeats that range).
	start_position ?time.Duration
	duration       ?time.Duration
}

// PlaybackSettings.once plays once (Bevy's `PlaybackSettings::ONCE`, the
// default).
pub fn PlaybackSettings.once() PlaybackSettings {
	return PlaybackSettings{}
}

// PlaybackSettings.looping repeats (Bevy's `PlaybackSettings::LOOP`).
pub fn PlaybackSettings.looping() PlaybackSettings {
	return PlaybackSettings{
		mode: .loop
	}
}

// PlaybackSettings.despawn plays once, then despawns the entity (Bevy's
// `PlaybackSettings::DESPAWN`).
pub fn PlaybackSettings.despawn() PlaybackSettings {
	return PlaybackSettings{
		mode: .despawn
	}
}

// PlaybackSettings.remove plays once, then removes the audio components
// (Bevy's `PlaybackSettings::REMOVE`).
pub fn PlaybackSettings.remove() PlaybackSettings {
	return PlaybackSettings{
		mode: .remove
	}
}

// paused returns the settings starting paused.
pub fn (s PlaybackSettings) paused() PlaybackSettings {
	return PlaybackSettings{
		...s
		paused: true
	}
}

// muted returns the settings starting muted.
pub fn (s PlaybackSettings) muted() PlaybackSettings {
	return PlaybackSettings{
		...s
		muted: true
	}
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

// with_spatial returns the settings with `spatial`.
pub fn (s PlaybackSettings) with_spatial(spatial bool) PlaybackSettings {
	return PlaybackSettings{
		...s
		spatial: spatial
	}
}

// with_spatial_scale returns the settings with their own spatial scale.
pub fn (s PlaybackSettings) with_spatial_scale(scale SpatialScale) PlaybackSettings {
	return PlaybackSettings{
		...s
		spatial_scale: scale
	}
}

// with_start_position returns the settings starting `pos` into the clip.
pub fn (s PlaybackSettings) with_start_position(pos time.Duration) PlaybackSettings {
	return PlaybackSettings{
		...s
		start_position: pos
	}
}

// with_duration returns the settings playing at most `d`.
pub fn (s PlaybackSettings) with_duration(d time.Duration) PlaybackSettings {
	return PlaybackSettings{
		...s
		duration: d
	}
}

// AudioPlayer plays an `AudioSource` (Bevy's `AudioPlayer`). It starts once
// its source has loaded; then `AudioPlugin` inserts an `AudioSink` (or a
// `SpatialAudioSink`). It requires `PlaybackSettings` (default: once).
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

// PlaybackDespawnMarker marks a player to despawn when its sound ends
// (Bevy's).
pub struct PlaybackDespawnMarker {}

// PlaybackRemoveMarker marks a player whose audio components go when its
// sound ends (Bevy's).
pub struct PlaybackRemoveMarker {}

// SinkControls is the control surface of `AudioSink` and
// `SpatialAudioSink`, embedded in both (Bevy's `AudioSinkPlayback` trait).
// Bevy's sink talks to rodio's audio thread through `Arc<Mutex<..>>`;
// here the methods only record the wanted state in the component, and
// `PlayQueuedAudio` (PostUpdate, the mixer's only producer) sends what
// changed to the mixer, where a new volume applies at the voice's next 5 ms
// poll and new ear gains at its next 10 ms poll, as rodio's. So they take
// effect at the end of the frame, from any system, even a parallel one.
// `empty()` and `position()` return what `PlayQueuedAudio` last read back
// from the audio thread's atomics (rodio's `get_pos` is also refreshed
// only every 5 ms). The component holds plain values only.
pub struct SinkControls {
mut:
	voice VoiceId
	// finished: the voice ended or was stopped (read back).
	finished bool
	// pos is the read-back position in seconds.
	pos f64
	// Wanted state.
	vol         Volume
	spd         f32 = 1
	want_paused bool
	want_muted  bool
	stopping    bool
	seek_to     f64 = -1
	// ear_l and ear_r are the spatial ear gains (1 when not spatial).
	ear_l f32 = 1
	ear_r f32 = 1
	// What the mixer has been sent.
	sent_vol    f32
	sent_l      f32 = 1
	sent_r      f32 = 1
	sent_speed  f32 = 1
	sent_paused bool
}

// volume returns the sink's volume, also while muted (Bevy's).
pub fn (c &SinkControls) volume() Volume {
	return c.vol
}

// set_volume sets the volume; while muted it applies on `unmute`.
pub fn (mut c SinkControls) set_volume(v Volume) {
	c.vol = v
}

// speed returns the playback speed.
pub fn (c &SinkControls) speed() f32 {
	return c.spd
}

// set_speed changes pitch and tempo together (1 = original); ignored
// unless it is in (0, 256].
pub fn (mut c SinkControls) set_speed(speed f32) {
	if valid_speed(speed) {
		c.spd = speed
	}
}

// play resumes a paused sound.
pub fn (mut c SinkControls) play() {
	c.want_paused = false
}

// pause pauses the sound; it keeps its position.
pub fn (mut c SinkControls) pause() {
	c.want_paused = true
}

// toggle_playback pauses a playing sound or resumes a paused one.
pub fn (mut c SinkControls) toggle_playback() {
	c.want_paused = !c.want_paused
}

// is_paused reports whether the sound is paused.
pub fn (c &SinkControls) is_paused() bool {
	return c.want_paused
}

// mute silences the sound and keeps its volume for `unmute`.
pub fn (mut c SinkControls) mute() {
	c.want_muted = true
}

// unmute restores the volume.
pub fn (mut c SinkControls) unmute() {
	c.want_muted = false
}

// toggle_mute mutes or unmutes.
pub fn (mut c SinkControls) toggle_mute() {
	c.want_muted = !c.want_muted
}

// is_muted reports whether the sound is muted.
pub fn (c &SinkControls) is_muted() bool {
	return c.want_muted
}

// stop stops the sound for good; `empty()` becomes true once the audio
// thread has let it go. (Bevy's stopped sink stays; so does this one.)
pub fn (mut c SinkControls) stop() {
	c.stopping = true
}

// empty reports whether the sound has finished or been stopped (Bevy's
// `empty`).
pub fn (c &SinkControls) empty() bool {
	return c.finished
}

// position returns how far the sound has played from its start position,
// in clip time (a loop keeps counting; 0 after a stop), as rodio's
// `get_pos`. It is read back from the audio thread's last callback.
pub fn (c &SinkControls) position() time.Duration {
	secs := if !c.finished && c.seek_to >= 0 { c.seek_to } else { c.pos }
	return time.Duration(i64(secs * f64(time.second)))
}

// try_seek moves the sound to `pos` from its start position, at the end of
// the frame. Decoded clips can always seek; it fails only for a negative
// position.
pub fn (mut c SinkControls) try_seek(pos time.Duration) ! {
	if pos < 0 {
		return error('audio: cannot seek to a negative position')
	}
	c.seek_to = pos.seconds()
}

// voice returns the mixer voice the sink plays on.
pub fn (c &SinkControls) voice() VoiceId {
	return c.voice
}

// mixer_volume is the volume the mixer plays at: 0 while muted.
fn (c &SinkControls) mixer_volume() f32 {
	return if c.want_muted { f32(0) } else { c.vol.to_linear() }
}

// sync sends the mixer what changed since the last frame. A command that
// finds the queue full is retried next frame.
fn (mut c SinkControls) sync(mut m Mixer) {
	if c.finished || !c.voice.is_valid() {
		return
	}
	if c.stopping {
		m.stop(c.voice)
		return
	}
	if c.seek_to >= 0 && m.seek(c.voice, c.seek_to) {
		c.seek_to = -1
	}
	if c.spd != c.sent_speed && m.set_speed(c.voice, c.spd) {
		c.sent_speed = c.spd
	}
	v := c.mixer_volume()
	if v != c.sent_vol && m.set_volume(c.voice, v) {
		c.sent_vol = v
	}
	if (c.ear_l != c.sent_l || c.ear_r != c.sent_r) && m.set_ear_gains(c.voice, c.ear_l, c.ear_r) {
		c.sent_l = c.ear_l
		c.sent_r = c.ear_r
	}
	if c.want_paused != c.sent_paused && m.set_paused(c.voice, c.want_paused) {
		c.sent_paused = c.want_paused
	}
	c.pos = m.position(c.voice)
}

fn (mut c SinkControls) retire(r Retired) {
	c.finished = true
	c.pos = r.position
	c.seek_to = -1
}

// stop_voice stops the voice when its sink is removed, replaced or
// despawned (Bevy stops it in the sink's `Drop`). The stop is never lost:
// see `Mixer.stop`.
fn (c &SinkControls) stop_voice(mut dw ecs.DeferredWorld) {
	if !c.voice.is_valid() {
		return
	}
	// `World.get_resource`, not `DeferredWorld.resource`: V's unused-code pass
	// drops the latter's instantiation in some apps (examples/audio/pitch.v).
	out := dw.world().get_resource[AudioOutput]() or { return }
	mut m := out.mixer
	m.stop(c.voice)
}

// AudioSink is the playing sound of a non-spatial `AudioPlayer` entity
// (Bevy's `AudioSink`), with the `SinkControls` methods. Removing it (or
// despawning the entity) stops the sound. As in Bevy, an entity that keeps
// its `AudioPlayer` without a sink plays again: remove both, or despawn,
// to stop for good.
pub struct AudioSink {
	SinkControls
}

// on_discard stops the voice (see `SinkControls.stop_voice`).
pub fn (s &AudioSink) on_discard(mut dw ecs.DeferredWorld, _ ecs.HookContext) {
	s.stop_voice(mut dw)
}

// SpatialAudioSink is the playing sound of a spatial `AudioPlayer` entity
// (Bevy's `SpatialAudioSink`): `SinkControls` plus emitter and ear
// positions, which `AudioPlugin` keeps up to date from the entity's
// `GlobalTransform` and the first `SpatialListener`.
pub struct SpatialAudioSink {
	SinkControls
mut:
	emitter   vmath.Vec3
	left_ear  vmath.Vec3
	right_ear vmath.Vec3
}

// on_discard stops the voice (see `SinkControls.stop_voice`).
pub fn (s &SpatialAudioSink) on_discard(mut dw ecs.DeferredWorld, _ ecs.HookContext) {
	s.stop_voice(mut dw)
}

// set_ears_position places the ears (already scaled).
pub fn (mut s SpatialAudioSink) set_ears_position(left vmath.Vec3, right vmath.Vec3) {
	s.left_ear = left
	s.right_ear = right
	s.update_ears()
}

// set_listener_position places the ears `gap` apart along the listener's
// local X axis (Bevy's `set_listener_position`).
pub fn (mut s SpatialAudioSink) set_listener_position(t transform.Transform, gap f32) {
	s.set_ears_position(t.translation + t.left().mul_scalar(gap / 2), t.translation +
		t.right().mul_scalar(gap / 2))
}

// set_emitter_position places the sound (already scaled).
pub fn (mut s SpatialAudioSink) set_emitter_position(pos vmath.Vec3) {
	s.emitter = pos
	s.update_ears()
}

// emitter_position returns where the sound is (scaled).
pub fn (s &SpatialAudioSink) emitter_position() vmath.Vec3 {
	return s.emitter
}

// ears_position returns where the ears are (scaled).
pub fn (s &SpatialAudioSink) ears_position() (vmath.Vec3, vmath.Vec3) {
	return s.left_ear, s.right_ear
}

fn (mut s SpatialAudioSink) update_ears() {
	s.ear_l, s.ear_r = ear_gains(s.emitter, s.left_ear, s.right_ear)
}

// ear_gains is rodio 0.22's `Spatial::set_positions`, the formula Bevy 0.20
// plays spatial sounds with (D21): per ear, inverse-square distance
// falloff clamped at 1, times a level difference of up to ±25 % from the
// difference of the two distances over the ear gap. No HRTF, no Doppler.
pub fn ear_gains(emitter vmath.Vec3, left vmath.Vec3, right vmath.Vec3) (f32, f32) {
	left_dist_sq := left.distance_squared(emitter)
	right_dist_sq := right.distance_squared(emitter)
	max_diff := f32(math.sqrt(f64(left.distance_squared(right))))
	left_dist := f32(math.sqrt(f64(left_dist_sq)))
	right_dist := f32(math.sqrt(f64(right_dist_sq)))
	left_diff := min1(((left_dist - right_dist) / max_diff + 1) / 4 + 0.5)
	right_diff := min1(((right_dist - left_dist) / max_diff + 1) / 4 + 0.5)
	return left_diff * min1(1 / left_dist_sq), right_diff * min1(1 / right_dist_sq)
}

fn min1(x f32) f32 {
	return if x < 1 { x } else { f32(1) }
}

// SpatialListener is where spatial sounds are heard from (Bevy's
// `SpatialListener`): two ears at offsets from its `GlobalTransform`. Only
// the first listener is used. Requires `Transform`.
pub struct SpatialListener {
pub mut:
	left_ear_offset  vmath.Vec3 = vmath.Vec3{-2, 0, 0}
	right_ear_offset vmath.Vec3 = vmath.Vec3{2, 0, 0}
}

// SpatialListener.new puts the ears `gap` apart on the X axis (Bevy's
// default gap is 4).
pub fn SpatialListener.new(gap f32) SpatialListener {
	return SpatialListener{
		left_ear_offset:  vmath.Vec3{-gap / 2, 0, 0}
		right_ear_offset: vmath.Vec3{gap / 2, 0, 0}
	}
}

// required returns the components `SpatialListener` requires.
pub fn (l SpatialListener) required() []ecs.Required {
	return [ecs.require(transform.from_xyz(0, 0, 0))]
}

// SpatialScale scales emitter and listener positions before the falloff
// (Bevy's `SpatialScale`): the distance units of the audio world.
pub struct SpatialScale {
pub:
	scale vmath.Vec3 = vmath.Vec3{1, 1, 1}
}

// SpatialScale.new scales all three axes by `s`.
pub fn SpatialScale.new(s f32) SpatialScale {
	return SpatialScale{vmath.Vec3{s, s, s}}
}

// SpatialScale.new_2d scales X and Y by `s` and flattens Z.
pub fn SpatialScale.new_2d(s f32) SpatialScale {
	return SpatialScale{vmath.Vec3{s, s, 0}}
}

// DefaultSpatialScale is the scale of spatial sounds without their own
// (Bevy's `DefaultSpatialScale`; `AudioPlugin.default_spatial_scale`).
pub struct DefaultSpatialScale {
pub mut:
	scale SpatialScale
}
