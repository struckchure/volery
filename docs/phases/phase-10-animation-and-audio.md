# Phase 10 — Animation and audio

> **Status:** draft · 2026-11-13 · Mohammed. Audio needs only Phase 4 (it can start early on its own track); animation needs Phase 7's skinning-ready mesh pipeline and glTF.
> **Roadmap:** [Phase 10](../../roadmap.md#phase-10--animation-and-audio) · **Decisions exercised:** D19 (curves and evaluators), D21 (audio mixer, SDL3 output), D7 (PCM outside GC memory)
> **Bevy reference:** `docs/bevy/08-math-media-platform.md` §5 (animation), §6 (audio), §7 (glTF), §16 (mixer)
> **Upstream sources:** `.ref/bevy/crates/bevy_animation`, `bevy_audio`, `bevy_gltf` (skins, animations, morph targets), rodio's behaviour as Bevy uses it, `examples/animation`, `examples/audio`

## 1. Goal

Animated characters (skinning, morph targets, animation graphs with blending and events) and sound (playback, control, spatial audio), behaving like Bevy's.

## 2. Scope

| Module | What |
|---|---|
| `audio` | `AudioPlayer`, `AudioSource` assets, `PlaybackSettings` (once, loop, despawn, remove; volume, speed, paused, muted, spatial), `AudioSink` / `SpatialAudioSink` controls, `GlobalVolume`, `SpatialListener`, `DefaultSpatialScale`; D21 mixer: per-sink source chains, linear-interpolation resampling, `speed` as pitch-changing resampling, control changes applied every 5 ms, two-ear inverse-square spatial model (no HRTF, no Doppler), fixed voice pool, SPSC ring from the main thread, real-time thread that never allocates; output through SDL3 audio streams (`volery.sys.sdl3`, allowed importer `audio`) |
| decoders | WAV (PCM, float) and Ogg Vorbis (Bevy's only default format); FLAC and MP3 behind `-d` flags; see §8 Q1 |
| `animation` | `AnimationClip` (curves on any animatable field via `AnimationTargetId`, D19's closed curve set + `CustomCurve` interface), `AnimationGraph` (clip, blend and additive nodes, masks) evaluated as a stack machine over a cached post-order graph, `AnimationPlayer` (play, pause, seek, speed, repeat), `AnimationTransitions`, animation events (observers), `AnimatedField` for components |
| skinning and morphs | `SkinnedMesh`, joint matrices uploaded per frame (uniform or storage per backend), morph targets (weights, texture-based deltas), skinned-mesh culling bounds |
| `gltf` | Skins, animations (translation / rotation / scale / weights, step / linear / cubic spline), morph targets, wired into the Phase 7 loader |
| `curve` | Remaining Phase 1 curve features the animation system needs |

## 3. Design

- **Mixer (D21)**: audio thread pulls from the SDL3 stream callback, mixes active voices into f32 frames, applies per-voice gain ramps (5 ms) and spatial gains, writes interleaved output; the main thread sends commands through a lock-free SPSC ring; decoded PCM lives in `malloc_noscan` buffers (D7).
- **Animation evaluation (D19)**: clips store curves per target id; per frame, each player walks its graph's cached post-order list, evaluating curves into per-value-type evaluators keyed by integer ids, blending on a stack, then writing results into components through reflection paths resolved once (Phase 4 `ParsedPath`).
- **Skinning shaders**: port `skinning.wesl`, `morph.wesl`; joint matrix uniform arrays on GL 4.1 / GLES (Bevy's WebGL2 fallback), storage buffers elsewhere.

## 4. Dependencies

Audio: Phase 4 (assets), Phase 5 (`volery.sdl` / SDL3 audio). Animation: Phases 4 (reflection paths), 7 (mesh pipeline, glTF), 3 (hierarchy, observers).

## 5. Tasks

- [ ] **T1 — audio output and mixer** (SDL3 stream, voice pool, SPSC ring, ramps).
- [ ] **T2 — decoders** (WAV, Vorbis; FLAC / MP3 flags) per §8 Q1.
- [ ] **T3 — audio ECS** (players, settings, sinks, global volume, spatial); `audio/audio`, `audio/audio_control`, `audio/spatial_audio_3d`, `audio/pitch`.
- [ ] **T4 — curves and clips** (D19), `AnimationTargetId`, animated fields; `animation/animated_transform`, `animation/eased_motion`.
- [ ] **T5 — animation graph and player**, transitions, masks, events; `animation/animation_graph`, `animation/animation_events`.
- [ ] **T6 — skinning and morph targets** (render side); `animation/custom_skinned_mesh`.
- [ ] **T7 — glTF skins, animations, morphs**; `animation/animated_mesh`, `animation/morph_targets`.
- [ ] **T8 — report.**

## 6. Acceptance

| Gate | Passes when |
|---|---|
| J1 — features | §2 implemented with core tests (graph evaluation, blending, event timing, mixer gain and spatial math) |
| J2 — examples | Examples below run; audio examples verified by rendering the mix to a buffer offline (no device in CI) and comparing against reference sample statistics |
| J3 — checks | `tools/check.vsh` green |

Examples: `audio/audio`, `audio/audio_control`, `audio/spatial_audio_3d`, `animation/animated_mesh`, `animation/animation_graph`, `animation/morph_targets`, `animation/animated_transform`, `animation/animation_events`.

## 7. Rust-shaped designs replaced

| Bevy | V |
|---|---|
| rodio `Source` trait chains | A fixed set of voice stages in the mixer (resample, gain, spatial) |
| `Box<dyn AnimationCurve>`, `TypeId`-keyed evaluators | D19: closed curve sum type + `CustomCurve` interface, evaluators keyed by integers |
| `Arc<Mutex<…>>` sinks | Command ring to the audio thread, atomics for read-back state |

## 8. Open questions and risks

1. **Audio decoders in pure V?** The roadmap named stb_vorbis and dr_wav/flac/mp3 (C). Under the pure-V rule: WAV is small; Ogg Vorbis is a large decoder (~5k lines in C) to port; FLAC and MP3 can stay deferred behind flags. Recommended: pure-V WAV and Vorbis, FLAC/MP3 later. Approve, or allow stb_vorbis as a C dependency?
2. **Audio track timing:** start audio (T1–T3) right after Phase 5 lands `volery.sdl`, in parallel with Phases 6–7? Recommended, as the roadmap's media track.
3. Risk: real-time audio thread and Boehm GC — the audio callback must never allocate or touch GC memory; enforced by design and a debug allocation check.
