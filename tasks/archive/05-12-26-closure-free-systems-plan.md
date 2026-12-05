# Closure-free systems (formerly T12n)

Task list: [05-12-26-closure-free-systems-todo.md](05-12-26-closure-free-systems-todo.md).

## Why

On wasm32, V gives each closure type a fixed pool of trampolines (PATCHES.md G, default 256 per function type). Every pointer is an i32 there, so `fn (p voidptr)`, `fn (mut w World)` and `fn (mut a App)` share one `void (void*)` pool. Volery's long-lived closures fill it: `ecs.system[S]` makes four per system (init, run, input, trigger), plugins make one to three, conditions two per instance plus the factory, `Deferred` one per buffer, the multi-threaded executor one `void (i32)` job per system. `3d_scene` (178 systems) needs 277 `void (void*)` slots before its first frame, so `platform.vsh web` defaults to 1024 (user decision, 2026-12-05).

## Design

Same pattern as `ComponentClaim` and `Required` (fe9341b): a type-erased record holds a state pointer and plain generic functions that take it. Instantiation count per system type stays what it is (the closure bodies were already lifted generic functions), so compiler memory should not grow; measured before and after on `3d_scene` (`v -o x.c`, peak footprint).

- `BoxedSystem`: `state voidptr` plus `init_fn`, `run_fn`, `input_fn`, `trigger_fn` taking it (`system_init[S]`, `system_run[S]`, `system_set_input[S]`, `system_set_trigger[S]`). Callers use methods (`set_input`, `set_trigger`), not the fields.
- `pipe[A, B]`: one heap `PipeState[A, B]` (both states and metas), `pipe_init[A, B]`, `pipe_run[A, B]`.
- `Condition` (factory): `proto voidptr` plus `make fn (proto voidptr) &BoxedCondition`. `BoxedCondition`: `state voidptr` plus `init_fn` / `eval_fn` taking it. Struct conditions, `condition_fn` (the user's closure is the state), combinators (`CombineState{ca, cb, op}`) and `not`.
- Observers: `ObserverState` / `ObserverConfig` keep the runner and call `runner.set_trigger(ctx)` instead of a copied `set_ctx` closure; `key_fn` is already closure-free (`fn [E]` captures only a type).
- `Deferred[T]`: `meta.buffers` holds `{apply fn (p voidptr, mut w World), p voidptr}`.
- Executor jobs: `tasks.TaskPool.spawn_data(f fn (data voidptr, worker int), data voidptr)`; the pool queue holds a small `Job` record; `exec_job` passes a per-system `ExecJob{s, i}`.
- `app.PluginEntry`: `build_fn` / `ready_fn` / `finish_fn` / `cleanup_fn` take the plugin state (`data`); function plugins keep the `PluginFn`.

Bevy keeps `Box<dyn System>`; this is the V way to the same type erasure without closures.

## Out of scope

Per-call closures (commands pushed with `queue` / `push_custom`, `Scope.spawn`, `par_for`, asset loads) are short-lived but never returned to the pool (Volery does not destroy closures); noted in the report and gap register if the web runs show them.

## Checks

`v -W test pkg/ecs` focused files, `pkg/app`, `pkg/tasks`; native `3d_scene`, `sprites` and a pipe / observer / condition example; `platform.vsh web ... --closure-pool 256` for `3d_scene` and `sprites` in headless Chrome (Chrome for Testing, SwiftShader, scratchpad `shot.sh` + `cdp.mjs`). Then the web default goes back to 256; PATCHES.md G notes and the gap register updated.

## Estimate (agent time)

Refactor about 1 h; each focused test cycle 5–10 min; `3d_scene` C generation about 1 min, web build several minutes each. About 3–4 h wall clock with 6–10 build/test cycles.
