# Plan: Phase 12 — Platform breadth

Written 2026-12-05. Todo: [05-12-26-phase-12-platform-breadth-todo.md](05-12-26-phase-12-platform-breadth-todo.md).
Spec: [docs/phases/phase-12-platform-breadth.md](../docs/phases/phase-12-platform-breadth.md).
Start: `main` at `cd8cd33` (Phase 11 in progress in other threads; Phase 13 starting in parallel).
Bevy 0.20.1 source: `.ref/bevy/` (in the main checkout).

## Decisions

| # | Question | Decision |
|---|---|---|
| 1 | Web graphics API | Open (spec §8 q1). Recommended: WebGL2 only; WebGPU to the gap register (needs Tint for WGSL). |
| 2 | iOS / Android without devices | Open (q2). Recommended: iOS simulator with screenshots; Android APK + memory-gated emulator smoke run. |
| 3 | Gamepad backend | Open (q3). Recommended: SDL3 gamepads, virtual joysticks for scripted tests. |
| 4 | D15 revisit | Open (q4). Recommended: measure now, port after Phase 11 lands. |
| 5 | Web assets | Open (q5). Recommended: emscripten preloaded file system; `fetch` reader with Phase 13's HTTP sources. |
| 6 | Shaders on web / mobile | Open (q6). Recommended: run-time compilation as on desktop. |
| 7 | Order | Desktop first on macOS (T12a–g), then web, iOS, Android, Wayland CI, D15. |
| 8 | Linux / Windows | Implemented in the same slice, runs listed in `30-11-26-non-macos-verification-todo.md` (standing rule). |

## Approach

- **Runner split first (T12a).** Web and iOS can't own the main loop, so the SDL runner becomes init / event / iterate / quit with today's desktop loop on top. Everything later builds on it.
- **Desktop slices before new targets.** Monitors, multiple windows, window extras, gamepads and gestures are testable on this Mac and already have Bevy examples.
- **Multiple windows touch `pkg/render`.** Only device, surface, extract-windows and present code; small commits, rebase over Phase 11.
- **Gamepads are tested without hardware** through SDL virtual joysticks on the dummy video driver, the same way Phase 5 scripts keyboard and mouse input.
- **Web starts with a go / no-go spike (T12h)**: V's runtime and GC under emscripten on the pinned V.
- **Mobile builds avoid Gradle and Xcode projects**: `tools/platform.vsh` drives `xcrun`, `simctl`, the NDK clang and the Android build tools directly.

## Verification

- Per slice: `v fmt`, `v -W test pkg/<module>` (or one `_test.v`) on the touched modules, the affected examples built and run once with a watchdog and bounded exit. No folder-wide sweeps or full `tools/check.vsh` unless asked.
- Memory: `memory_pressure` free % checked before heavy builds; one heavy job at a time, `VJOBS=1`. The Android emulator only above 50 % free.
- Commits: `T12x: …`, `git pull --rebase`, push to `main`. Tick todo, spec §5 and roadmap Progress in the same commit.
- End: report in `tasks/`, roadmap status, plan and todo to `tasks/archive/`.
