# Phase 10 — Animation and audio: report

Spec: [docs/phases/phase-10-animation-and-audio.md](../docs/phases/phase-10-animation-and-audio.md).
Plans and todos: the audio first slice ([todo](16-11-26-phase-10-audio-first-slice-todo.md))
and the rest, shared with Phase 9 ([plan](02-12-26-phase-09-10-interaction-animation-audio-plan.md),
[todo](02-12-26-phase-09-10-interaction-animation-audio-todo.md)). Done 2026-12-03 on macOS (Metal).

## What landed

- **Audio (`volery.pkg.audio`, D21)**: rodio's behaviour on Volery's own mixer
  and SDL3 output. A fixed voice pool on the audio thread, an SPSC command ring,
  decoded PCM outside GC-scanned memory (D7), linear-interpolation resampling,
  `speed` as pitch-changing resampling. `AudioPlayer`, every `PlaybackSettings`
  field, the Once, Loop, Despawn and Remove modes, `Volume`, start-only
  `GlobalVolume`, `AudioSink` and `SpatialAudioSink` with Bevy's
  `AudioSinkPlayback` controls, `Pitch`. Spatial audio uses rodio 0.22.2's
  two-ear inverse-square formula; a stereo clip is summed to mono first, as
  rodio does, and gain changes step at rodio's control polls: a new volume
  at the voice's next 5 ms poll, new ear gains at its next 10 ms poll,
  counted in source samples (both user decisions: Bevy's behaviour, though
  the steps can click). Decoders: Ogg Vorbis (stb_vorbis, default) and
  WAV (dr_wav v0.14.6 behind `-d volery_wav`).
- **Animation (`volery.pkg.animation`, D19)**: one `AnimValue` kind, the D19
  curve set plus `CustomCurve` for any `curve.Curve[V]`, `animated_field[C, V]`
  with compile-time field offsets, `AnimationTargetId` (Bevy's UUID scheme),
  clips, `AnimationPlayer` (play, pause, seek, speed, repeat), a flat
  `AnimationGraph` (clip, blend, additive, 64 mask groups), transitions, events
  through observers, and `.animgraph.ron` loading.
- **Skinning and morph targets**: `SkinnedMesh`, inverse bindposes,
  `MorphWeights` / `MeshMorphWeights`, joint matrices and morph weights in
  per-frame storage buffers, skinned bounds; the skinning and morph shaders
  ported to GLSL.
- **glTF**: skins, morph targets and names, and animations as clips (LINEAR,
  STEP, CUBICSPLINE; morph weights as wide curves), with the components Bevy's
  loader spawns. Generated CC0 fixtures in `assets/fixtures/animation/`.
- **Examples**: `audio/audio`, `audio/audio_control`, `audio/pitch`,
  `audio/spatial_audio_3d`, and in `examples/animation`: `animated_transform`,
  `eased_motion`, `animation_graph`, `animation_events`, `custom_skinned_mesh`,
  `animated_mesh`, `morph_targets`.

## Gates

| Gate | Result |
|---|---|
| Tests | Passed with the patched compiler: audio (9 files; controls 15, modes 15, spatial 7), `internal/dr_wav`, animation (4 files, 39 tests, Bevy's ported where they exist), gltf (6), gltf_scene (6), mesh (5), pbr (20), render (16). |
| Screenshots | Metal reference committed for `animation/morph_targets`. GL and D3D11 are owed off-Mac. |
| `tools/check.vsh` | Passed on macOS (Metal, patched compiler), in pieces: no single run fit the 2-hour background limit. Version, layout, shaders, imports, format and vet were green. The 89 examples related to the branch built after four fixes (`9044987`). All 88 test directories passed with `-W -nocache`, plus the no-assembly runs of `pkg/math` and `pkg/shape`, after `-W` fixes in `pkg/audio`, `pkg/picking`, `pkg/input_focus`, `pkg/ui`, `pkg/time` and the gizmo renderer. One job per core swapped this 16 GB Mac, so `check.vsh` now sizes `VJOBS` by memory (8 GB per job). |

## Not done, and where it went

| Item | Why | Now in |
|---|---|---|
| Skinning and morphs in the prepass and shadow passes; previous-frame joints for motion vectors | Not needed by the acceptance examples. | Phase 11 (advanced rendering) |
| Skinning and morphs on GL 4.1 | GL 4.1 has no storage buffers; Bevy uses textures on such platforms. | [Non-macOS todo](30-11-26-non-macos-verification-todo.md) and Phase 11 |
| `AnimationPlugin` in `DefaultPlugins` | Apps add it themselves for now. | Later phase |
| Streaming music, FLAC, MP3, custom `Decodable` sources, device selection and hot-plug | Off by default in Bevy too, or not in scope. | Later phase |
| Audio on Linux and Windows; GL and D3D11 screenshots | Need another OS or backend. | [Non-macOS todo](30-11-26-non-macos-verification-todo.md) |

Differences from Bevy kept on purpose (details in `pkg/audio/README.md` and
`pkg/animation/README.md`):

- Clips are decoded at load, not lazily at play time. Sink controls apply at the
  end of the frame.
- Morph deltas use storage buffers, as Bevy 0.20 does on desktop (the plan said
  textures; Bevy uses textures only where storage buffers are missing).

## Findings worth keeping

- **V's unused-code pass drops generic instantiations** that are reached only
  from engine code, when the app never names the type itself:
  `examples/audio/pitch.v` failed to link `World.component_id[SpatialListener]`
  and `DeferredWorld.resource[AudioOutput]`. Worked around with
  `register_component` + `get_by_id` and `World.get_resource`
  (`pkg/audio/plugin.v`, `pkg/audio/audio.v`). The engine's tests never see it,
  because they live in the module that names the type.
- **Generic inference into a generic interface** (`curve.reparametrize_linear(eased, …)`
  with `Curve[T]`) generates calls to functions that are never emitted; pass
  the type argument explicitly (`examples/animation/eased_motion.v`).
- **Type aliases in generic code**: inside a generic function the type index of
  an alias such as `math.Vec3` differs from the alias's own, so animatable
  kinds are matched by type name (`pkg/animation/animatable.v`).
