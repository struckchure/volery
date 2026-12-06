# The `volery` CLI: tasks

Plan: [06-12-26-volery-cli-plan.md](06-12-26-volery-cli-plan.md).

- [x] **CLI0 — Spike.** A hand-made project (vendored `volery/`, `.v-version` with the patch line, template `main.v`) builds and runs on macOS; fix what blocks it.
  Done 2026-12-06. `patch volery/.v-patches/<file>` in the project's `.v-version` works (vvm builds the project's own patched V, ~1:40). The template must live in `src/main.v`: with `main.v` beside `volery/`, V resolves the engine's modules differently (`ecs.Pair[Q]` as `curve.Pair[A, B]`, then a V3 panic in `qualify_type_name`); `v.mod` does not help and `modules/` is no longer searched. From `src/` it builds in 42 s and runs on Metal (engine shaders through the generated tables' paths; `CI_TESTING_CONFIG` screenshot and exit). All commands run from the project root so vvm picks the project's V (inside `volery/` it would build the engine's own).
- [x] **CLI1 — Skeleton and projects.** `cmd/volery`: project/repository detection, program lookup, `--dry-run`, `new`, `sync`, `toolchain`, `list`, `install`; tests.
  Verified on pinned V: focused project tests, a local Git submodule fixture for `new --no-setup`, generated patch paths and template, idempotent `sync` from `src/`, and engine `list` and `toolchain`.
- [ ] **CLI2 — doctor and deps.**
- [ ] **CLI3 — Desktop.** `build`/`run`/`clean` on macOS Metal and GL.
- [ ] **CLI4 — Web.** `build`/`run`/`serve`, `--headless` check of the template.
- [ ] **CLI5 — iOS.** Simulator run (and device path); the user tests.
- [ ] **CLI6 — Android.** Env glue, emulator/device run; the user tests.
- [ ] **CLI7 — Linux and Windows.** Code paths, dry-run tests, entries in tasks/30-11-26-non-macos-verification-todo.md.
- [ ] **CLI8 — Docs.** README Setup and Running, "Start a game" doc; archive plan and todo.
