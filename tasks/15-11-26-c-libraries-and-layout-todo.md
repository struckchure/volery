# Todo: C libraries for the MVP, and the pkg / internal / vendor layout

Plan: [15-11-26-c-libraries-and-layout-plan.md](15-11-26-c-libraries-and-layout-plan.md). Source work only so far: no V builds (Mohammed's instruction, 2026-11-14) until he lifts it.

## L — layout

- [x] L1: `vendor/sokol` submodule at `f3a4229`, byte-identical to the old `thirdparty/sokol` (sha256 in vendor/README.md); `thirdparty/` removed.
- [x] L2: `vendor/SDL` submodule at `release-3.4.20`, `update = none`; `tools/deps.vsh` downloads SDL3 on macOS and Windows and builds it from `vendor/SDL` on Linux, into `vendor/bin/sdl3/` (git-ignored).
- [x] L3: Engine modules moved to `pkg/` (`volery.pkg.*`), bindings to `internal/` (`volery.internal.*`); imports, `tools/check.vsh` (owner, allowlist, test dirs), `tools/bench.vsh`, CI, README, docs/modules.md, vendor/README.md updated.
- [ ] L4: Verify: `v run tools/deps.vsh`, then `v run tools/check.vsh` green on macOS; CI green on Linux and Windows. macOS green 2026-11-16; Linux (os.glob on the doubled checkout path) and Windows (git and `\\.\nul`) fixed 2026-11-30, CI not yet re-run.

## W — Wuffs decoders

- [x] W1: `vendor/wuffs` submodule (wuffs-mirror-release-c, `v0.4.0-alpha.11`).
- [x] W2: `internal/wuffs/volery_wuffs.c`: clang `-O2 -Wall` clean. PNG references decode; BMP and TGA made from a 1280×720 PNG decode to identical pixels; JPEG decodes; the TGA and QOI vectors of `pkg/image/image_test.v` give the expected bytes.
- [x] W3: `internal/wuffs/wuffs.c.v`; `pkg/image` decodes PNG, JPEG, BMP, TGA and QOI through it (`image/codecs` vlib wrapper removed); `tools/deps.vsh --wuffs` builds `vendor/bin/wuffs/60ff5c2f/volery_wuffs.o`; check.vsh builds it first; allowlist entry `volery.internal.wuffs` → `image`.
- [x] W4: Verify: `v -W test pkg/image`, and an example that loads a PNG texture (screenshot gate). 2026-11-16: pkg/image 2/2; shader_material (loads textures/volery_test.png) 0 pixels differ.
- [ ] W5: Run the two decoder rows in benchmark.md (Wuffs vs the old vlib decoders).

## E — examples and stale files

- [x] E1: The 54 `.out` and 8 `.md` files removed from `examples/`. `tools/check.vsh` runs the 54 former `.out` examples from its `run_examples` list and checks only their exit status. The Phase 6 reference provenance moved into docs/phase6-acceptance-manifest.md.
- [x] E2: Every example starts with a short comment (at most three lines) on what it does; `examples/README.md` lists them all, with how each runs and the options.
- [x] E3: Stale local files deleted: the fe88363 toolchain build and operation logs, `.cache/` bench and compile-cost outputs and experiments, `build/` (screenshot output), `.ref/sokol` (same commit as `vendor/sokol`).
- [x] E4: Verify: `v fmt -verify` on the examples, and `tools/check.vsh` (examples, examples-run). 2026-11-16: exact check green (764 V files).
