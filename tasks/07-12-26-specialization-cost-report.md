# Where the starter spends its specialization time

## Setup

The starter and engine are at `3f59b4e`, with prepared native
dependencies, on the Apple M4. The compiler is a scratch copy of
the project's pinned, patched V (`vvm which --strict`), with only
timing probes added. Each build used `VJOBS=1` and
`-nocache -show-timings`, with compatibility fallback disabled.

Inside `emit_generic_fn_specialization`, record a line per
specialization: module, original declaration, time spent cloning its
AST, time in `transform_specialized_fn_body`, time collecting lowered
interface conversions, and inclusive time. Aggregate only records
before V's `monomorphize` checkpoint; later phases can also emit
specializations. These are inclusive measurements, not estimates of
how much time an optimization would save. Body transformation includes
type lookup, reflection and lowering. It is not a standalone type
resolution timer.

The repeat also times `comptime_attribute_decl` and
`comptime_reflection_local_rhs` and records calls taking at least
100 µs. Their time is already included in enclosing work. In
particular, resolving an attribute's target can call the local-binding
lookup: don't add the timers together as if they never overlap.

## Results

| Before V's specialization checkpoint | First profile | Repeat with reflection timers |
|---|---:|---:|
| Function specializations recorded | 8,739 | 8,739 |
| Clone and substitute the AST | 6.04 s | 7.62 s |
| Transform the specialized bodies | 25.23 s | 37.04 s |
| Interface-conversion scan | 0.02 s | 0.02 s |
| Other work inside emission | 1.99 s | 2.57 s |
| Total measured inside emission | 33.28 s | 47.25 s |
| Full specialization phase | 83.95 s | 85.67 s |

These runs log a line per specialization, and wall time is variable
(the first run also shared the machine with other activity). Use
them for attribution, not to replace the earlier ~48 s end-to-end
baseline or compare compiler throughput. The repeat strengthens the
ranking, not the precision of the seconds.

- Specialized body transformation was about **76–78%** of timed
  emission in both runs. AST cloning was about **16–18%**.
- `ecs` accounted for **81–85%** of the measured emission time.
  `component_descriptor[K]` was the largest single declaration both
  times, with 340 specializations (4.84 s and 11.00 s inclusive).
  `component_hooks[K]`, `add_relationship_hooks[K]` and bundle
  helpers also recurred. Simple type-indexed accessors ranked high
  too; not all the body cost can be blamed on explicit reflection.
- In the repeat, slow calls to `comptime_attribute_decl` totaled
  **12.77 s inclusive** (642 calls), and slow calls to
  `comptime_reflection_local_rhs` totaled **3.65 s inclusive**
  (642 calls). Some overlap. This does not time all type lookups or
  isolate an exclusive cost for each subroutine.

## Is Volery using V poorly?

Volery does put a lot of work in generic ECS registration. The tiny
starter still brings in engine components, so even a label edit
spends time generating type-specific code. This is ordinary V
metaprogramming, not evidence of invalid language use. It is a
design choice with a measurable compile-time cost. We should
investigate reducing it, not remove type safety or reflection by
default.

Other large projects are useful references, but not baseline
measurements. [Vinix's kernel Makefile](https://github.com/vlang/vinix/blob/master/kernel/GNUmakefile)
compiles a freestanding, architecture-filtered V kernel into a C
object and builds native inputs separately. [Vox's build docs](https://github.com/vox-browser/vox/blob/master/tools/BUILDING.md)
describe native bridges, compiler compatibility adapters, and
memory-supervised builds. Its aspirational “couple of seconds”
is not a measured clean-build time. Neither was compiled here.

The pinned V compiler's attribute lookup and fallback reflection
local lookup walk the AST arena. That is an implementation detail,
not required by V's language semantics. Some Volery generics use
reflection, but timing alone doesn't tell us how much an engine
rewrite or a compiler change would save. The next experiment should
preserve behavior and measure a small, explicit change before
choosing either route.

## Which Volery patterns cost the time (follow-up, same day)

Engine at `HEAD` (`efe3e76`), pinned V, `VJOBS=1`, quiet machine. The
per-specialization probe was re-run: 8,739 specializations, 464 generic
declarations, 16.74 s inside emission of a 32.77 s specialization phase
(the earlier 84 s phase was a loaded machine). Every variant below was
built once and ran the 8-frame Metal check; treat ±0.5 s as noise.

| Variant (scratch engine copy) | Specialization phase | Total |
|---|---:|---:|
| Baseline | 32.65 s | 48.37 s |
| E1: no `$for a in K.attributes` in `component_descriptor` | 29.26 s | 44.57 s |
| E2: E1 + no audit visitor | 28.80 s | 44.08 s |
| E3: E2 + no reference visitor | 27.75 s | 43.00 s |
| E4: E3 + no method-reflected hooks | 25.56 s | 40.00 s |
| E5 (from baseline): map `or` moved out of three accessors | 29.91 s | 47.93 s |

E1–E4 change behaviour and only attribute cost. E5 keeps behaviour.

1. **`$for a in K.attributes` in per-type generics.** Each loop makes the
   compiler scan the whole AST arena twice (`comptime_attribute_decl`,
   `comptime_reflection_local_rhs`), 6–8 ms per specialization.
   `component_descriptor` (340), `bundle_field` (144), `is_bundle` (130)
   and `reflect.type_path` (15) total 4.86 s by the probe.
2. **`map[k] or { … }` inside a generic body.** 13–16 ms per
   specialization regardless of body size: `Components.component_id`
   13.3 ms, against 0.65 ms for `register_component`, which uses
   `if id := map[k]`. E5 moved the lookup into non-generic helpers for
   `component_id`, `get_resource` and `get_resource_mut`: 13.3 → 0.34,
   16.1 → 1.6 and 14.3 → 1.2 ms. 27 more declarations (144
   specializations, 2.14 s) run at ≥5 ms each and are candidates:
   `fetch_resource`, `asset.bind_store`, `Store[A]` methods,
   `render_assets`. Not each one was checked for the same cause.
3. **Eager per-component fan-out.** `component_descriptor[K]`
   instantiates nine more generics per component, used or not: 3,318
   specializations, 2.71 s by the probe, 3.7 s across E2–E4.

A memoising cache in `comptime_attribute_decl` had no effect: each type
is looked up once, so the compiler needs an index, not a memo.

About 16 s of the phase is outside emission (batch setup, merging, the
repeated rounds) and none of the above touches it.

## Root causes in the compiler, and patch N

A 28 s `sample` of the pinned compiler during the baseline build put
13.9 s under `emit_generic_fn_specialization`. Inside it:

| Share of emission | Function | Cause |
|---:|---|---|
| 23.2% | `comptime_attribute_decl` (5.7% of it in `comptime_reflection_local_rhs`) | Pattern 1: a linear arena scan per attributes loop |
| 21.4% | `TypeChecker.or_expr_payload_type` → `direct_parent_id_untrusted` | Pattern 2: cloned nodes have no parent edge, so the parent and grandparent of a map lookup under `or` are each found by scanning the arena |
| 17.7% | `mark_escaping_amp_ptrs` | Not addressed |
| 17.7% | `clone_generic_fn_node` | The clone itself |

The lowering of the `or` block (`transform_map_index_or_expr`) is 26 ms in
total; the cost is the type query before it.

Patch N (PATCHES.md section N) removes both scans in the compiler, so the
engine keeps `@[volery.ecs.Bundle]`-style attributes and `m[k] or { … }`
in generic code. Specialization phase 32.65 s → 26.3–27.9 s; starter build
48.4 s → 41.5–43.4 s. The C the compiler emits for the starter is unchanged
apart from V's build hash.

Outside emission the same sample has 9.7 s in the phase: 2.2 s cloning
`SpecializationArgsBindings` for each worker fork, 1.3 s in
`materialize_generic_struct_specs`, 1.2 s in
`refresh_interface_impl_indexes_for_generic_specs` and 1.1 s in
`transform_late_used_fn_bodies`. None of it is addressed yet.

With the compiler's default job count (no `VJOBS=1`, which is how
`volery build` runs it) the starter builds in 41.1 s before patch N and
35.7 s after; checking and C generation run in parallel there, the
specialization phase does not (32.1 s → 26.6 s). `V3_PARALLEL_MONOMORPHIZE=1`
did not change the phase on this program (26.7 s).

The engine was not changed: with the parent edges recorded, `m[k] or { … }`
in generic code no longer needs moving into non-generic helpers.

## The compiler binary itself was unoptimised

vvm builds the pinned V with V's `make`, and rebuilds it with
`v -o v.vvm-next cmd/v` after a patch. Both leave a compiler compiled by
TCC, without optimisation (`strings v | grep __TINYC__`, 26.8 MB). Every
timing above this section was taken on such a binary.

Rebuilt with `v -prod -o v.vvm-next cmd/v` (clang, 2 min 44 s, 15.8 MB), the
same sources build the starter as follows (Apple M4, default job count,
8-frame Metal check passes):

| Stage | TCC-built compiler | `-prod` compiler |
|---|---:|---:|
| check | 2.04 s | 0.47–0.77 s |
| specialization | 26.65 s | 6.3–8.3 s |
| C generation | 2.07 s | 0.40–0.49 s |
| C compile and link | 2.75 s | 2.7–3.0 s |
| Total | 35.3 s | 10.7–13.6 s |

The slower end of each range was measured while two other compiler jobs
were running. The two compilers emit the same C for the starter (one line
differs: the embedded path of the compiler executable). `v -W test pkg/ecs`
passes 32/32 in 107 s with the optimised compiler (337 s before, on one job).

`V3_PARALLEL_MONOMORPHIZE=1` is refused by a TCC-built compiler on macOS
(`should_parallel_monomorphize`), which is why it had no effect earlier. On
the optimised compiler it panics on the starter
(`array.get: index out of range (i,a.len):-1, 1127706`), so it stays off.

This checkout's V was replaced by hand with the optimised build
(`v.tcc-backup` beside it is the old binary). To make it durable, vvm has to
build optimised itself; a change for that is on the local branch
`optimised-self-build` of `~/projects/vvm`, not committed and not installed.
Until vvm does it, any `vvm rebuild` or `vvm patch save` puts the slow
binary back, and other checkouts (a game's own `volery/`) still have it.

## Patch O and the result

Two agents profiled the optimised compiler in private copies; their changes
are patch O (PATCHES.md section O). Hot spots rank differently once the
compiler is optimised: the per-batch copy of specialization arguments was
2.2 s on the TCC binary and 0.56 s on the optimised one.

| Starter build, Apple M4, default jobs | Specialization | Total |
|---|---:|---:|
| TCC-built compiler, before patch N | 32.1 s | 41.1 s |
| TCC-built compiler, patch N | 26.6 s | 35.3 s |
| `-prod` compiler, patch N | 6.3–7.3 s | 10.7–11.6 s |
| `-prod` compiler, patches N and O | 4.15–4.40 s | 8.06–8.21 s |

Left for later, all on the optimised compiler: the interface-implementation
refresh (~0.47 s, re-tests every specialization against 47 interfaces seven
times), `specialize_generic_struct_methods` (~0.29 s), and the parallel
specialization mode, which panics on the starter.
