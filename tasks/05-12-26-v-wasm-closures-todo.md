# V closures on wasm32: task list

Plan: [05-12-26-v-wasm-closures-plan.md](05-12-26-v-wasm-closures-plan.md).

- [x] **G1 — design spike.** cgen and runtime read; Volery's closure use measured; (a) pools and (b) `addFunction` prototyped and timed under emscripten. Waiting for the user's design decision.
- [ ] **G2 — runtime.** wasm32 pool backend in `vlib/builtin/closure` (private V copy).
- [ ] **G3 — cgen.** Pool emission and pool-aware creation for wasm32 targets.
- [ ] **G4 — tests.** V test in V's style; repro and native tests unchanged.
- [ ] **G5 — Volery.** Release the executor's per-frame task closures; headless app under emscripten (`-sGLOBAL_BASE=65536`).
- [ ] **G6 — patch G.** Roadmap thread's go, `vvm patch save`, PATCHES.md section G; hand T12h/T12i back to Phase 12.
- [ ] **G7 — upstream.** Branch on a fork, rebased on today's V master; diff and PR text shown to the user, not opened.
