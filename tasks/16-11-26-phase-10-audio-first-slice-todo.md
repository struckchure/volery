# Todo: Phase 10 audio — first end-to-end slice

Written 2026-11-16. [Plan, capability map and evidence](16-11-26-phase-10-audio-first-slice-plan.md).
Audio direction approved 2026-11-16 via parent: C decoding, SDL3 output, V mixer,
short Ogg Once slice; spatial/streaming deferred. Remaining contracts are not
blanket-approved. Exact lifecycle proposal is in the plan for review.
T10b–T10g were implemented 2026-11-30 (evidence under each task); the two
checkpoints await human review. Task ids distinguish this slice from draft Phase
10 T1–T3. Follow-up scope is not needed to call this slice complete.

## Approval gate

- [x] **T10a — Approve the audio contracts.** Decided 2026-11-30: stb_vorbis,
  shutdown hook + one-shot audio, generated fixture, 32 voices / 256 commands /
  no-device stays pending (plan, "T10a decisions"). Owner: user, with implementing
  engineer recording decisions. Dependencies: none. Scope: 2–4 docs.
  - Acceptance: record approved C decoding / SDL3 / V-mixer direction (done in
    docs, not implementation); approve exact decoder integration, lifetime/
    failure policies and end-of-run contract. Initial Ogg-only slice is already
    approved. Record gain-ramp
    and spatial-downmix questions as approved or deferred, not settled.
  - Verify: human review of source-linked decision amendments in `roadmap.md`,
    `docs/phases/phase-10-animation-and-audio.md`, and these plan/todo files.
    Reconcile old sokol wording/format defaults where relevant; no duplicate spec.
  - Files: those documents; split any wider doc reconciliation into a follow-up.

## First vertical slice

- [x] **T10b — Establish the approved Vorbis boundary and fixture.** Done
  2026-11-30: `vendor/stb` submodule (shallow) at `6b5799ba` (stb_vorbis
  v1.25, public domain/MIT; hashes in `vendor/README.md`); `internal/stb_vorbis`
  glue built by `tools/deps.vsh --stb-vorbis` (and by `check.vsh` with
  `--wuffs`); allowlist `audio`; `assets/fixtures/audio/sine440.ogg` generated
  with FFmpeg 9.1 (command, SHA-256, 24000 frames / 48 kHz / 2 ch / peak
  0.505354 / RMS 0.353457 in its README). `v -nocache -W test
  internal/stb_vorbis`: 1 passed (decode + stats, empty, garbage, truncated
  headers/body, corrupt body, sample limit, allocation failure). Owner:
  dependency/binding engineer. Depends: T10a. Scope: ≤5 files per subtask.
  - Acceptance: pinned approved decoder, license/provenance, allocator/release
    and error contract; no replacement device/mixer. Tiny approved Ogg fixture
    and documented frame/rate/channel/reference statistics; no provenance-free
    downloads.
  - Verify: review revision/licenses and malformed-input contract; after slot
    release, focused decoder tests including successful decode and cleanup.
  - Files: split sequentially if necessary: (1) `.gitmodules`, `vendor/README.md`,
    decoder submodule, `tools/deps.vsh`, `docs/modules.md`; (2) at most two
    `internal/<approved-decoder>/` wrapper/test files and at most three fixture/
    provenance files under `assets/fixtures/audio/`. Exact binding path follows
    T10a; no placeholder library selection here.

- [x] **T10c — Render one decoded clip offline.** Done 2026-11-30:
  `pkg/audio/source.v` (`AudioSource` in `malloc_noscan`, `AudioLoader`),
  `mixer.v` (kernel), `transport.v` (SPSC ring), `runtime.v` (main-thread
  `Mixer`). `v -nocache -W test pkg/audio`: `mixer_test.v` (silence, exact
  ends across callbacks, mono/stereo, gain, two-voice clamp, up/down/
  fractional resampling, speed, stop/stale ids, voice and queue saturation,
  ledgered Stop, shutdown, no GC allocation in 200 kernel calls) and
  `source_test.v` (fixture via `AssetServer`, corrupt file fails, offline mix
  peak/RMS within 1e-5 of the README, 44.1 kHz resample) pass. Owner: audio engineer.
  Depends: T10b. Scope: 3–5 files.
  - Acceptance: minimal `AudioSource` loader registers with existing asset
    machinery; off-thread short decode publishes immutable PCM. Fixed-pool
    mixer consumes Play/Stop, linearly resamples at fixed initial speed, applies
    fixed gain and final clamp, and returns completion without RT allocation.
    Silence, exact end boundaries and two-voice mixing work.
  - Verify: future `v -W test pkg/audio`; synthetic vectors plus Ogg-to-offline
    mix frame/peak/RMS expectations; review noscan roots and failed/cancelled
    decode disposal.
  - Files: proposed `pkg/audio/source.v`, `mixer.v`, `transport.v`,
    `mixer_test.v`, `source_test.v`. Reuse asset ownership, not a new loader.

### Checkpoint — offline path

- [ ] Human approves codec boundary and PCM lifetime; authorized focused checks
  pass before adding the device. No claim of native playback yet.

- [x] **T10d — Add quiescent runtime teardown.** Done 2026-11-30:
  `App.add_shutdown_hook` / `shutdown` / `is_shut_down` (`pkg/app/app.v`);
  `run_once`, `ScheduleRunnerPlugin` and the SDL runner defer it, the SDL
  runner first in its teardown defer (before windows and `SDL_Quit`), and
  `App.run` calls it after any runner. `v -nocache -W test pkg/app`: 5 passed
  (`shutdown_test.v`: reverse order, once, duplicate/empty/late keys, default/
  once/loop/custom runners, rerun, direct update). `v -nocache -W test
  pkg/sdl`: 3 passed (`test_runner_shuts_down_before_sdl_quits` checks SDL
  events and the window are alive in the hook and SDL is down after). Owner: App/lifecycle engineer.
  Depends: T10a, T10c contracts. Scope: 3–5 files.
  - Acceptance: approved narrow end-of-run mechanism is invoked by default,
    schedule and SDL runners on all return paths; SDL ordering precedes global
    quit. Direct-update callers have explicit shutdown; plugin startup cleanup
    is unchanged; repeated run/shutdown contract is tested.
  - Verify: future runner lifecycle tests with fake runtime, early failures and
    repeated invocation, without needing real devices.
  - Files: proposed `pkg/app/app.v`, `runner.v`, `app_test.v`,
    `pkg/sdl/plugin.v`, `runner_test.v`; final API subject to T10a review.

- [x] **T10e — Drive that mixer through SDL3.** Done 2026-11-30:
  `internal/sdl3` gained typed callback open, `SetAudioStreamGetCallback`,
  raw put, pause, `InitSubSystem`/`QuitSubSystem`/`WasInit`; `pkg/audio/
  output.v` opens the device lazily, renders demand in ≤1024-frame chunks of
  a preallocated buffer, closes the device (SDL 3.4.20 source checked: close
  takes the device lock the callback runs under) before freeing the core.
  `v -nocache -W test internal/sdl3`: 2 passed (get-callback test).
  `pkg/audio`: `output_test.v` (callback through an SDL conversion stream
  equals the offline render for demands 1–2639 frames; dummy driver plays to
  completion, stops a live voice, shuts down with a voice playing; bogus
  driver → `.disabled`, no completion) and `transport_test.v` (200 000
  commands across two threads through an 8-slot ring, in order) pass; the
  device/thread tests passed 5 more repeated runs. Owner: audio/binding engineer.
  Depends: T10c, T10d. Scope: 3–5 files.
  - Acceptance: minimal callback/raw-buffer/subsystem binding, preallocated
    state, SPSC acquire/release publication and generational atomic readback.
    Variable byte demand is rendered in bounded chunks; callback touches no GC
    objects, allocates/locks/frees nothing; shutdown waits for quiescence.
  - Verify: future `v -W test internal/sdl3` and `v -W test pkg/audio`;
    device-free conversion/fake-output tests, SPSC two-thread wrap/saturation
    stress, allocation guard and pinned SDL callback/barrier source review.
    Native smoke remains a later explicit gate.
  - Files: proposed `internal/sdl3/audio.c.v`, `sdl3.c.v`,
    `pkg/audio/output.v`, `output_test.v`, `transport_test.v`.

### Checkpoint — runtime safety

- [ ] Teardown ordering, no-device policy, saturation-safe Stop and versioned
  PCM retirement pass review and authorized tests before ECS integration.

- [x] **T10f — Play an asset from ECS.** Done 2026-11-30: `pkg/audio/
  audio.v` (`AudioPlayer` requiring `PlaybackSettings`, `Volume`,
  `PlaybackMode.once`, `AudioSink` with `on_discard` → Stop) and `plugin.v`
  (`AudioPlugin`, `AudioOutput`, `PlayQueuedAudio` in PostUpdate, shutdown
  hook `volery.audio`). `pkg/audio/playback_test.v` passes: queued load →
  sink → `empty()` after 24 renders with the entity intact and no replay;
  ECS mix equals reference stats; volume/speed; despawn and removal stop;
  sink-only removal replays (Bevy); voice saturation keeps players pending;
  Stop through a 2-command queue; forced asset removal/replacement + GC keeps
  samples; failed load stays pending; world clear then shutdown; app
  shutdown is one-shot; no device keeps players pending. Owner: audio/ECS engineer.
  Depends: T10e. Scope: 3–5 files.
  - Acceptance: `AudioPlugin` queues only loaded sources for `AudioPlayer` +
    minimal Once settings, inserts sink and reads finished state; main thread
    alone publishes commands. Completion releases PCM voice claims; sink
    removal/despawn/replacement reliably stops even under saturation.
    Pending loads/reloads, world clear and forced asset removal are safe.
  - Verify: future `v -W test pkg/audio`; fake-output app integration tests
    cover queued load → sink → completion, asset audit, removal, cancellation,
    stale generations and shutdown; Once leaves entity intact.
  - Files: proposed `pkg/audio/audio.v`, `plugin.v`, `lifecycle.v`,
    `playback_test.v`, `lifecycle_test.v`. Do not add full controls/spatial now.

- [x] **T10g — Demonstrate and validate the first slice.** Done 2026-11-30:
  `examples/audio/audio.v` (Bevy v0.20.1 `examples/audio/audio.rs`, checked
  in `.ref/bevy`, adapted to the fixture) renders offline by default and
  prints `24000 frames at 48000 Hz in 24 callbacks, peak 0.5054, RMS 0.3535`
  (also with `VOLERY_SINGLE_THREADED=1`); added to `check.vsh` run list and
  `examples/README.md`; `pkg/audio/README.md`. Native, macOS 26 arm64:
  `VOLERY_AUDIO_DEVICE=1` exit 0 on `coreaudio` (default output: Bluetooth
  earbuds) in 1334 ms and on `dummy`; bogus driver exit 1 with a message.
  Audible: 2026-11-30 the user heard the tone once on `coreaudio`
  ("Played sine440.ogg once on the `coreaudio` audio driver in 2869 ms",
  exit 0). `tools/check.vsh` not run here. Owner: audio
  engineer; parent owns compiler-slot scheduling. Depends: T10f. Scope: ≤5 files.
  - Acceptance: small explicitly opted-in audio example loads the approved Ogg,
    supports deterministic offline acceptance and native once-play smoke,
    releases resources before SDL quits; documents supported/deferred features.
    Verify indicative Bevy example names against an available approved reference
    before calling this an exact port.
  - Verify: after explicit slot handoff, `v -W test pkg/audio`,
    `v -W test internal/sdl3`, then `v run tools/check.vsh`; record actual native
    command/platform/device and audible/shutdown results separately. No device
    in CI is acceptable, but is not a passed native smoke. No benchmark claim.
  - Files: proposed `examples/audio/audio.v`, `examples/README.md`,
    `pkg/audio/README.md`, `tools/check.vsh` only if example inventory needs it,
    and this todo's evidence log.

## Later audio slices (not this implementation gate)

- [ ] Live volume/speed/pause/mute/seek and playback range; settle gain cadence/
  ramps first; verify pitch-changing resampling and start-only GlobalVolume.
- [ ] Loop/Despawn/Remove modes and `audio/audio_control` acceptance.
- [ ] Spatial sinks/listener/scale and recorded exact ear formula; settle stereo
  downmix divergence first; offline spatial statistics and native smoke.
- [ ] Streaming music worker/bounded PCM buffers, underrun/seek/cancel tests.
- [ ] Flagged WAV/FLAC/MP3, optional decoder integration and codec test matrix.

No animation work is included. Later slices above are not started.
