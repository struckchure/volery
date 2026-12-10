# Specialisation cuts, round 3

Written 2026-12-10. Task list: [10-12-26-specialisation-cuts-round-3-todo.md](10-12-26-specialisation-cuts-round-3-todo.md).
Tasks PF11 and PF12 of [the build and runtime performance plan](10-12-26-build-and-runtime-performance-plan.md).
Follows the three earlier rounds:
[component registration](archive/10-12-26-component-registration-specialisations-plan.md),
[systems and resources](archive/10-12-26-system-specialisations-plan.md) and
[registration descriptors](archive/10-12-26-registration-descriptors-plan.md).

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

Behaviour and the public API stay the same. System run, query iteration and resource fetch get no new
allocation, map lookup or branch.

Checks after each change: `v -W test pkg/ecs` and `v -W test pkg/app`, the module that changed, and
`examples/app/headless.v` and `examples/3d/3d_scene.v` built and run.
