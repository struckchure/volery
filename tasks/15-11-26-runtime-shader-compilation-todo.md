# Todo: run-time shader compilation

Plan: [15-11-26-runtime-shader-compilation-plan.md](15-11-26-runtime-shader-compilation-plan.md).

- [x] S1: Variants on disk: `tools/shaders.vsh` writes `<dialect>/index.tsv` and a 356-byte `variants.v` whose `table()` is `shader.VariantTable.on_disk`; `VariantTable.get` reads a variant on first use (2026-11-15). `window/clear_color` builds at 1.6 GB, the 2D/3D examples at 3–5 GB (the remaining ones failed on compiler bugs, fixed in PATCHES.md C and D). Screenshot comparison still to run.
- [ ] S2: The store keyed by module, defs, dialect, source hash and compiler version; misses are not errors.
- [ ] S3: `vendor/glslang`, `vendor/SPIRV-Cross` submodules; `tools/deps.vsh` gets or builds their static libraries into `vendor/bin/`.
- [ ] S4: `internal/glslang`, `internal/spirv_cross`; `shader.compile` with sokol-shdc's conventions. Verify: reflection equal to sokol-shdc's on every Phase 5 variant; screenshots equal on Metal, GL, D3D11.
- [ ] S5: Compile on cache miss in `make_shader`; pipelines skipped until ready.
- [ ] S6: Manifest becomes a warm-up list; full product removed; sokol-shdc retired once S4 parity holds in CI.
