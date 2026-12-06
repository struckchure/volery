# The `volery` CLI: tasks

Plan: [06-12-26-volery-cli-plan.md](06-12-26-volery-cli-plan.md).

- [x] **CLI0 — Spike.** A hand-made project (vendored `volery/`, `.v-version` with the patch line, template `main.v`) builds and runs on macOS; fix what blocks it.
  Done 2026-12-06. `patch volery/.v-patches/<file>` in the project's `.v-version` works (vvm builds the project's own patched V, ~1:40). The template must live in `src/main.v`: with `main.v` beside `volery/`, V resolves the engine's modules differently (`ecs.Pair[Q]` as `curve.Pair[A, B]`, then a V3 panic in `qualify_type_name`); `v.mod` does not help and `modules/` is no longer searched. From `src/` it builds in 42 s and runs on Metal (engine shaders through the generated tables' paths; `CI_TESTING_CONFIG` screenshot and exit). All commands run from the project root so vvm picks the project's V (inside `volery/` it would build the engine's own).
- [x] **CLI1 — Skeleton and projects.** `cmd/volery`: project/repository detection, program lookup, `--dry-run`, `new`, `sync`, `toolchain`, `list`, `install`; tests.
  Verified on pinned V: focused project tests, a local Git submodule fixture for `new --no-setup`, generated patch paths and template, idempotent `sync` from `src/`, and engine `list` and `toolchain`.
- [x] **CLI2 — doctor and deps.** macOS and web preflight passed; both dependency setups ran, including a from-source web dependency build.
- [x] **CLI3 — Desktop.** `clear_color` ran on macOS Metal and GL; the vendored starter ran on Metal and captured a frame. An independent launch confirmed argument and environment forwarding, exit 124, child cleanup, and `clean`. `install --prefix` produced a working binary.
- [x] **CLI4 — Web.** `clear_color` rendered in headless Chrome; the vendored starter built into its own `build/web/` and captured a full WebGL2 frame at 1280×720. DevTools capture avoids a virtual-time stall in continuously rendering games. HTTP smoke verified wasm MIME type, rejection of non-artifact paths, timeout, and server shutdown.
- [x] **CLI5 — iOS.** Simulator and device launch paths implemented. The CLI built, booted, installed, and ran `clear_color` on iPhone 17; the purple-frame log confirmed `SIMCTL_CHILD_VOLERY_INTERACTIVE=0`. The watchdog ended the session and the CLI shut down its simulator. Physical-device signing and the user's interactive test are still owed.
- [ ] **CLI6 — Android.** Env glue, emulator/device run; the user tests.
- [x] **CLI7 — Linux and Windows.** Added native command paths, Windows GCC/DLL staging, focused argument tests and actual dry runs. Native runs are owed in [the verification todo](30-11-26-non-macos-verification-todo.md).
- [x] **CLI8 — Docs.** README Setup and Running plus [Start a game](../docs/start-a-game.md), including a manual vvm/bootstrap recipe and mobile commands.
