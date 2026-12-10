# Build and runtime performance

Goal: close the gaps the Bevy comparison of 2026-12-10 showed. Rebuild time
from 5.6 s towards under 2 s, build memory down, the slow effects and the
frame presentation fixed, and the comparison repeatable from the repo.

Task list: [10-12-26-build-and-runtime-performance-todo.md](10-12-26-build-and-runtime-performance-todo.md)

Status: approved 2026-12-10. PF1 is done; the rest runs in agent lanes
(compiler, bench, engine cuts, run time, triage).

## Baseline (2026-12-10, macOS, 10 cores, 16 GB, dev builds)

48 examples exist in both engines; 40 could be measured at run time.

| | Volery | Bevy 0.20.1 |
| --- | --- | --- |
| Rebuild after touching an example, median | 5.6 s | 2.9 s |
| Fresh build, no cache | 5.5 s | 1 min 48 s – 2 min 0 s |
| Largest build process, median | 2.6 GB (clang) | 3.2 GB |
| V compiler peak (generics stage) | 1.5 GB | — |
| Fps, light 3D scene | 120–340 | 75–125 |
| Run-time memory, typical | 290–350 MB | 380–500 MB |

Stage split of one Volery example build (`3d_scene`, 5.3 s): generics 2.14 s,
C compile and link 2.04 s, check 0.38 s, transform 0.24 s, C generation
0.22 s, the rest about 0.3 s. The last four are a floor of about 1.1 s.

Slow examples (work per frame): `solari` 30 ms, `volumetric_fog` 25 ms,
`atmosphere` 20 ms, `scrolling_fog` 11 ms. `solari` uses 1,587 MB against
Bevy's 842 MB. `3d_scene` (one cube) takes 4 ms where busier scenes take
1.5–2 ms.

Limits of the baseline: unoptimised builds on both sides, one run per
example, laptop in use, scenes not checked to be identical.

## Estimates

Agent wall-clock on this laptop, one agent per group unless noted. A build
cycle is one example or starter-game build (about 6 s) or one compiler
rebuild (seconds unoptimised, about 2 min `-prod`). Risk says how likely the
task is to miss its gain or grow.

## Group A: measuring (do first)

Everything else is judged by these numbers, so this lands before the rest.

| Task | What | Agent time | Risk |
| --- | --- | --- | --- |
| PF1 | Land the Metal no-vsync fix (already written); also apply it when the present mode changes at run time; `pkg/sdl` tests | 0.5–1 h | low |
| PF2 | A bench mode any example honours: run N seconds after a warm-up, report fps, work time per frame (wait for the display excluded), peak memory, then exit. Replaces the per-example no-vsync switch (19 of 57 today) and lets the 8 fixed-frame examples run long | 2–3 h, about 60 builds | low |
| PF3 | `tools/bench.vsh`: build time and memory per example, run-time numbers, optional Bevy side from `.ref`, results as a table | 1.5–2 h | low |
| PF4 | Optimised comparison (`v -prod` against `cargo --release`), three runs per example on an idle machine; record in a report | 1.5–2 h, mostly machine time | low |

Group total: 5.5–8 h. Needs the laptop idle for about 1 h during PF4.

## Group B: build time and memory, compiler side

Local patches to the pinned V (letters from U), saved with `vvm patch save`.
No upstream PRs without a go.

| Task | What | Expected | Agent time | Risk |
| --- | --- | --- | --- | --- |
| PF5 | Build the engine's C shims as separate objects (no inline shim sources, no quoted includes in generated C) | unblocks PF6; no gain alone | 1.5–2.5 h | low |
| PF6 | Compiler: split the generated C into units and compile them in parallel (the `-parallel-cc` route, made to work) | C compile 2.0 s → 0.5–1.0 s; clang peak 2.6 GB → under 1 GB per process | 3–5 h, 20–40 compiler builds | medium |
| PF7 | Per-unit content cache for those units, so unchanged engine units are not recompiled | C compile → 0.3–0.5 s when only the example changed. Depends on stable unit contents | 2–4 h | medium |
| PF8 | Generics-stage memory: measure what doubles 0.75 GB to 1.5 GB while batch workers run; lend tables instead of copying if that is the cause | compiler peak 1.5 GB → about 0.9 GB; little time | 1 h to measure, 2–3 h to fix | medium |
| PF9 | Module cache, scoping: reproduce the four blockers (cold-graph node guard, sokol types behind `.c`/`.m` includes, aligned-locals C, `tinyexr` disabled call) one at a time and size each | a go/no-go with real sizes | 2–3 h | — |
| PF10 | Module cache, fixes: one patch per blocker, then stale-build detection for header edits | generics and C compile for the engine paid once; the only route under 2 s | 6–15 h, wide range until PF9 is done | high |

Group total: 9–17 h without PF10, 15–32 h with it.

Expected rebuild time: 5.6 s → about 4 s after PF6–PF7 → under 2 s only if
PF10 works.

## Group C: build time and memory, engine side

| Task | What | Expected | Agent time | Risk |
| --- | --- | --- | --- | --- |
| PF11 | Profile the generics stage again on the starter game and `3d_scene`; rank the remaining specialisation families (`emit_generic_fn_specialization`, `generic_receiver_method_pattern_match`, `materialize_generic_struct_specs`) | a ranked list | 1 h | low |
| PF12 | Two rounds of cuts from that list, same method as the earlier rounds (by-id cores, comptime guards, descriptors) | 7,843 → about 6,000 C functions; generics 2.1 s → about 1.5 s; smaller C file | 2–3 h per round | medium: the last round gave less than estimated |

Group total: 5–7 h. With group B's PF6–PF7: about 3–3.5 s per rebuild.

## Group D: run time

| Task | What | Agent time | Risk |
| --- | --- | --- | --- |
| PF13 | Explain the base frame cost: why one cube takes 4 ms and busier scenes 1.5–2 ms. Per-stage frame timing in the bench mode; separate waiting on the GPU from work | 1.5–2.5 h | low |
| PF14 | macOS presentation: why frames wait on the system with display sync off, and why the rate locks to the refresh rate in some runs | 1.5–3 h | medium: may be the OS |
| PF15 | The four slow effects, one at a time, each against Bevy's optimised numbers from PF4: `volumetric_fog`, `atmosphere`, `scrolling_fog`, `solari` | 2–4 h each, 8–16 h | medium |
| PF16 | `solari` memory, 1,587 MB against 842 MB | 1–2 h | low |
| PF17 | Multi-threading, scoping: where the frame's CPU time goes on heavier scenes and what a parallel system executor or a render thread would buy | 2–3 h | — |
| PF18 | Multi-threading, build: only after PF17 and a go | 10–20 h | high |

Group total: 14–26.5 h without PF18.

## Group E: example coverage

Volery has 43 of Bevy's 68 3D examples and 5 of its 28 2D examples.

| Task | What | Agent time | Risk |
| --- | --- | --- | --- |
| PF19 | Triage the 48 missing examples: which need only an example file, which need an engine feature that is missing | 1–1.5 h | low |
| PF20 | Port the ones that need only an example file, in batches of five | 1–2 h per example | low |
| PF21 | The ones that need engine features: planned separately after PF19 | unknown | — |

Group total: about 1.5 h for the triage; the ports depend on its result
(up to 50–100 h if all 48 were plain ports).

## Order and parallel work

1. Group A first (one agent).
2. Then B, C and D can run side by side: B touches the compiler and the shim
   layout, C touches `pkg/ecs` and `pkg/app`, D touches render modules. Two
   building agents at once is the limit on 16 GB.
3. PF9 and PF17 are scoping tasks with a decision at the end.
4. Group E is independent and can fill gaps.

Totals without PF10, PF18 and the ports: about 35–60 h of agent time.

## Decisions for review

- PF10 (module cache fixes): commit now, or decide after PF9?
- PF18 (multi-threading): same question after PF17.
- Group E: all 48 examples, or only those that add benchmark coverage?
- Upstreaming the compiler patches (P–T and the new ones): still on hold.
