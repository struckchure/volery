# Phase 0 tasks

Plan: [tasks/archive/09-11-26-phase-00-spikes-and-skeleton-plan.md](09-11-26-phase-00-spikes-and-skeleton-plan.md) · Spec: [docs/phases/phase-00-spikes-and-skeleton.md](../../docs/phases/phase-00-spikes-and-skeleton.md)

Every task also meets the Definition of done in the plan. Sizes: S = 1–2 files, M = 3–5 files.

---

## Part A: Skeleton

### T0: Pin V and create the skeleton

**Description:** Fix the V version and the repository layout from spec §3.1, without a root `v.mod`. Create `tools/check.vsh` so every later task has one command to run.

**Acceptance criteria:**
- [x] `.v-version` holds `fe883631f954aac0f078e527e6a33a57c40fb983`; `check.vsh` fails if `v version` differs
- [x] Directories from §3.1 are created by the task that first fills them (git does not track empty directories); `.gitignore` covers `.cache/` and generated shader headers; there is no root `v.mod`
- [x] The root module `volery.v` and `examples/app/skeleton.v` show that `import volery.<mod>`, vlib `math` and vlib `time` all resolve inside the repo

**Verification:**
- [x] `v run tools/check.vsh` passes
- [x] `v run examples/app/skeleton.v` prints the expected values

**Dependencies:** None
**Files:** `.v-version`, `.gitignore`, `volery.v`, `tools/check.vsh`, `examples/app/skeleton.v`
**Size:** M

### T1: Module map, import allowlist, feature table

**Description:** Write the D4 module map and the `volery.sys.*` allowlist into `docs/modules.md`, enforce the allowlist in `check.vsh`, and map Bevy 0.20.1's Cargo features to `-d` flags in `docs/features.md`.

**Acceptance criteria:**
- [x] `docs/modules.md` carries spec §3.3 and the allowlist
- [x] `check.vsh` fails when a module imports a `volery.sys.*` module it is not listed for (`spikes/` exempt)
- [x] `docs/features.md` maps every entry of `.ref/bevy/Cargo.toml` `[features]` to a flag, "always on", or "n/a" with a reason

**Verification:**
- [x] A temporary fixture that imports `volery.sys.sokol_gfx` from outside `render` makes `check.vsh` fail; removing it makes it pass
- [x] A script count of `[features]` entries equals the row count in `features.md`

**Dependencies:** T0
**Files:** `docs/modules.md`, `docs/features.md`, `tools/check.vsh`
**Size:** M

### T15a: CI with the checks job

**Description:** Add the GitHub Actions workflow with one job: build V at `.v-version` on Ubuntu, then run `tools/check.vsh`. GPU jobs come later (T13c).

**Acceptance criteria:**
- [x] `.github/workflows/ci.yml` builds V from source at the pinned commit (cached) and runs `check.vsh`
- [x] Runs on pushes to `main`, pull requests, and manual dispatch

**Verification:**
- [x] `actionlint` clean; the job's steps pass in a fresh `ubuntu:24.04` container (V built from source at the pin)
- [x] After a push, the run is green on `struckchure/volery` (Checks (Linux), confirmed by Mohammed 2026-11-11)

**Dependencies:** T1
**Files:** `.github/workflows/ci.yml`
**Size:** S

### T2: V capability suite

**Description:** One small test per V feature that the designs rely on, so a V re-pin that breaks something fails here first. Each failure gets a documented workaround in the README.

**Acceptance criteria:**
- [x] Tests for: `f.is_mut`, `f.is_option`, `f.attrs`; `T.attributes` with `@[attribute]` schemas, no warning under `-W`; `T.methods` and `t.$method()`; `isreftype`; `typeof[T]().idx`; type inference from `d.$(f.name)`; `$if f.typ is SomeInterface` on generic structs; `$compile_error` in a generic `$if` branch; `$if volery_x ?`; `$for v in E.values`; `@[aligned: 16]`; `malloc_noscan`; partial `C.` struct declarations with nested fixed arrays; `volery.math` importing vlib `math`
- [x] Negative cases (writing a read-only field, duplicate component) compile a snippet with `v` and match the error text
- [x] `README.md` lists each feature as works / workaround / fails

**Verification:**
- [x] `v -W test spikes/v_capabilities` passes

**Dependencies:** T0
**Files:** `spikes/v_capabilities/*_test.v` (one directory), `spikes/v_capabilities/README.md`
**Size:** M

## Checkpoint A: Skeleton (G7)

- [x] `check.vsh` green locally and in CI
- [x] Capability suite results reviewed with you; any failure that touches D1, D9, D10 or D13 is discussed before Part B (signed off by Mohammed with Phase 0, 2026-11-11)

---

## Part B: ECS core

### T3a: World, table storage and registration

**Description:** The minimum storage for the prototype: entity ids, archetype tables with the D7 column kinds, and first-use registration with dense ids (Q6).

**Acceptance criteria:**
- [x] `Entity` (index + generation); spawn and despawn of a single component; archetypes found by sorted component-id set
- [x] `component_id[T]()` registers on first use, maps `typeof[T]().idx` to dense ids, and builds the descriptor (name, size, `isreftype` column kind, attribute flags, hook methods); `register[T]()` is idempotent
- [x] Plain-value columns use `malloc_noscan`; reference-holding columns use scanned memory

**Verification:**
- [x] `v -W test spikes/ecs`: ids are dense and stable; a component holding a `string` survives a forced `gc_collect()` with its value intact

**Dependencies:** T2
**Files:** `spikes/ecs/{world,storage,registry}.v`, `spikes/ecs/storage_test.v`
**Size:** M

### T3b: `Query[D]` encoding

**Description:** Q1 from the spec: classify each field of the data struct at init, build the access set, match archetypes, and iterate with the cursor.

**Acceptance criteria:**
- [x] Every field kind in spec §3.7 is handled: `&T`, `mut: &T`, `?&T`, `Entity`, `Has[T]`, `Ref[T]`, `Mut[T]`, `With`, `Without`, `Added`, `Changed`, `Or[S]`
- [x] `iter`, `iter_mut`, `get`, `single`; `?&T` resolved per archetype
- [x] Archetypes created after the query are matched on the next use; `FilteredAccess` built at init

**Verification:**
- [x] One unit test per field kind (`query_test.v`, `change_test.v`), plus `test_archetypes_created_after_the_query_are_matched`

**Dependencies:** T3a
**Files:** `spikes/ecs/{query,filters}.v`, `spikes/ecs/query_test.v`
**Size:** M

### T4: Systems as structs

**Description:** Q3: `add_systems[T]`, param detection through the `SystemParam` interface, local state, param groups, exclusive systems, `@[optional]`, `Skipped`, and conflict detection, run by a plain frame loop.

**Acceptance criteria:**
- [x] The `Movement` code in spec §3.6 runs, with the API changes in `spikes/ecs/README.md` (`Res.get()`, `WorldAccess`; `Opt[T]` was tried, then dropped for the spec's `?&T` at Checkpoint C); `count` persists between frames
- [x] `WorldAccess` in `mut:` makes a system exclusive (a `&World` field cannot work, see README); a nested struct of params is a param group; `@[optional] Res[T]` gives `none` when missing; `Single` returns `Skipped` on zero or many matches
- [x] A system with two conflicting queries is rejected at init with an error that names both fields

**Verification:**
- [x] Unit tests; the T2 negative-compile helper shows that writing `m.vel.x` in a system fails to compile

**Dependencies:** T3b
**Files:** `spikes/ecs/{system,params,frame}.v`, `spikes/ecs/system_test.v`
**Size:** M

## Checkpoint B: Queries and systems (G1, G4)

- [x] T3a–T4 tests pass
- [x] Review with you (2026-11-09: G1 and G4 pass with API changes; `Opt[T]` chosen, later reverted to `?&T` at Checkpoint C)

---

## Part C: ECS semantics and speed

### T5: Change detection

**Description:** Q4 (D9): tick arrays per column, per-row marking for plain `mut:` fields, explicit marking for `Mut[T]`, `Ref[T]` tick queries, and a headless port of Bevy's `ecs/change_detection` logic.

**Acceptance criteria:**
- [x] Plain `mut:` marks every yielded row; `each` marks the visited range with one fill per column
- [x] `Mut[T]`: `get()` does not mark; `get_mut()`, `set_if_neq()` (only when different), `set_changed()` mark; `bypass()` does not
- [x] `test_change_detection_example_port` in `change_test.v` reproduces the example's logic; `Changed` hits equal the rows actually changed, not all rows

**Verification:**
- [x] Unit tests for each rule; the port's output compared with the Bevy example's behaviour in the README

**Dependencies:** T4
**Files:** `spikes/ecs/{ticks,change}.v`, `spikes/ecs/change_test.v`, `spikes/ecs/change_detection.v`
**Size:** M

### T6: Bundles and commands

**Description:** Q5 (D10): `@[Bundle]` flattening, duplicate detection, cached archetype transitions, deferred commands with merged chains, and the missing-`@[Bundle]` warning.

**Acceptance criteria:**
- [x] Flat and nested (embedded) bundles spawn with field defaults applied
- [x] A duplicate component is an error at the bundle type's first use (compile time is impossible: `$if f.typ is g.typ` is unsupported, see spike README)
- [x] `commands.spawn(a).insert(b)` applies as one archetype move; the second spawn of a bundle type reuses the cached transition; debug builds warn on a non-bundle struct whose fields are all registered components

**Verification:**
- [x] Unit tests, using a debug-only archetype-move counter

**Dependencies:** T4
**Files:** `spikes/ecs/{bundle,commands}.v`, `spikes/ecs/bundle_test.v`
**Size:** M

### T7: Iteration tiers

**Description:** Q2: add `each` and the chunk API next to the cursor, and choose the chunk API's shape.

**Acceptance criteria:**
- [x] `each(fn)` and `chunks_mut()` exist; the chunk shape is chosen and the reason written down
- [x] `each` documents that closure captures are copies (T2 finding 2); the cursor stays the default style
- [x] All three tiers give identical world state for the same update

**Verification:**
- [x] One test runs `pos += vel` through each tier on copies of the same world and compares them

**Dependencies:** T4
**Files:** `spikes/ecs/{iter,chunks}.v`, `spikes/ecs/iter_test.v`
**Size:** S

### T8a: Benchmark ports and hand-loop baseline

**Description:** Port Bevy's ECS benchmarks with the same data shapes and add a hand-written baseline, run by `tools/bench.vsh`.

**Acceptance criteria:**
- [x] Ports of `iter_simple` (foreach, system, no_detection, contiguous), `iter_frag`, `spawn_many`, `add_remove` (table), `change_detection`
- [x] Hand-written loop baseline at 10k and 1M entities
- [x] `tools/bench.vsh ecs` builds with `-prod`, runs each benchmark several times, and prints median and spread

**Verification:**
- [x] `v -prod run tools/bench.vsh ecs` completes; numbers pasted into the README

**Dependencies:** T5, T6, T7
**Files:** `spikes/ecs/bench/*.v`, `tools/bench.vsh`
**Size:** M

### T8b: Bevy reference numbers and compile cost

**Description:** Run Bevy's own benchmarks on this Mac for comparison, measure compile time and binary size of a 100-system program, and fill the spec's performance table.

**Acceptance criteria:**
- [x] ~~Bevy `iter_simple`, `spawn_many` and the other ported benches run from `.ref/bevy/benches`~~ Deferred at Checkpoint C (Mohammed: no Bevy benchmarks at this stage); cargo command recorded in the README
- [x] A generated 100-system, 200-query program: debug and `-prod` compile times and binary sizes recorded (`compile_cost.vsh`)
- [x] `spikes/ecs/README.md` has the full table against the spec §6 targets and triggers, plus machine details (Bevy rows marked deferred)

**Verification:**
- [x] Each target row says met / missed; each miss has an explanation and a plan

**Dependencies:** T8a
**Files:** `spikes/ecs/bench/compile_cost.v`, `spikes/ecs/README.md`
**Size:** S

## Checkpoint C: ECS gates (G1–G4, G6)

- [x] All ECS tests pass; performance table complete (Bevy rows deferred)
- [x] Review with you; any redesign trigger is resolved before the ADRs: cursor trigger accepted as tiers (two-level loop deferred to Phase 1); optional components back to `?&T`

### T16a: ECS ADRs

**Description:** ADRs for D1, D4, D9, D10 and D13, each stating Bevy's mechanism, why Bevy built it that way, the V design, and the spike evidence.

**Acceptance criteria:**
- [x] `docs/decisions/D01-…md`, `D04`, `D09`, `D10`, `D13` exist and link to the tests and numbers
- [x] Design changes found in Parts B and C are reflected in the roadmap's D notes

**Verification:**
- [x] Review with you (signed off by Mohammed with Phase 0, 2026-11-11)

**Dependencies:** Checkpoint C
**Files:** `docs/decisions/D01.md`, `D04.md`, `D09.md`, `D10.md`, `D13.md`
**Size:** M

---

## Part D: Graphics on macOS

### T9: Vendor sokol and pin sokol-shdc

**Description:** Copy upstream sokol at `f3a4229` into `thirdparty/sokol/` unmodified, fetch the matching sokol-shdc with checksums, and prove sokol compiles through V on the dummy backend.

**Acceptance criteria:**
- [x] `thirdparty/sokol/` holds `sokol_gfx.h`, `sokol_log.h`, `LICENSE` and a `PIN` file
- [x] `tools/deps.vsh` downloads the sokol-tools-bin commit matching the pin for macOS, Linux and Windows into `.cache/` and checks sha256
- [x] A test runs `sg_setup` and `sg_shutdown` on `SOKOL_DUMMY_BACKEND`

**Verification:**
- [x] `v run tools/deps.vsh`; `v -W test sys/sokol_gfx`

**Dependencies:** T0
**Files:** `thirdparty/sokol/*`, `tools/deps.vsh`, `sys/sokol_gfx/sokol_gfx.c.v`, `sys/sokol_gfx/setup_test.v`
**Size:** M

### T10: sokol_gfx bindings

**Description:** The binding subset the spike needs, as partial `C.` declarations, plus enum mirrors checked against the C constants and the vlib-sokol clash check.

**Acceptance criteria:**
- [x] Setup, buffers, images, views, samplers, shaders, pipelines, passes, `apply_*`, `draw`, `commit`, `query_*_info`, and the Metal, D3D11 and GL native queries
- [x] A test compares every mirrored enum value with its C constant
- [x] `volery_sokol.h` raises `#error` when `SOKOL_GFX_INCLUDED` is already defined; the other include order is tested and documented

**Verification:**
- [x] A dummy-backend test creates one of each resource kind and runs an empty pass

**Dependencies:** T9
**Files:** `sys/sokol_gfx/{types,funcs,enums}.c.v`, `sys/sokol_gfx/volery_sokol.h`, `sys/sokol_gfx/bindings_test.v`
**Size:** M

### T11: Shader build step

**Description:** `tools/shaders.vsh` runs the pinned sokol-shdc over `shaders/*.glsl` for all Phase 0 targets.

**Acceptance criteria:**
- [x] Outputs for `metal_macos`, `hlsl5`, `glsl410`, `glsl430`; unchanged inputs are skipped (two headers per shader: sokol-shdc emits one GL dialect per run)
- [x] Generated headers are git-ignored and rebuilt on demand

**Verification:**
- [x] Running twice compiles once; the triangle shader header is used by T13a

**Dependencies:** T9
**Files:** `tools/shaders.vsh`, `shaders/triangle.glsl`, `shaders/blit.glsl`
**Size:** S

### T12: SDL3 binding choice

**Description:** Install SDL3 (after your OK), try `vlang/sdl` branch `3.4.0` at a pinned commit, and adopt it if it passes; otherwise write `volery.sys.sdl3`.

**Acceptance criteria:**
- [x] `vlang/sdl` checked under `-W` on the pinned V for: window properties, Metal view, GL context, events, gamepad, clipboard, audio streams, and no vlib name clash — **failed** (does not compile on the pinned V: 64-bit `int` in C callbacks; `usize` under `-W`), so `volery.sys.sdl3` covers the same list
- [x] Decision and evidence in `spikes/sdl3_sokol/README.md` (not adopted, so nothing to fetch)

**Verification:**
- [x] A window opens and closes on macOS with the chosen binding (`sys/sdl3/window_test.v`)

**Dependencies:** T0
**Files:** `tools/deps.vsh` or `sys/sdl3/*.c.v`, `spikes/sdl3_sokol/README.md`
**Size:** S

### T13a: Metal triangle through the window/render split

**Description:** Draw a triangle in an SDL3 window on Metal, with SDL3 code and sokol code separated by `SurfaceHandles` as in spec §3.8.

**Acceptance criteria:**
- [x] The window side creates the window and the Metal view; the render side builds the device, swapchain and depth texture and draws
- [x] Resizing works (`--resize-test`); `--frames N` exits with code 0

**Verification:**
- [x] `v run spikes/sdl3_sokol -- --frames 120`, plus resizing (automated `--resize-test`) (signed off by Mohammed with Phase 0, 2026-11-11)

**Dependencies:** T10, T11, T12
**Files:** `spikes/sdl3_sokol/{main,window_side,render_side}.v`, `sys/sokol_gfx/glue_metal.m`
**Size:** M

### T13b: GL on macOS and in the Linux container

**Description:** Add the GL path (`-d volery_gl`) and a Docker image for running it on Linux with Mesa's software renderer.

**Acceptance criteria:**
- [x] GL 4.1 core on macOS draws the same triangle
- [x] `tools/docker/linux-gl/Dockerfile` builds V at the pin and SDL3 from source, with Mesa llvmpipe and Xvfb
- [x] `tools/linux.vsh` runs any command in that container with the repo mounted; GL 4.3 core draws there

**Verification:**
- [x] `v -d volery_gl run spikes/sdl3_sokol -- --frames 120`, then the same through `v run tools/linux.vsh -- …`

**Dependencies:** T13a
**Files:** `sys/sokol_gfx/glue_gl.c`, `spikes/sdl3_sokol/window_side.v`, `tools/docker/linux-gl/Dockerfile`, `tools/linux.vsh`
**Size:** M

## Checkpoint D: Drawing works

- [x] Metal, macOS GL and Linux GL all draw, resize, and exit cleanly (pixels checked by readback in T14a)
- [x] Review with you (signed off by Mohammed with Phase 0, 2026-11-11)

---

## Part E: Readback and Windows

### T14a: Readback on Metal and GL

**Description:** Render a four-quadrant pattern offscreen, copy it to the CPU through native handles, blit it to the window, write a PNG, and check pixels.

**Acceptance criteria:**
- [x] Metal through `sg_mtl_query_image_info` and a blit on `sg_mtl_command_queue()`; GL through `sg_gl_query_image_info` and `glReadPixels`, rows flipped to top-left
- [x] Quadrant-centre pixels match exactly; the PNG is written with vlib `stbi`
- [x] The Vulkan limitation is recorded in the README

**Verification:**
- [x] `v run spikes/sdl3_sokol -- --frames 3 --readback out.png` exits 0 on Metal, macOS GL and Linux GL, and non-zero when the pattern is altered on purpose

**Dependencies:** Checkpoint D
**Files:** `sys/sokol_gfx/readback.c.v`, `sys/sokol_gfx/readback_metal.m`, `sys/sokol_gfx/readback_gl.c`, `spikes/sdl3_sokol/main.v`
**Size:** M

### T13c: D3D11 glue and Windows CI GPU job

**Description:** Write the D3D11 swapchain glue following sokol_app's D3D11 code, with a WARP fallback, and add a Windows CI job that runs the triangle spike on D3D11 and GL.

**Acceptance criteria:**
- [x] Device and flip-model swapchain on the window's HWND; render-target and depth views; resize; `Present` (the runner provided a D3D11 device directly, so the WARP fallback path has not run yet)
- [x] The CI job installs the SDL3 release archive, builds the spike, and runs `--frames 120` on D3D11 and GL (Mesa llvmpipe)
- [x] GPU jobs run on `main` pushes and manual dispatch only

**Verification:**
- [x] A green Windows run on `struckchure/volery` (run 42997698997, commit `c49d155`, 2026-11-11)

**Dependencies:** T15a, T13a
**Files:** `sys/sokol_gfx/glue_d3d11.c`, `spikes/sdl3_sokol/window_side.v`, `.github/workflows/ci.yml`
**Size:** M

### T14b: D3D11 readback in Windows CI

**Description:** Readback through `sg_d3d11_query_image_info` and a staging texture, run in the Windows job.

**Acceptance criteria:**
- [x] The four-quadrant test passes on D3D11 in CI; the PNG is uploaded as a CI artifact (`readback-windows`); `--break-pattern` fails as it should

**Verification:**
- [x] A green Windows run, with the artifact checked by eye once (red, green / blue, white; byte-identical to the macOS GL PNG)

**Dependencies:** T13c, T14a
**Files:** `sys/sokol_gfx/readback_d3d11.c`, `.github/workflows/ci.yml`
**Size:** S

## Checkpoint E: Graphics gates (G5, G5b)

- [x] Readback passes on Metal, macOS GL, Linux GL and Windows D3D11 (and Windows GL)
- [x] Review with you (signed off by Mohammed with Phase 0, 2026-11-11)

### T16b: Graphics ADRs and Phase 0 report

**Description:** ADRs for D2 and D3, roadmap corrections, and the spec's gate table ticked.

**Acceptance criteria:**
- [x] `docs/decisions/D02.md` and `D03.md` with spike evidence (D3D11 rows pending CI)
- [x] Roadmap updated: V pin, root `v.mod` finding, Vulkan readback finding, `vlang/sdl` choice, any design changes
- [x] Spec §6 gates G1–G7 ticked with links (G5b pending CI)

**Verification:**
- [x] Review with you (signed off by Mohammed with Phase 0, 2026-11-11)

**Dependencies:** Checkpoint E, T16a
**Files:** `docs/decisions/D02.md`, `docs/decisions/D03.md`, `roadmap.md`, `docs/phases/phase-00-spikes-and-skeleton.md`
**Size:** M
