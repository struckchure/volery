# V closures on wasm32: task list

Plan: [05-12-26-v-wasm-closures-plan.md](05-12-26-v-wasm-closures-plan.md).

- [x] **G1 — design spike.** cgen and runtime read; Volery's closure use measured; (a) pools and (b) `addFunction` prototyped and timed under emscripten. The user chose (a) with 256 slots per signature (2026-12-05), and approved the executor fix.
- [x] **G2 — runtime.** wasm32 pool backend in `vlib/builtin/closure` (private V copy).
- [x] **G3 — cgen.** Pool emission and pool-aware creation for wasm32 targets.
- [x] **G4 — tests.** V test in V's style; repro and native tests unchanged.
- [x] **G5 — Volery.** Release the executor's per-frame task closures; headless app under emscripten.
  Executor part done 2026-12-05: one pool job per system, made with the plan and reused by every run, and the `FallbackErrorHandler` wrapper made once per handler. Headless app natively: 188 closures, all at startup, against 1074 after 180 frames before. Headless app under emscripten (patch G, `-gc none -d volery_single_threaded`): runs to the end like the native build, 10 pools for 48 creation sites. With Boehm it aborts in the collector, as does a closure-free program: wasm locals are invisible to the scan (patch E), so T12i's runner must collect only between frames. Not done here: other per-call closures in `pkg/tasks` (`Scope.spawn`, `par_for`, `Task`) and `pkg/asset` loads, not used by the headless app; measure on a full app under wasm.
- [x] **G6 — patch G.** `vvm patch save` (no pause needed: vvm keeps a V per checkout), PATCHES.md section G, README web row and the roadmap's gap register updated; web build handed back (T12i).
- [ ] **G7 — upstream.** Branch on a fork, rebased on today's V master; diff and PR text shown to the user, not opened.
  Branch `fix-wasm32-closures` pushed to the user's fork (2026-12-05, one commit on master `704ce5b`, noreply identity); 34 test files pass on master. Waiting for the user's own go to open the PR (the roadmap thread relayed one; asked the user to confirm here).
