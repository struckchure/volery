# volery.pkg.audio

Bevy 0.20.1's `bevy_audio` in V, rebuilt on Volery's own mixer and SDL3 output
(D21) instead of rodio. Phase 10, first slice (T10b–T10g in
[the plan](../../tasks/16-11-26-phase-10-audio-first-slice-plan.md)): an Ogg
Vorbis clip loaded through `AssetServer`, played once through `AudioPlayer`,
completion reported on its `AudioSink`, stopped when the sink goes, and the
device closed before SDL quits.

## Supported

- **`AudioSource`** assets from `.ogg` / `.oga` (Ogg Vorbis), decoded fully
  on the asset IO pool by `volery.internal.stb_vorbis` (stb_vorbis v1.25,
  `vendor/stb`). Mono and stereo, 1 Hz–384 kHz, at most 2^26 samples. Corrupt
  headers fail the load; a body truncated after valid headers decodes to the
  frames before the cut. `AudioSource.from_pcm` builds a clip from samples.
- **`AudioPlayer`** (requires `PlaybackSettings`), **`PlaybackSettings`** with
  `mode: .once`, `volume` and `speed` applied when the sound starts
  (`PlaybackSettings.once().with_volume(Volume.linear(0.5)).with_speed(2)`),
  **`Volume`** (`linear`, `decibels`, `silent`, `to_linear`, `to_decibels`).
- **`AudioSink`**: inserted when the sound starts; `empty()` is true once it
  has finished or been stopped. Once mode leaves the entity and the sink in
  place, as in Bevy.
- **`AudioPlugin{voices: 32, command_capacity: 256, sample_rate: 48000,
  backend: .device}`** and the **`AudioOutput`** resource holding the
  `Mixer`. `backend: .manual` opens no device: the app calls
  `AudioOutput.mixer.render` (tests, offline rendering, the example's default).

## Design (D21, D7)

- **Mixer kernel** (`mixer.v`): a fixed voice pool; per voice, linear
  interpolation at a fixed step (`source rate / output rate × speed`, so speed
  changes pitch, as rodio does), fixed gain, accumulation into interleaved f32
  stereo, then a final clamp to [-1, 1]. The same `MixerCore.mix` runs in
  `Mixer.render` (tests) and in the SDL3 callback (`output.v`), which splits
  each demand into chunks of at most `chunk_frames` (1024) frames in a
  preallocated buffer. The callback allocates, locks, frees and logs nothing,
  and touches no GC-scanned memory: the core is C `calloc`ed plain values.
  (SDL's own queue inside `SDL_PutAudioStreamData` uses SDL's allocator.)
- **Transport** (`transport.v`): a single-producer, single-consumer ring of
  plain-value commands (`Play`, `Stop`) from the main thread; per-slot
  atomic "retired generation" readback from the audio thread.
- **Ownership** (`runtime.v`): the main thread owns voice slots. A clip's
  samples are a `malloc_noscan` block (never scanned); the asset value and the
  `Mixer`'s slot table both root it, so a playing clip survives asset removal,
  replacement or reload. The slot keeps its root until the audio side reports
  the voice retired (end or Stop); stale `VoiceId`s (slot + never-reused
  generation) cannot touch a recycled slot.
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
  `spx` (Speex), which stb_vorbis cannot decode.
- Removing only `AudioSink` stops the sound and, as in Bevy, the player plays
  again because its `AudioPlayer` remains; remove both or despawn.

## Deferred (not in this slice)

Live controls (volume, speed, pause, mute, seek, position) and gain ramps;
`Loop`, `Despawn` and `Remove` modes; `GlobalVolume`; spatial audio
(`SpatialListener`, spatial sinks, downmix); streaming music; WAV, FLAC and MP3
behind flags; custom `Decodable` sources and `Pitch`; device selection and
hot-plug.

## Tests

`v -nocache -W test pkg/audio`: kernel vectors (silence, mono/stereo, exact
end boundaries, gain, two-voice clamp, up/down/fractional resampling, speed),
stop/stale ids, voice and queue saturation with ledgered stops, shutdown, an
allocation check of the kernel, the SPSC ring across two threads, the
callback through an SDL conversion stream against offline renders for
variable demands, SDL's dummy driver end to end, no-device policy, the
fixture through `AssetServer` and the mixer against its reference statistics
(`assets/fixtures/audio/README.md`), and the ECS path (queued load, sink,
completion, despawn/removal, saturation, forced asset removal, world clear,
app shutdown).
