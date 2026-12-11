# PF9: module cache scoping

Plan: [10-12-26-build-and-runtime-performance-plan.md](10-12-26-build-and-runtime-performance-plan.md)

## Answer

No-go on PF10 as planned. With every blocker hacked past, `3d_scene` builds
and runs through the module cache (`3D_SCENE_PASS`), but the cache does not
do what the plan needs:

- It does not skip the generics stage for engine modules. Every
  specialisation, the engine's own included, belongs to the program, not to
  a module. After any code edit in the example the generics stage runs in
  full (1.95 s warm against 2.0–2.4 s normal) and all specialisations are
  compiled again (7.4 MB of the 10.2 MB of C).
- Only a build with no change, or with a changed string literal, skips
  generics. That path takes 0.7 s on `3d_scene`.
- A rebuild after a code edit is slower than today's build on the small app
  that works (1.6 s against 0.7–0.95 s), and projects to about 7 s against
  5.5 s on `3d_scene`.
- The four known blockers are the cheap part. Behind them are eight more
  problems; four of them are wrong output on warm rebuilds (a crash at run
  time, a missing function at link, a lost type, a duplicated literal) whose
  causes I did not find.

The smaller alternative is the one already under way: PF6 and PF7 for the C
compile, PF11 and PF12 for the generics stage.

## Setup

- Pinned V (9b07bd5 + the repo's patch file), macOS, Apple M4, 16 GB, other
  lanes building at the same time, so times vary by 10–20%.
- Base: branch `bi-cache` at 6429966. Merged: a scratch copy of the tree
  with the `internal/` and `tools/` changes of 189c97a (PF5 shim layout)
  applied.
- Hacked compiler: a scratch copy of the pinned source with the changes
  listed under each blocker, built unoptimised for the chase and `-prod`
  for every time in the tables. Nothing was written to `.v-patches/`,
  `PATCHES.md` or the vvm source.
- Bridge command: `v -v3-internal-tcc-dylib -v3-internal-tcc-no-retry
  -show-timings -show-c-output`, with `V_MACOS_V3_NO_FALLBACK=1`,
  `V3_CACHE_TRACE=1` and a private `V3CACHE`.
- The bridge is macOS only (`use_cached_dev_dylib` requires the target to
  be macOS). Nothing here applies to Linux or Windows.

## How the bridge splits a program

Seen in the cache directory after a `3d_scene` build:

| Part | Size | Functions | Compiled by |
| --- | --- | --- | --- |
| One C unit per module (87 units, each carries the shared declarations, about 3.2 MB each) | about 3.2 MB each | non-generic module code | clang, cached per module |
| `program_prefix.c`: every generic specialisation of the whole program | 7.4 MB | 5,431 | clang, cached per program |
| `program.tcc.c`: the example's own functions and the interface dispatch | 3.8 MB | 63 | TinyCC, every build |
| `dev_modules_<hash>.dylib`: the module objects and the prefix object, linked with `-undefined dynamic_lookup` | 19.6 MB | | clang link |

A warm build reads cached modules from declaration-only interface files
(`.vh`, 84 of them for `3d_scene`; 24 `.v` files are still parsed). The
specialisations a module's bodies need are not stored with the module. They
come from a list kept per program (`program_<hash>.generic.specs`).

## The four known blockers

| # | Blocker | Reproduced | Where | Fix | Agent time |
| --- | --- | --- | --- | --- | --- |
| 1 | Cold-graph guard | yes: stops after 0.8 s with `cold source graph is too large for scoped cache population` (540,018 nodes after parse, 644,218 after transform) | `v3_large_cache_population`, `vlib/v/driver/driver.v`: the bridge branch compares against `scoped_large_cold_cache_node_limit` (400,000) | 1 line: use the 5,000,000 limit the non-bridge path already has. The memory worry behind the guard does not hold here: the cold build peaked at 2.27 GB | 0.5 h |
| 2 | sokol types behind `.c`/`.m` includes | yes on base: 20 `unknown type name 'sg_…'` errors in the cached `builtin` unit | the bridge strips includes of native sources from module units (`v3_tcc_dylib_declarations`, `tcc_dylib.v`) | none: gone with 189c97a. The generated C now names only headers | 0 h |
| 3 | Aligned locals | yes: `*(*end_adjusted)` on a `Quat` in the `curve` unit (it compiles before `camera`); the three-module reproducer of the 06-12 report also still fails on `alloca` | `expected_expr_actual_type` (`gen/c/cleanc.v`), `receiver_ident_storage_is_pointer` (`gen/c/fn.v`), two `alloca` sites in `gen/c/stmt.v` | about 20 lines, the same change as the 06-12 report. `tools/probe_v_aligned_cache.sh` passes with it and fails on the pin; `3d_scene` renders correctly with it | 1–1.5 h with the upstream unit test updated |
| 4 | Call into a disabled native feature | yes: `FreeEXRErrorMessage` in `tinyexr`, and two more of the same kind in `pkg/sdl/web.v` (`emscripten_set_main_loop_arg`, `emscripten_cancel_main_loop`), which is what the build hits first | a module unit keeps every function of the module, and a `fn C.x()` declaration gives clang no prototype | engine side: put the three bodies behind `$if` (2 files, about 10 lines). No compiler change | 0.5 h |

Hacks used: an environment switch on the guard (1), the merged tree (2),
the 20-line change (3), `-cflags -Wno-error=implicit-function-declaration`
(4; the dylib link tolerates the missing symbols).

The stale-build hole of the 06-12 report is still in the pin
(`tools/probe_v_native_cache.sh --expect-stale` passes). It no longer
applies to Volery's shims after 189c97a; see the staleness section.

## What hides behind the fourth

In the order met. 5–9 have a known cause; 10–12 do not.

| # | Problem | Seen on | Cause | Hack | Fix | Agent time |
| --- | --- | --- | --- | --- | --- | --- |
| 5 | `'SDL3/SDL.h' file not found` for the program unit | `3d_scene` | `tcc_cached_main_flags` (`driver.v`) drops `-F`; TinyCC has no framework search. `v3_tcc_dylib_sdk_flags` covers SDK frameworks only | copy of the framework headers on `-I` | 20–30 lines: give vendored frameworks the same header directory | 1–1.5 h |
| 6 | `#error SDL for macOS only supports deploying on 10.7 and above` | `3d_scene` | TinyCC compiles the program unit and must read every C header the V code names; it lacks the SDK's minimum-version macro | `-DMAC_OS_X_VERSION_MIN_REQUIRED=110000` | 3 lines for this header. Each new C library is a new risk: text, UI and audio examples were not tried | 0.5 h, open-ended |
| 7 | `the native bridge dependency manifest is unavailable` | `headless` | with no Objective-C input the bridge probes native headers with TinyCC, which fails in `mach/vm_statistics.h` | `-cc clang` | a flag, or a few lines to force clang for the probe | 0.5 h |
| 8 | 2.4–4.8 s in `C dylib cache` on every build, unchanged ones included | both | not the dylib: `cache_refresh.record` (the `v up` inventory) walks a source directory with `os.walk_ext`; a sample shows all of the time in `stat` and `readdir` | environment switch that skips the record | 5–10 lines | 0.5 h |
| 9 | `tcc: unresolved reference to '…RenderAssetPlugin[ExtendedMaterial[…]]…__build'` | `3d_scene`, cold | the interface dispatch in the program unit has a `case` for a method specialisation that no unit defines. The normal build has neither the case nor the function | a stub dylib with that one symbol | not found; in how dispatch tables and reachability agree in cache mode | 2–5 h |
| 10 | Binary crashes at run time (call through a null pointer in `app.RunMain.run`) after a one-number edit in a system | `headless`, warm | the warm generics run drops `ecs.World.resource[app.MainScheduleOrder]` and `…[FixedMainScheduleOrder]`, which only the cached `app` module's bodies use. `-undefined dynamic_lookup` turns the link error into a null call. A cold build of the same source is correct | none | not found; in how the specialisation list is rebuilt when modules come from interfaces | 3–8 h |
| 11 | `unknown type name 'volery__pkg__math__Vec2'` in the regenerated prefix or module unit | `3d_scene`, every warm build that regenerates C: a number edit in the example, a comment in `pkg/transform`, restoring the original source | `pub type Vec2 = Vec2T[f32]` read from an interface keeps its alias name in C | none | not found | 2–6 h |
| 12 | `redefinition of '_v3_lit_0_…'` from TinyCC after a string edit | `3d_scene` (the same edit works on `headless`) | the string-literal rewrite of the cached program | none | not found | 1–3 h |

Also seen: after a failed warm build the bad prefix stays in the cache and
later builds fail on it, including a build of the original source. Only an
edit that invalidated every module (a header edit) recovered it.

## (a) What a rebuild costs

`-prod` hacked compiler for the bridge, pinned compiler for the normal
build. Stage times from `-show-timings`; wall time from `/usr/bin/time`.

`examples/app/headless.v` (87,401 nodes, base tree, `-cc clang`):

| Build | Total | Check | Generics | C generation | Result |
| --- | --- | --- | --- | --- | --- |
| Normal | 0.69–0.81 s | 0.16–0.19 s | 0.22–0.25 s | 0.04 s | runs |
| Bridge, empty cache | 5.1 s | 0.15 s | 0.41 s | 0.11 s | runs |
| Bridge, no change | 0.27 s | cached | cached | cached | runs |
| Bridge, string edit | 0.60 s | cached | cached | 0.01 s | runs |
| Bridge, one number changed in a system | 1.61 s | 0.13 s | 0.38 s | 0.14 s | crashes (10) |

`examples/3d/3d_scene.v` (540,018 nodes, merged tree, with the hacks for
4, 5, 6, 8 and the stub for 9):

| Build | Total | Check | Generics | C generation | C compile and link | Result |
| --- | --- | --- | --- | --- | --- | --- |
| Normal | 5.4–5.6 s | 0.37–0.40 s | 2.0–2.4 s | 0.25 s | 1.8 s | passes |
| Bridge, empty cache | 26.9 s | 0.51 s | 2.66 s | 0.63 s | 19.2 s modules, 1.3 s dylib | passes |
| Bridge, no change | 0.68 s (0.89 s wall) | cached | cached | cached | 0.09 s TinyCC | passes |
| Bridge, string edit | fails after 2.9 s | cached | cached | 0.04 s | 1.97 s before the failure | fails (12) |
| Bridge, `640` → `642` in `main` | fails after 4.9 s | 0.39 s | 1.95 s | 0.59 s | fails in the prefix | fails (11) |
| Bridge, comment added to `pkg/transform` | fails after 5.2 s | 0.35 s | 2.19 s | 0.75 s | fails in the `transform` unit | fails (11) |

Peak footprint of the compiler process: 2.27 GB for the empty-cache bridge
build, 2.81 GB reported for the normal build.

What the cache skips after a code edit: parsing module bodies (84
interface files and 24 sources instead of 791 sources) and the C compile of non-generic
module code. What it does not skip: the check stage (0.39 s, the same as
the normal build), the generics stage (the same), C generation (slower,
0.59 s against 0.25 s), and the C compile of all 5,431 specialisations.

Projection for a code edit on `3d_scene` if 9–12 were fixed: 4.3 s to the
end of C generation as measured, plus the prefix compile (about 1.3 s,
7.4 MB of the C that takes clang 1.8 s today), the dylib link (1.1–1.3 s
measured) and TinyCC (0.15 s): about 7 s. This is a projection, not a
measurement; no warm code-edit build of `3d_scene` succeeded.

## (b) How staleness is decided

| Input | How it is checked | Result of the test |
| --- | --- | --- |
| A module's V sources | content signature per module (`source signature changed`) | comment added to `pkg/transform`: that module alone is read from source and its unit regenerated; generics run in full |
| The example's sources | a semantic signature of the program for the generics cache; string literals are patched in place | any code edit reruns generics; string edits do not |
| C headers the V code names | one clang dependency list (`-M`) of all `#include` lines, shared by every module | comment added to `volery_sokol_glue.h`: all 87 modules rebuilt (`object dependency changed`), 21.6 s. Safe but coarse |
| Shim objects (`#flag @DIR/x.o` with a source beside it) | V's C object cache, one dependency list per object (968 files for the sokol Metal object) | comment added to `glue_metal.m`, which only the shim source includes: detected, object rebuilt |
| Prebuilt objects and archives | file signature in the dylib hash | not tested here; the 06-12 probe's object swap still passes |
| Compiler, target, flags | part of every key | a changed `-I` rebuilt all modules |

What it misses:

- A header reached only through a C source that V includes or names with
  `#flag x.c`: still stale on the pin (the 06-12 finding). Volery has no
  such input left after 189c97a for sokol and SDL; other `internal/`
  bindings were not audited.
- A failed build's artifacts (see above).
- Missing symbols in the module dylib: the link accepts them, so a dropped
  function shows up as a crash at run time, not as a build error.

## (c) Estimate and recommendation

| Work | Agent time |
| --- | --- |
| Known-size fixes: 1, 3, 4, 5, 6, 7, 8 | 4.5–6 h |
| Fixes without a known cause: 9, 10, 11, 12 | 8–22 h |
| Stale-build fix from the 06-12 report, failed-artifact recovery, a link that fails on missing symbols | 2–4 h |
| Other examples (text, UI, audio, glTF): not tried, expect more of 6 and 9–12 | unknown |
| Total | 15–32 h, and more behind it |

PF10's 6–15 h was too low, and the gain it bought is not there: the result
would be 0.7–1 s builds when nothing but a string changed, and builds no
faster than today, likely slower, after any other edit. Getting generics
paid once per engine module would need a different cache design
(specialisations owned by modules, with their own keys), which is upstream
compiler work, not a patch series.

Recommendation: no-go. Put the time into:

- PF6 and PF7, which go after the 1.8 s of C compile without TinyCC, the
  dylib or interface files.
- PF11 and PF12 for the 2.0 s generics stage.
- If a cache for the generics stage is still wanted, one bounded probe
  first (1–2 h): the pin has a function-level cache for the plain clang
  path (`incremental_cache_enabled` in `driver.v`), switched off for
  programs with native C inputs. Whether it avoids generics after a body
  edit is not known; I did not test it.

## Not tested

- Linux and Windows (the bridge does not exist there).
- Blocker 3 on the base tree past blocker 2.
- Any example other than `headless` and `3d_scene`.
- Adding a component type or a system to `3d_scene` on a warm cache (the
  simpler edits already fail).

## PF10: the function-level incremental cache (probe, 11-12-26)

Answer: no-go. Nothing was committed to the compiler.

### What it caches and what it keys on

- It is part of the module cache, not a separate path. It needs the cache
  on (no `-nocache`), clang (not TinyCC, not the bridge), macOS, a dev build.
  Engine modules are still built as module objects with interfaces, so all
  PF9 blockers apply to it.
- Entry key: the program's own source files (`main` only), a signature of
  their declarations, the generation settings and the dependency stamps
  (every module interface and object, the engine's included).
- Content: one function manifest (a hash per function of the user files),
  the specialisation list, the used-function set, and the generated C of the
  program unit (prefix, declarations, body with `V3CACHE_FN_BEGIN/END`
  markers per function).
- On a hit (only function bodies in `main` changed), it checks only the
  changed functions, reuses the cached specialisation list, monomorphizes
  only what the changed functions need (none when they use no generics),
  generates C for the changed functions and splices them into the cached
  body.
- Invalidation: an engine edit changes a dependency stamp and a declaration
  change in `main` changes the signature; both miss and build in full.
  Coarse but sound in design.

### Numbers (3d_scene, unoptimised compiler, so V stages are ~5x a `-prod` one)

| Stage | Today (`-nocache -parallel-cc`), edit rebuild | Incremental hit, body edit in `main` |
| --- | --- | --- |
| check | 1.65 s | 0.43 s |
| markused | 0.35 s | 0.33 s |
| transform | 0.76 s | 3.79 s |
| monomorphize | 7.66 s | 0.0006 s |
| cgen | 1.09 s | 0.82 s |
| C | 1.04 s (13 units, 1 recompiled) | one program object with every specialisation: 3.7 s |
| total | 13.0 s | never completed (below) |

Warm with no change: 0.31 s. That is the module cache's stored
executable, not the incremental cache. Cold through the cache: 30-45 s.

The skip works where it was meant to: no generics stage. But the program
unit is one clang object holding every specialisation, so each edit
recompiles about 7 MB of C (3.7 s, the same with a `-prod` compiler). Today
an edit recompiles one of 13 units (0.5-0.7 s). Even with the V stages at
zero, an edit rebuild would be slower than today's 3.4-3.8 s.

### Correctness

Here is what each build did. Hacks used: an environment switch on the
three native-input gates, `-cflags -Wno-error=implicit-function-declaration`
and `-ldflags -Wl,-undefined,dynamic_lookup` (PF9 blocker 4, plus a missing
`RenderAssetPlugin[ExtendedMaterial[...ForwardDecalMaterialExt]].build`
specialisation at link).

1. Cold: builds, `3D_SCENE_PASS`.
2. One-line body edit in `luma` in `main`: incremental hit, then the merge
   ran the compiler to its 10 GB memory limit.
   `incremental_c_function_sections` slices `source[offset..]` three times
   per function, and every slice copies the rest of the ~10 MB body. With
   `index_after` (probe only) the merge finishes. Clang then rejects the
   merged unit: `unknown type name 'volery__pkg__math__Vec2'` in a restored
   forward declaration (`image.Image.size`). The compiler falls back to a
   full build against the cached modules. That binary segfaults in
   `app.RunMain.run`.
3. Body edit in an engine file (`pkg/color` `fmax`): the incremental cache
   misses as it should (full check and generics). The warm rebuild of the
   `color` module object then fails with the same unknown `math.Vec2`, so
   the build fails.
4. A generic's body changed, and a type used by a cached function changed:
   not tried. Every warm path already failed at 2 or 3.

### Why not

- It does not avoid the module cache: PF9's blockers and wrong warm
  builds come with it (2 and 3 above are new cases of PF9 items 9-12).
- Its C side is one unit with all specialisations. It cannot reuse the
  PF7 unit cache, so every edit costs more C time than the whole stage
  saves.
- Making it work means the module-cache fixes PF9 sized at 15-32 h, plus
  the merge bugs above, plus splitting the program unit for `-parallel-cc`.
  That is the same upstream-sized work PF9 turned down.

The generics stage stays with PF11/PF12-style specialisation cuts. The probe
diff is in the compiler lane's scratch folder (`pf10/probe.diff`), not in
`.v-patches/`.
