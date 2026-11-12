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
- C libraries are wrapped in `volery.pkg.sys.*` modules, and an allowlist decides which Volery modules may import each one (`tools/check.vsh`).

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

## Amendment (2026-11-12): modules under `pkg/`

At the user's request, every engine module moved from the repository root into `pkg/` (`pkg/math/`, `pkg/shape/`, …, `pkg/sys/sokol_gfx/`), so the root lists only the root module, docs, tools, spikes, examples and third-party code. Import paths gain a segment: `volery.math` is now `volery.pkg.math`. Everything else above still holds: no root `v.mod`, the checkout directory is named `volery`, vlib's `math` and `volery.pkg.math` coexist.

Keeping `volery.math` with the folders under `pkg/` was checked and rejected: it works only if every V command gets a module path where a `volery` symlink points at `pkg/` (`-path` or `VMODULES`), so a plain `v test` would fail. The root module cannot help either, since V has no re-exports; files that want short names alias the import (`import volery.pkg.math as vmath`). The layout fixture (`spikes/v_capabilities/testdata/layout/volery/pkg/`) covers the new layout.

One effect found while moving: a fake `volery` tree nested inside the real checkout (the layout fixture) now resolves `volery.pkg.ecs` inconsistently, so a cross-module attribute schema (`@[ecs.Bundle]`) stopped matching; built from a copy outside the repo, the same tree works. The fixture test now builds from a copy. Real projects are separate checkouts and are not affected.
