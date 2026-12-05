# Closure-free systems: task list

Plan: [05-12-26-closure-free-systems-plan.md](05-12-26-closure-free-systems-plan.md).

- [x] **CF1 — systems, conditions, pipe, observers, `Deferred`.** `BoxedSystem`, `BoxedCondition` and `Condition` hold a state pointer plus generic functions; focused ecs tests.
  Done 2026-12-05: `pkg/ecs` (32 files), `pkg/app` (7), `pkg/tasks` pass. Long-lived records hold a state pointer plus plain generic functions: `BoxedSystem` (`system_init[S]`, `system_run[S]`, `set_input`, `set_trigger`), `PipeState[A, B]`, `Condition` (`proto` + `make`), `BoxedCondition`, combinators and `not`, `SystemBuffer` for `Deferred`; observers call `runner.set_trigger` (no copied `set_ctx`). The ecs combined test build prints `SystemState.get` generic errors before falling back to per-file builds; this happens on main too.
- [x] **CF2 — executor jobs and plugins.** `tasks.TaskPool.spawn_data`, `exec_job` without closures; `app.PluginEntry` functions take the plugin state.
  Done 2026-12-05: `tasks.Job` (closure or function + data) in the pool queue, `ExecJob{s, i}` per executable system; `PluginEntry.build_fn` / `ready_fn` / `finish_fn` / `cleanup_fn` take `data`, function plugins keep their `PluginFn`.
- [x] **CF3 — measure.** Peak memory of `3d_scene` C generation before (4.77 GB, 55 s) and after; native `3d_scene` and `sprites` behave.
  Done 2026-12-05: `v -o x.c examples/3d/3d_scene.v` peak footprint 4.77 GB → 4.80 GB (+0.7%), 55 s → 58 s; closure creation sites in the C 253 → 97. Native `3d_scene` (self-check: cube, lit base and shadow), `sprites` (screenshots), `ecs/run_conditions`, `observers`, `one_shot_systems`, `error_handling` behave.
- [x] **CF4 — web at 256.** `3d_scene` and `sprites` built with `--closure-pool 256` run in headless Chrome.
  Done 2026-12-05 (Chrome for Testing 158, SwiftShader): `3d_scene` with `--precompiled-shaders` shows cube, disc and shadow for 20 s; `sprites` runs to its own exit (`app exited: Success`). No pool panic.
- [x] **CF5 — default back to 256.** `platform.vsh web` default, PATCHES.md G notes, gap register, Phase 12 todo (T12n).
