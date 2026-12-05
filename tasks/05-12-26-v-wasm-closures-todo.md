# V closures on wasm32: task list

Plan: [05-12-26-v-wasm-closures-plan.md](05-12-26-v-wasm-closures-plan.md).

- [x] **G1 — design spike.** cgen and runtime read; Volery's closure use measured; (a) pools and (b) `addFunction` prototyped and timed under emscripten. The user chose (a) with 256 slots per signature (2026-12-05), and approved the executor fix.
- [ ] **G2 — runtime.** wasm32 pool backend in `vlib/builtin/closure` (private V copy).
- [ ] **G3 — cgen.** Pool emission and pool-aware creation for wasm32 targets.
- [ ] **G4 — tests.** V test in V's style; repro and native tests unchanged.
- [ ] **G5 — Volery.** Release the executor's per-frame task closures; headless app under emscripten.
  Executor part done 2026-12-05: one pool job per system, made with the plan and reused by every run, and the `FallbackErrorHandler` wrapper made once per handler. Headless app natively: 188 closures, all at startup, against 1074 after 180 frames before. Still open: other per-call closures in `pkg/tasks` (`Scope.spawn`, `par_for`, `Task`) and `pkg/asset` loads, not used by the headless app; measure on a full app under wasm.
- [ ] **G6 — patch G.** Roadmap thread's go, `vvm patch save`, PATCHES.md section G; hand T12h/T12i back to Phase 12.
- [ ] **G7 — upstream.** Branch on a fork, rebased on today's V master; diff and PR text shown to the user, not opened.
