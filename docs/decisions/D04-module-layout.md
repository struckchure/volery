# D4: module layout and import path

**Status:** accepted, Phase 0 (2026-11-09). Module map: [`docs/modules.md`](../modules.md). Roadmap: [D4](../../roadmap.md#decisions).

## Bevy's mechanism

Bevy is a Cargo workspace of about 60 crates (`bevy_ecs`, `bevy_render`, …). The `bevy` crate re-exports them through `bevy_internal` as `bevy::ecs`, `bevy::render` and so on, plus `bevy::prelude` for the common names. Cargo features turn crates and their plugins on and off.

## Why Bevy built it that way

Crates are Rust's unit of compilation and of parallel builds, so splitting the engine cuts rebuild times; `bevy_dylib` exists for the same reason. Re-exports and the prelude give users one dependency and one `use` line despite the split. Features decide which crates are compiled at all.

## V design

- One V module per Bevy crate, named after the crate without `bevy_`, imported as `volery.<name>` (`volery.pkg.ecs`, `volery.pkg.render`). The full map, including crates that do not map one to one, is in `docs/modules.md`.
- The repository root is the `volery` module root, with **no `v.mod` at the root**, and the repository is checked out in a directory named `volery`.
- V has no re-exports, so there is no prelude: users import the modules they use. The root module `volery` holds only the plugin groups.
- Cargo features become compile-time flags: default-on features are `-d volery_no_<name>`, opt-in ones `-d volery_<name>` (`docs/features.md`). A module behind a flag is imported inside `$if` and is left out of the binary.
- C libraries are wrapped in `volery.pkg.*` modules, and an allowlist decides which Volery modules may import each one (`tools/check.vsh`).

## Spike evidence

| Claim | Evidence |
|---|---|
| A root `v.mod` makes plain imports inside the repo resolve to the repo first, so Volery's `math`, `time`, `log`, `image` and `clipboard` hide vlib's | Found during T1 on V 0.5.2 `fe88363`; recorded in `docs/modules.md` |
| Without `v.mod`, `volery.*` resolves through the directory name, and `volery.pkg.math` can itself import vlib's `math` | `spikes/v_capabilities/compile_test.v` `test_module_named_like_vlib_imports_vlib`, fixture `testdata/layout/volery/` |
| Imports inside `$if !flag ? {}` leave the module out of the binary | `compile_test.v` `test_negated_conditional_import` |
| Layout, import allowlist and version pin are enforced on every commit | `tools/check.vsh` steps `layout`, `imports`, `version` |
| A spike module is importable from elsewhere in the tree (`volery.spikes.ecs`) | `spikes/ecs/bench/main.v`, built by `tools/bench.vsh` |

## Consequences

- **The checkout directory name matters.** GitHub Actions uses the repository name, so CI works; user projects outside the repo reach Volery through `VMODULES` or `~/.vmodules/volery`.
- **A file that needs vlib's and Volery's module of the same name aliases one:** `import math as stdmath`.
- **No prelude** means longer import lists than Bevy's `use bevy::prelude::*`. Plugin groups in the root module keep the common case to one import for setup.

## Note (2026-11-12): `pkg/` tried and reverted

Moving every module under `pkg/` (imports `volery.pkg.<name>`) was tried and reverted the same day at the user's request. Keeping `volery.<name>` with the folders under `pkg/` would need symlinks and `-path`/`VMODULES`, which the project does not use, and the root module cannot shorten import paths (V has no re-exports; a module cannot be stored in a constant, and a prelude of type aliases is per name). Modules stay at the repository root.
