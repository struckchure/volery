# Todo: compiler patch F — wasm32 null-page guard

Plan: [05-12-26-v-patch-f-wasm-null-page-plan.md](05-12-26-v-patch-f-wasm-null-page-plan.md).

- [x] **F1 — history and intent.** Guard added in `087211f` (v2 self-hosting, null-page check), retyped in #30860 and #31113; also present in `string.v` (`index_`, `starts_with`, `ends_with`).
- [x] **F2 — fix on a private V copy.** `is_null_page_ptr` in `builtin.v`, 8 call sites. Repro without `GLOBAL_BASE`: wasm prints `7 5` (was `0 0`), copies, compares, fills and string searches on stack buffers match native.
- [x] **F3 — V test.** `vlib/v/tests/wasm32_emscripten_low_address_memory_test.v` passes with the fix and fails without it (wasm half). Native: `v test vlib/builtin` 81 passed, 10 skipped; generated native C keeps `(size_t)p <= 0xFFFF`.
- [x] **F4 — Volery patch F.** Roadmap "go", `vvm patch save --into .v-patches/49692e6f-generic-fixes.patch` (V `d98c880`, `vvm which --strict` passes; test 2/2, `vlib/builtin` 81 passed 10 skipped, map repro `7` on wasm), PATCHES.md F, T12h notes, roadmap gap register.
- [ ] **F5 — upstream branch.** Branch `fix-wasm32-null-page-guard` on the user's fork (`cf1b163`, on master `704ce5b`): test passes with the fix and fails without it, `vlib/builtin` 81 passed 10 skipped, fmt clean. Diff and PR text shown to the user 2026-12-05; waiting on their go-ahead to open it.
