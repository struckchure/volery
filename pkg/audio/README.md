# volery.pkg.audio

Bevy 0.20.1's `bevy_audio` in V, rebuilt on Volery's own mixer and SDL3 output
(D21) instead of rodio. Phase 10: the first slice (T10b–T10g in
[the plan](../../tasks/16-11-26-phase-10-audio-first-slice-plan.md)) played an
Ogg Vorbis clip once; T10h–T10k added live sink controls, the playback modes
and settings, `GlobalVolume`, spatial audio and WAV behind `-d volery_wav`.

## Supported

- **`AudioSource`** assets from `.ogg` / `.oga` (Ogg Vorbis), decoded fully
  on the asset IO pool by `volery.internal.stb_vorbis` (stb_vorbis v1.25,
  `vendor/stb`), and, built with `-d volery_wav` (Bevy's `wav` feature), from
  `.wav` by `volery.internal.dr_wav` (dr_wav v0.14.6, `vendor/dr_libs`: PCM,
  float, A-law, µ-law, ADPCM; RIFF, RIFX, RF64, Wave64). The loader picks the
  decoder from the file's first bytes. Mono and stereo, 1 Hz–384 kHz, at most
  2^26 samples. Corrupt headers fail the load; a truncated body decodes to
  the frames before the cut. `AudioSource.from_pcm` builds a clip from
  samples; **`Pitch`** (`Pitch.new(hz, duration).source()`) renders rodio's
  48 kHz sine.
- **AAC** (Phase 14 T14d): ADTS `.aac` with `-d volery_aac` and MP4 / M4A
  (`.m4a`, `.mp4`) with `-d volery_mp4` (Bevy's `aac` and `mp4` features;
  `-d volery_audio_all_formats` turns both on), decoded by
  `volery.pkg.audio.aac`: AAC-LC (symphonia's scope), mono and stereo,
  every sample rate; HE-AAC files play their AAC-LC core. MP4 clips are
  trimmed of encoder priming and padding (edit list or Apple's `iTunSMPB`);
  ADTS has no such info and keeps the priming. The decoder is Volery's V
  code; its data tables (`aac/tables.v`) are symphonia's, under the MPL-2.0.
- **`AudioPlayer`** (requires `PlaybackSettings`) and **`PlaybackSettings`**
  with Bevy's fields: `mode` (`.once`, `.loop`, `.despawn`, `.remove`;
  constructors `once()`, `looping()`, `despawn()`, `remove()`), `volume`,
  `speed`, `paused`, `muted`, `spatial`, `spatial_scale`, `start_position`,
  `duration` (builders `paused()`, `muted()`, `with_volume`, `with_speed`,
  `with_spatial`, `with_spatial_scale`, `with_start_position`,
  `with_duration`). `start_position` skips into the clip, `duration` caps
  what plays from there; `.loop` repeats that range. `.despawn` despawns the
  entity and `.remove` removes `AudioPlayer`, the sink, `PlaybackSettings` and
  the marker once the sound is empty (`PlaybackDespawnMarker`,
  `PlaybackRemoveMarker`, as Bevy).
- **`Volume`** (`linear`, `decibels`, `silent`, `to_linear`, `to_decibels`,
  `increase_by_percentage`, `decrease_by_percentage`, `scale_to_factor`,
  `fade_towards`, `*`, `/`) and **`GlobalVolume`**
  (`AudioPlugin.global_volume`), which, as in Bevy, scales a sound only when
  it starts: the sink's volume is `settings.volume × global`.
- **`AudioSink`** and **`SpatialAudioSink`**, inserted when the sound starts,
  with Bevy's `AudioSinkPlayback` surface (embedded `SinkControls`):
  `volume` / `set_volume`, `speed` / `set_speed`, `play`, `pause`,
  `toggle_playback`, `is_paused`, `mute`, `unmute`, `toggle_mute`,
  `is_muted` (the volume is kept while muted), `stop`, `empty`, `position`
  and `try_seek`. Removing a sink (or despawning) stops its sound; Once mode
  leaves the entity and the sink in place, as in Bevy.
- **Spatial audio**: `PlaybackSettings.spatial` plays the sound from the
  entity's `GlobalTransform` to the first **`SpatialListener`**'s ears
  (`SpatialListener.new(gap)`, default gap 4; requires `Transform`), scaled
  by `spatial_scale` or the **`DefaultSpatialScale`** resource
  (`AudioPlugin.default_spatial_scale`, **`SpatialScale.new` / `new_2d`**).
  `UpdateEmitterPositions` and `UpdateListenerPositions` follow changed
  transforms, listeners and settings after transform propagation, as Bevy's
  systems do. `SpatialAudioSink.set_emitter_position`, `set_ears_position`,
  `set_listener_position` place them by hand; `ear_gains` is the formula.
- **`AudioPlugin{global_volume, default_spatial_scale, voices: 32,
  command_capacity: 256, sample_rate: 48000, backend: .device}`** and the
  **`AudioOutput`** resource holding the `Mixer`. `backend: .manual` opens no
  device: the app calls `AudioOutput.mixer.render` (tests, offline
  rendering, the examples' default).

## Design (D21, D7)

- **Mixer kernel** (`mixer.v`): a fixed voice pool; per voice, linear
  interpolation at a step of `source rate / output rate × speed` (speed
  changes pitch and tempo, as rodio's, and can change while playing), a
  played range that may loop (the seam interpolates to the range start),
  pause, seek, per-ear gains, accumulation into interleaved f32 stereo, then
  a final clamp to [-1, 1]. A spatial stereo clip is summed to mono before
  the ear gains, as rodio does. The same `MixerCore.mix` runs in `Mixer.render` (tests) and
  in the SDL3 callback (`output.v`), which splits each demand into chunks of
  at most `chunk_frames` (1024) frames in a preallocated buffer. The callback
  allocates, locks, frees and logs nothing, and touches no GC-scanned memory:
  the core is C `calloc`ed plain values.
- **Gain cadence (rodio's, chosen by the user 2026-12-03, D21):** control
  changes reach the audio thread at the next callback (the command ring is
  drained at the start of every callback; at most `chunk_frames` later,
  21 ms at 1024 frames and 48 kHz). A voice then picks up a new volume (or
  mute) as a step at its next 5 ms poll (`volume_poll_ms`) and new spatial
  ear gains at its next 10 ms poll (`spatial_poll_ms`), as rodio's
  `Player` and `SpatialPlayer` `periodic_access` do. The polls are counted
  in source samples (`ms × rate × channels / 1000`, truncated), the first
  before the first sample, so speed shortens them and seeks do not reset
  them. The steps can click, as Bevy's do. Speed, pause, seek and stop
  apply at the callback boundary.
- **Transport** (`transport.v`): a single-producer, single-consumer ring of
  plain-value commands (`Play`, `Stop`, `SetGain`, `SetSpeed`, `Pause`,
  `Seek`) from the main thread; per-slot atomics read back the retired
  generation and the played position.
- **Sinks** (`audio.v`, Spec §7 "`Arc<Mutex<…>>` sinks"): a sink component
  holds plain values only. Its methods record the wanted state; once a frame
  `PlayQueuedAudio` (exclusive, `PostUpdate`, the mixer's only producer)
  sends what changed and reads back `empty()` and `position()` from the
  atomics, without change-marking the sinks (Bevy's change inside rodio). A
  command that finds the ring full is retried next frame. So controls work
  from any system, parallel ones included, and take effect at the end of the
  frame.
- **Ownership** (`runtime.v`): the main thread owns voice slots. A clip's
  samples are a `malloc_noscan` block (never scanned); the asset value and the
  `Mixer`'s slot table both root it, so a playing clip survives asset removal,
  replacement or reload. The slot keeps its root until the audio side reports
  the voice retired (end or Stop); stale `VoiceId`s (slot + never-reused
  generation) cannot touch a recycled slot.
- **Spatial** (`ear_gains`): rodio 0.22.2's `Spatial::set_positions`
  (`~/.cargo/registry/src/*/rodio-0.22.2/src/source/spatial.rs`, the rodio
  Bevy 0.20 builds with), on the main thread: per ear, `min(1, 1 / d²)` times
  `min(1, ((d_this − d_other) / gap + 1) / 4 + 0.5)`. No HRTF, no Doppler.
  The mixer multiplies the sink's volume by the ear gains; the two are
  sent separately, each picked up at its own poll.
- **Policies** (T10a): a `Play` that finds no free voice or a full ring is
  rejected with a warning (once per episode) and the player stays pending,
  retried on later frames. A `Stop` is never dropped: with the ring full it
  waits in a pending-stop ledger that `poll` retries, and the slot stays taken
  until acknowledged. With no device: a warning, output disabled for the
  app's life, players stay pending, no completion is faked.
- **Lifecycle** (`plugin.v`): the device opens lazily at the first sound.
  `AudioPlugin` registers the `volery.audio` shutdown hook
  (`App.add_shutdown_hook`); `App.shutdown()` (called by every built-in
  runner, by the SDL runner before it destroys windows and quits SDL) closes
  the device — SDL takes the device lock, so no callback runs afterwards —
  then retires every voice and frees the kernel. One-shot: audio cannot be
  reopened in that app. Apps that drive `update()` themselves call
  `a.shutdown()`. `World.clear_entities` bypasses hooks and drops
  `AudioOutput`: voices then play out and are retired at shutdown.

## Divergences from Bevy

- Clips are decoded once at load, not lazily at play time from encoded bytes.
- `AudioLoader` takes `ogg` and `oga`; Bevy's `vorbis` feature also lists
  `spx` (Speex), which stb_vorbis cannot decode. With `-d volery_wav` it
  takes `wav` (dr_wav instead of Bevy's hound). With `-d volery_aac` /
  `-d volery_mp4` it takes `aac`, `m4a` and `mp4`; Bevy's loader lists no
  extension for its `aac` and `mp4` features.
- Removing only `AudioSink` stops the sound and, as in Bevy, the player plays
  again because its `AudioPlayer` remains; remove both or despawn.
- Sink controls take `mut` receivers and apply at the end of the frame
  (Bevy's take `&self` and reach rodio within 5 ms). `try_seek` always
  succeeds for a non-negative position (clips are decoded, so always
  seekable); `position()` reports the seek target until the next frame.
  `position()` after `stop()` is 0, as rodio's.
- `Pitch` renders to an `AudioSource`; Bevy plays it as its own asset type
  through the generic `AudioPlayer<Pitch>` (`Decodable`), which Volery does
  not have.

## Deferred

Streaming music; FLAC and MP3 (off by default in Bevy too); custom
`Decodable` sources; device selection and hot-plug.

## Tests

`pkg/audio/aac/aac_test.v` decodes M4A and ADTS fixtures from macOS `afconvert` and compares them with afconvert's own decodes (89.6 and 90.2 dB SNR, 16-bit clipping applied), checks the FFT DCT-IV against its definition and rejects truncated and corrupted streams; `aac_formats_test.v` covers the loader with and without `-d volery_aac -d volery_mp4`. `v -nocache test pkg/audio`: kernel vectors (silence, mono/stereo, exact
end boundaries, gain, two-voice clamp, up/down/fractional resampling, speed),
stop/stale ids, voice and queue saturation with ledgered stops, shutdown, an
allocation check of the kernel (also with every control command), the SPSC
ring across two threads, the callback through an SDL conversion stream
against offline renders for variable demands, SDL's dummy driver end to end,
no-device policy, the fixture through `AssetServer` and the mixer against its
reference statistics (`assets/fixtures/audio/README.md`), the ECS path
(queued load, sink, completion, despawn/removal, saturation, forced asset
removal, world clear, app shutdown); `controls_test.v` (volume and ear-gain polls,
speed changes, pause, seek, position, stop, full queue, every sink control
through an app); `modes_test.v` (loops and their seam, ranges, loop seek,
Loop/Despawn/Remove, paused and muted settings, `GlobalVolume` at start
only, start position and duration, builders, `Pitch`); `spatial_test.v`
(the ear formula, the downmix, per-ear RMS for known listener and emitter
positions, listener and emitter moves, scales, no listener, controls with
ears). `v -nocache -d volery_wav test pkg/audio/wav_test.v` loads and plays
the WAV fixture; `v -nocache test internal/dr_wav` tests the decoder.
