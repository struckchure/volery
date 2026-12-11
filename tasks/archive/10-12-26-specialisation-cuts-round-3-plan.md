# Specialisation cuts, round 3

Written 2026-12-10. Task list: [10-12-26-specialisation-cuts-round-3-todo.md](10-12-26-specialisation-cuts-round-3-todo.md).
Tasks PF11 and PF12 of [the build and runtime performance plan](../10-12-26-build-and-runtime-performance-plan.md).
Follows the three earlier rounds:
[component registration](10-12-26-component-registration-specialisations-plan.md),
[systems and resources](10-12-26-system-specialisations-plan.md) and
[registration descriptors](10-12-26-registration-descriptors-plan.md).

## Why

A build spends about 2.1 s of 5.3 s specialising generic code and about 2.0 s compiling the generated C.
Every generic function that is specialised once per component, system, message or plugin type is paid for
in both stages. The earlier rounds took the starter game from 13,559 to 7,843 C functions. This round ranks
what is left and cuts what can be cut without changing behaviour or slowing the run-time paths.

## Baseline

Sources at `6429966`, V pin `9b07bd5` with patches A–T (a `-prod` compiler), macOS arm64, 2026-12-10. Other
agents were building on the machine, so the wall times are loose; the function count, the size of the C
file and the instructions retired are the figures to compare. "Compiler only" is V writing the C file,
without the C compile; it varies by about 0.4 G between runs.

| | Starter game | `examples/3d/3d_scene.v` | `examples/app/headless.v` |
|---|---|---|---|
| C functions | 7,844 | 7,832 | 1,956 |
| Generated C | 9.41 MB | 10.16 MB | 2.05 MB |
| Instructions retired, compiler only | 42.55–42.78 G (4 runs) | 43.57–43.81 G (3 runs) | 9.37–9.39 G (3 runs) |
| Instructions retired, whole build | 43.8 G | 45.2 G | 9.3–10.2 G |
| Generics stage (`monomorphize`) | 2.07 s | 2.70 s | 0.26 s |
| C compile (`cc`) | 2.44 s | 2.33 s | 0.58 s |
| Whole build | 5.96 s | 6.80 s | 1.52 s |

How it was measured: `v -nocache -cc clang -show-timings` under `/usr/bin/time -l` for the times and the
whole-build instructions; `v -nocache -o out.c` for the C file and the compiler-only instructions. A
function is a line of the C file that opens a definition at column 0. A family is the name up to the type
arguments (`ecs__system_T_<type>` is the family `ecs.system`; `ecs__World_<type>__insert` is
`ecs.World.insert`). The size of a family is the bytes of C in its functions. The starter game is the
template in `cmd/volery/template`.

Of the starter game's 7,844 functions, 3,726 belong to a generic family (2.50 MB of C); the other 4,111 are
plain functions (4.75 MB). By module: `ecs` 2,513 functions and 1.58 MB, `pbr` 422 and 0.93 MB, `asset` 549
and 0.58 MB, `render` 378 and 0.53 MB, `json2` 448 and 0.47 MB, `reflect` 238 and 0.19 MB, `app` 340 and
0.13 MB.

## Ranking

Starter game, ranked by count × size (the bytes of C the family adds up to). "Per" says what one
specialisation exists for.

| # | Family | Count | Bytes | Per | Verdict |
|---|---|---|---|---|---|
| 1 | `json2` (whole module: `decode_value`, `encode_value`, `decode_struct_field`, `decode_enum`, ...) | 448 | 470,622 | field, enum and array type of a stored shader variant | SC1: cut |
| 2 | `ecs.walk_reference_value` + `ecs.walk_component_fields` | 288 + 189 | 178,087 | type reachable from a component; component | not cut, see below |
| 3 | `ecs.component_descriptor` | 196 | 144,698 | component or resource type | floor: one per type |
| 4 | `ecs.system` | 90 | 143,710 | system type | SC2: thin |
| 5 | `ecs.system_run` + `ecs.system_init` | 90 + 90 | 145,316 | system type | floor: two per system, see below |
| 6 | `asset.Store` methods, `asset.bind_store`, `asset.unbind_store`, `asset.init_asset` (44 families) | 311 | 315,052 | asset type (6–7 in the game) | not this round, see below |
| 7 | `reflect.apply_value`, `to_value`, `type_info`, ... (11 families) | 156 | 148,504 | reflected type and its field types | left: this is what reflection is |
| 8 | `ecs.World.add_message` + `ecs.World.init_resource[Messages[M]]` + `app.App.add_message` | 48 × 3 | 69,600 | message type | SC3: cut one of three |
| 9 | `app.plugin_entry` + `app.App.add_plugins` + `app.plugin_build` | 55 + 45 + 55 | 81,818 | plugin type | SC6: thin |
| 10 | `ecs.World.write_message` + `ecs.Messages.write` | 33 + 45 | 41,925 | message type | SC5: cut one |
| 11 | `ecs.World.register_component` | 141 | 29,000 | component type named by a filter, param or query term | SC4: cut |
| 12 | `ecs.World.init_resource` (not messages) | 16 | 10,200 | resource type | left |
| 13 | `MessageReader` / `MessageWriter` / `Res` / `ResMut` `init_param` + `fetch_param` | 98 | 86,101 | param type | left: the param protocol |
| 14 | `ecs.World.get_resource_mut` / `get_resource` / `resource` | 55 | 43,316 | resource type and accessor | left (round 2 took these to one cast each) |
| 15 | `asset.append_dependencies` | 64 | 18,617 | type reachable from an asset | left: small |
| 16 | `ecs.World.bundle_info` + `ecs.World.insert` | 37 | 28,646 | bundle type | left |

Rows 1, 4, 8, 9, 10 and 11 are the cuts of this round.

Why the others stay:

- **The reference walker (row 2, 477 functions).** It is one function per type that a component can hold.
  The earlier rounds tried three ways to shrink it (leaving out leaf fields, a shared empty walker, one
  walker per component) and measured the whole walker at about 1.1 G instructions; none of the three
  lowered the instructions retired. A component cannot say at compile time "nothing below me holds a
  reference" without the compiler walking its field types, which is what the specialisations are.
  Of the 477, about 150 belong to `Messages[M]` resources (the resource, its array, the message type);
  leaving message buffers out of the walk would stop a handle inside a message from being claimed, which
  is a behaviour change.
- **`component_descriptor` (row 3)** is the one generic function per registered type that rounds 1 and 3
  reduced registration to.
- **`system_run` and `system_init` (row 5)** could be one function with a flag (90 fewer functions), but
  the code is the same amount, and the run path would test the flag for every param on every run.
- **The asset store (row 6)** is 44 generic methods for each of 6–7 asset types. A store that keeps its
  values behind a non-generic core with typed shims would remove most of them, but that is a rewrite of
  `pkg/asset/store.v`, not a cut.

## Changes

- **SC1.** The shader variant cache (`pkg/shader/variant_store.v`) writes and reads its entries with plain
  functions (`variant_codec.v`), not through `json2`, which was specialised for every struct, enum and
  array type of `ShaderVariant`.
- **SC2.** `system[S]` hands the parts that do not depend on `S` to a plain `box_system`, so the
  `BoxedSystem` and `SystemConfig` literals are compiled once.
- **SC3.** `World.add_message[M]` registers and inserts `Messages[M]` through the by-id functions, so a
  message type has no `init_resource[Messages[M]]`.
- **SC4.** Generic code inside `pkg/ecs` registers a component with `register_with` directly, so
  `World.register_component[K]` is specialised only for types that code outside names.
- **SC5.** `World.write_message[M]` and `MessageWriter.write` append the message themselves, so a message
  type has no `Messages.write` beside them.
- **SC6.** Plugins: the parts of `add_plugins[P]` and `plugin_entry[P]` that do not depend on `P` move to
  plain functions.
- **SC7.** Final measurements, the two examples, results here.

Behaviour and the public API stay the same. System run, query iteration and resource fetch are not touched.

Checks after each change: `v -W test pkg/ecs` and `v -W test pkg/app`, the module that changed, and
`examples/app/headless.v` and `examples/3d/3d_scene.v` built and run.

## Results

Measured 2026-12-10, baseline sources (`6429966`) and final sources back to back with the same compiler
binary (the pin with patch U, `-prod`), while other agents were building. Wall times are one run each and
loose; trust the function counts, the C size and the instructions.

| | Starter game, before | after | `3d_scene`, before | after | `headless`, before | after |
|---|---|---|---|---|---|---|
| C functions | 7,844 | 7,387 (-457, 5.8%) | 7,832 | 7,374 | 1,956 | 1,949 |
| Generated C | 9.41 MB | 8.87 MB (-5.7%) | 10.16 MB | 9.58 MB | 2.05 MB | 2.03 MB |
| Instructions retired, compiler only | 42.70–42.76 G | 40.28–40.57 G (-5.4%) | 43.57–43.87 G | 41.40–41.85 G | 9.37–9.45 G | 9.40–9.43 G |
| Instructions retired, whole build | 44.1 G | 40.7 G | 44.8 G | 41.8 G | 9.4 G | 9.5 G |
| Generics stage | 2.34 s | 1.93 s | 2.39 s | 1.85 s | 0.26 s | 0.21 s |
| C compile | 2.31 s | 3.29 s (machine busy) | 2.03 s | 2.02 s | 0.52 s | 0.42 s |

Starter game after each change:

| Change | C functions | Generated C |
|---|---|---|
| Baseline | 7,844 | 9.41 MB |
| SC1, shader cache without `json2` | 7,524 | 9.07 MB |
| SC2, `box_system` | 7,525 | 8.98 MB |
| SC3, `add_message` by parts | 7,478 | 8.93 MB |
| SC4, `register_with` inside `pkg/ecs` | 7,430 | 8.92 MB |
| SC5, message write written out | 7,385 | 8.91 MB |
| SC6, plugin entry parts | 7,387 | 8.87 MB |

Instructions (compiler only) fell from 42.7 G to 40.9–41.6 G with SC1 and SC2 and to 40.3–40.6 G at the
end; the steps in between are smaller than the 0.4 G run-to-run spread.

Families, before → after (count, bytes of C):

| Family | Before | After |
|---|---|---|
| `json2` (whole module) | 448, 470,622 | 107, about 110,000 |
| `ecs.system` | 90, 143,710 | 90, 46,682 |
| `ecs.World.init_resource` | 64, 40,728 | 16, 9,594 |
| `ecs.World.add_message` | 48, 31,598 | 48, 21,656 |
| `ecs.World.register_component` | 141, 29,000 | 98, 19,365 |
| `ecs.Messages.write` | 45, 13,432 | 0 |
| `ecs.World.write_message` | 33, 28,493 | 33, 31,714 |
| `app.App.add_plugins` | 45, 33,548 | 45, 11,069 |
| `app.plugin_entry` | 55, 36,253 | 55, 27,090 |

The 107 `json2` functions that are left are plain ones: `pkg/pbr/gltf.v` and `pkg/gltf` use `json2.Any` for
glTF material extensions. The 98 `World.register_component` shims that are left are called with a
concrete type from render code (`pkg/pbr`, `pkg/environment_render`, ...), one per type.

Checks: `v -W test pkg/ecs` (32 files) and `v -W test pkg/app` (7) pass after SC2, SC3 and SC4;
`pkg/ecs/message_test.v` and `pkg/app` after SC5; `pkg/app` after SC6; `v -W test pkg/shader` after SC1
(9 of 10 files: `compile/native_test.v` fails the same way without the change, its glslang glue object in
`vendor/bin` is out of date). `examples/app/headless.v` and `examples/3d/3d_scene.v` build and run
(`3D_SCENE_PASS`) after every change. The starter game builds; it was not run.

## Why not 6,000

The target of about 6,000 functions is not reached: 7,387. What is left in generic families, starter game:

| Family | Functions | Why it stays |
|---|---|---|
| Reference walker (`walk_reference_value`, `walk_component_fields`) | 477 | one per type a component can hold; three earlier attempts removed functions but no instructions (about 1.1 G for all of it) |
| `component_descriptor` | 196 | the one generic function per registered type |
| `system`, `system_init`, `system_run` | 270 | `system` is now a thin shim; `init` and `run` as one function would be the same code and a flag test per param on the run path |
| Asset store (44 families) | 311 | one set of methods per asset type; needs a non-generic store core, a rewrite of `pkg/asset/assets.v` and its lifetime code |
| Plugins (`plugin_entry`, `plugin_build`, `add_plugins`) | 155 | thin already; folding `plugin_entry` into `add_plugins` would copy the method loop into three callers |
| Messages (`add_message` twice, update function, params) | about 250 | `App.add_message` and `World.add_message` are both public; the update function needs the element type |
| Reflection | 156 | per reflected type and field type |
| `World.register_component`, resource accessors | about 150 | one cast or one call per type, called with concrete types |

Counting functions overstates what more cuts would buy. This round removed 5.8% of the functions and 5.4%
of the instructions, and two thirds of that was one module (`json2`) that did not belong in the build.
The families above are one small function per type; merging two of them into one (walker into descriptor,
`system_init` into `system_run`) lowers the count without lowering the work, as rounds 1 and 3 measured.
The next real reductions are a non-generic asset store core (up to about 250 functions and 0.25 MB of C)
and work in the compiler.

## Notes

- **Shader cache format.** Entries are now a length-prefixed text form written by
  `pkg/shader/variant_codec.v`, in files named `<id>.variant` (were `<id>.json`), with
  `variant_cache_format` 3 and a new id prefix. Old entries are never read again and are not deleted.
  The field lists in `encode_variant` and `decode_variant` must follow `ShaderVariant` by hand: a new
  field needs a line in both and a new format number. A round-trip test compares whole values, so a
  forgotten field fails only if the test fixture sets it.
- **`add_plugins` panics** now come from the plain `App.add_plugin_entry`, so the panic's location names
  that function, not `add_plugins`. The messages are the same.
- **`add_message`** inserts `Messages[M]` by id, as `init_resource` does; the debug-only forgotten-bundle
  warning of `init_resource` never applied to it.
- **For the compiler lane.** An array literal whose elements are not constants is emitted as one inlined
  push per element, about 660 bytes of C each: 957 of them are 636 KB of the starter game's 8.87 MB
  (`mesh.cuboid` alone is 146 KB, `pbr.view_uniform` 25 KB). Emitting such a literal as a C array and one
  copy would shrink the C file by about 7% without touching the engine.
- **Run time, seen in passing.** `system_run[S]` calls `field_info(name, is_mut, attrs)` for every param on
  every run, and `get_resource_mut[H]` looks the component id up in a map on every call. Neither was
  changed here.

## Round 4: a non-generic asset store core

Measured 2026-12-11 on `bi-cuts4`, baseline `686170c` (the pin with patches V and W, `-prod`) and final
`SC9` with the same compiler binary, the same scripts as round 3, while other lanes were building. The
baseline's starter game is 7,425 functions, not round 3's 7,387: the sources moved on (merged lanes).
Compiler-only instructions are two runs each, the baseline rerun right after the final runs.

| | Starter game, before | after | `3d_scene`, before | after | `headless`, before | after |
|---|---|---|---|---|---|---|
| C functions | 7,425 | 7,157 (-268) | 7,412 | 7,144 (-268) | 1,954 | 1,954 |
| Generated C | 8.93 MB | 8.49 MB (-5.0%) | 9.64 MB | 9.13 MB (-5.3%) | 2.03 MB | 2.03 MB |
| Instructions retired, compiler only | 38.95–39.22 G | 35.72–36.21 G (-8%) | 40.02–40.20 G | 36.61–36.72 G (-8.6%) | 9.43–9.44 G | 9.40–9.44 G |
| Instructions retired, whole build | 42.5 G | 36.4 G | 43.2 G | 36.9 G | 10.9 G | 9.4 G |
| Peak memory, whole build | 1.90 GB | 1.75 GB | 1.94 GB | 1.78 GB | 0.60 GB | 0.60 GB |
| Generics stage | 1.80 s | 1.53 s | 1.80 s | 1.57 s | 0.34 s | 0.20 s |

`examples/gltf/load_gltf.v` (13 asset types and loaders): 8,606 → 8,039 functions, 11.38 → 10.30 MB of C.
In the starter game the asset families went from 311 functions (315 KB) to 122 (62 KB); most of the rest
of the drop is the 14 closures `bind_store` made per asset type.

What changed:

- **SC8.** `Store` is no longer generic. Values are `elem_size` bytes each in one buffer from
  `vcalloc_heap` (scanned by the GC, not a scoped arena), UUID assets are one such allocation each, ids
  and events are untyped records with the fields of `AssetId[A]` / `AssetEvent[A]` in the same order (so
  `ids()` hands its array over as typed). The one typed thing a store needs, the asset handles inside a
  value, is a descriptor function `dependency_ids_of[A]` set by `Assets.new[A]`. Lifetime, ownership,
  leases, dependency and loader-dependency claims, revisions and audits run once for all asset types;
  `AssetLease` is untyped and is the claim data itself. The server's `AssetType` holds the store and has
  methods instead of 14 closures per type. `Assets[A]` and `StrongHandle[A]` are casts over this.
  `Assets.get` / `get_mut` stay a direct index into the buffer (no map lookup, no allocation).
- **SC9.** `ServerState.load_typed`, `load_dependency` and `LoadContext.add_labeled_asset` are one-line
  typed shims over `load_index`, `load_dependency_index` and `reserve_label`, which take the type id.

API: `asset.Store[A]` is now the non-generic `asset.Store`; its typed methods are gone (they were only
used inside `pkg/asset`). `Assets[A].store` is `&Store`, so `Assets[A]{ store: other.store }` still
works. Everything else on `Assets[A]`, `Handle[A]`, `StrongHandle[A]`, `AssetServer` and the events is
unchanged.

Checked: `pkg/asset` (14 files), `pkg/ecs` (32), `pkg/world_serialization`; `app/headless`, `3d/3d_scene`
(`3D_SCENE_PASS`), `2d/sprite_sheet`, `gltf/load_gltf` (`PENDING_GLTF_PASS`, also with
`VOLERY_ASSET_AUDIT=1`), `gltf/gltf_materials` (`GLTF_MATERIALS_PASS`) built and ran on macOS.
Not checked: other platforms; the web build (`vcalloc_heap` and the store's buffer have no
platform-specific code); run-time cost of `get`/`get_mut` was not timed, only kept to the same work.

What is left of the asset families is the per-type part that has to stay: `append_dependencies` (one
per field type), `dependency_ids_of`, `init_asset`, `AssetEvents.run` and the `Assets`/`Handle` methods
the ECS interfaces call (`component_claim`, `reference_source_*`). The ECS side of an asset type
(`Res[Assets[A]]`, `MessageWriter[AssetEvent[A]]` params, `Messages` accessors) is about as large again
and belongs to the message and resource families above.
