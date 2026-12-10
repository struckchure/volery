# One specialisation per registered type

Written 2026-12-10. Task list: [10-12-26-registration-descriptors-todo.md](10-12-26-registration-descriptors-todo.md).
Follows [the component-registration plan](10-12-26-component-registration-specialisations-plan.md).

## Why

After CR1–CR4 the starter game still gets a chain of generic functions for every component, bundle and
resource type. Each link is a thin shim that calls the next with the same type, so each type pays for
several specialisations where one would do. Some links are specialised for types that never run them: the
bundle path is compiled for every plain component, and with it a component registration for each of the
component's field types.

## Baseline

Starter game against `895d785`, V pin `9b07bd5` with patches A–S, macOS arm64, machine shared with other
builds (instructions retired and function counts are the stable figures):

- 10,521 C functions
- generics stage 2.75–2.9 s, whole build 6.3–7.1 s
- 60.9 G instructions retired

Specialisations per family: `walk_reference_value` 469, `component_descriptor` 340,
`Components.register_component` 340, `walk_component_fields` 234, `World.register_component` 148,
`bundle_field` 144, `is_bundle` / `bundle_parts` / `World.warn_unmarked_bundle` / `World.bundle_info` 130 each,
`World.insert` 116, `World.insert_resource` / `World.resource_bundle_info` 85 each, `World.init_resource` 68,
`require` / `required_id` / `required_insert` 23 each, `type_key` / `plugin_entry` / `plugin_build` 55 each,
`App.add_plugins` / `App.try_add_plugins` 46 each.

## Changes

- **RD1.** Registration by descriptor function. `Components.register_with(type_idx, descriptor_fn)` is the
  non-generic registration: it looks the type up and calls `component_descriptor[K]` (passed as a function)
  only on a miss. `World.register_component[K]`, `Components.register_component[K]` and the callers inside
  `pkg/ecs` registration code call it directly, so the two shims are no longer chained.
- **RD2.** Bundles. `World.bundle_info[K]` decides at compile time whether `K` is a bundle, so
  `bundle_parts[K]` and `bundle_field` are specialised for real bundles only (today also for every plain
  component and its field types, which also drags in `component_descriptor` for those field types).
  `is_bundle[K]` is no longer called from it. `warn_unmarked_bundle[K]` is asked for in debug and test
  builds only.
- **RD3.** Resources. `insert_resource[H]` hands a non-generic `insert_resource_parts` the component id, the
  `ResourceBundle[H]` value and its two offsets; `resource_bundle_info[H]` goes away and a replaced resource
  is inserted by id, not through `World.insert[H]`.
- **RD4.** Required components. `Required` carries the type index and descriptor function; `id` and `insert`
  are non-generic (`required_id[T]` and `required_insert[T]` go away).
- **RD5.** Reference walker: do not specialise `walk_reference_value` for fields that cannot hold a reference
  (numbers, strings, enums, booleans), if the compiler can decide that per field cheaply. Measure; revert if
  it does not pay.
- **RD6.** Plugins: `type_key[P]` becomes a plain function of the type index; `add_plugins[P]` no longer
  chains through `try_add_plugins[P]`.
- **RD7.** Final checks and results.
- **RD8.** (added) `init_resource[H]` builds the value in its `ResourceBundle[H]` and calls
  `insert_resource_parts` itself, so a resource that is only initialised has no `insert_resource[H]`.
- **RD9.** (added) `ResourceBundle[H]` goes away. RD8's `ResourceBundle[H]{...}` literal inside
  `init_resource[H]` got a wrong C type name when `H` was written without its module and the engine was
  imported as `volery.pkg.ecs` (`examples/app/headless.v` failed to compile; the starter game and the tests did
  not show it). The non-generic `insert_resource_by_id(id, value)` now spawns a new resource entity from a
  copy of the value followed by its `IsResource`, with a bundle info cached by the resource's component id
  (`Bundles.by_resource`). That costs one small allocation when a resource's entity is first created; replacing
  a resource is unchanged.
- **RD10.** (added) `component_descriptor[K]` counted fields with `_ = f` in the `$for`, which made the compiler
  emit a `FieldData` literal (two array allocations) per field. The loop only counts now.

Behaviour must not change. Insert and spawn paths get no new allocation or map lookup.

## Results

Measured 2026-12-10, baseline sources (`895d785`) and final sources back to back with the same compiler
binary, two runs each. "Compiler only" is the V front end writing the C file, without the C compile; its
instruction count varies by about 0.1 G between runs, the whole build's by about 0.4 G.

| | Before | After |
|---|---|---|
| C functions | 10,521 | 8,777 |
| Generated C | 11.71 MB | 10.12 MB |
| Instructions retired, whole build | 59.8–60.1 G | 46.1–46.3 G |
| Instructions retired, compiler only | 59.5 G | 45.8 G |
| Generics stage | 2.84–2.87 s | 2.06–2.10 s |
| C compile | 2.37–2.40 s | 2.03–2.11 s |
| Whole build | 6.49–6.50 s | 5.13–5.28 s |

Specialisations per family, before → after:

| Family | Before | After |
|---|---|---|
| `walk_reference_value` | 469 | 288 |
| `walk_component_fields` | 234 | 189 |
| `component_descriptor` | 340 | 196 |
| `Components.register_component` | 340 | 1 |
| `World.register_component` | 148 | 147 |
| `bundle_field` | 144 | 0 |
| `bundle_parts`, `is_bundle`, `World.warn_unmarked_bundle` | 130 each | 0 |
| `World.bundle_info` | 130 | 27 |
| `World.insert` | 116 | 12 |
| `World.insert_resource` | 85 | 18 |
| `World.resource_bundle_info` | 85 | 0 (one plain function) |
| `World.init_resource` | 68 | 68 |
| `require` | 23 | 23 |
| `required_id`, `required_insert` | 23 each | 0 |
| `type_key` | 55 | 0 |
| `App.add_plugins` | 46 | 46 |
| `App.try_add_plugins` | 46 | 0 |
| `plugin_entry`, `plugin_build` | 55 each | 55 each |

The starter game has no `@[volery.ecs.Bundle]` type, so the bundle field walk is not specialised at all
there; the 144 component registrations that the old bundle path compiled for field types of plain
components (never run) are gone, which is why `component_descriptor` and the walkers fell too. The 85
`ResourceBundle[H]` struct types are gone as well.

Instructions retired (compiler only) after each step: RD1 not measured alone (whole build 60.9 → 56.8 G),
RD2 54.1 G and RD3 51.4 G (whole build), RD4 50.2–50.3 G, RD6 48.8 G, RD8 48.5 G, RD9 + RD10 45.8 G.

Checks: `v -W test pkg/ecs pkg/app pkg/asset pkg/text` (62 files) and
`v -W test pkg/time pkg/diagnostic pkg/transform pkg/input` (16 files) pass; `examples/app/headless.v` builds
and runs; the starter game builds (it was not run).

## Behaviour notes

- A resource that is replaced is inserted by component id, as `insert_by_id` does. A resource type marked
  `@[volery.ecs.Bundle]` was flattened into its fields on replacement before (on its first insert it was
  not); now it is one component both times.
- The bundle info of a resource entity is named `ecs.ResourceBundle[<component name>]`; before it was V's
  name for `ResourceBundle[H]`. It is cached in `Bundles.by_resource`, not `by_type`.
- Creating a resource's entity copies the value into a temporary buffer (one allocation per resource entity,
  not per insert).
- `Required` has new fields (`type_idx`, `descriptor`, `bundle_insert_fn`, `check_fn`) in place of `id_fn` and
  `insert_fn`. Nothing outside `require` built one.
- `init_resource` no longer gives the forgotten-bundle warning in the case where `from_world` inserts the
  same resource itself (debug and test builds only).

## Not done

- **RD5, leaf fields in the reference walker.** `$if field.is_struct || field.is_array || ...` around the
  recursive call removed 37 `walk_reference_value` specialisations, and the same test in
  `component_descriptor` (a shared empty walker for components without such fields) removed 65
  `walk_component_fields`; neither lowered instructions retired (50.5–50.9 G against 50.2–50.3 G for the
  second) and the C file grew. Both reverted. It would also skip an enum or number type that implements
  `ComponentReference`.
- **One walker per component.** Registering `walk_reference_value[K]` itself (pointer argument, a `top`
  flag) replaces 189 `walk_component_fields` with 189 new `walk_reference_value`: components are rarely
  fields of other components. Same function count, more instructions. Reverted.
- The whole reference walker (477 functions) costs about 1.1 G instructions (measured by leaving
  `references` unset), so nothing more is to be had there.
- `Components.component_id[K]` (96) is a leaf called by the read accessors (`World.get`, `get_resource`,
  ...), which another plan covers. `World.register_component[K]` (147) is a leaf that engine systems call
  with a concrete type.
- `pkg/reflect/docs_generated_d_volery_reflect_docs.v` was already out of date and is not regenerated here
  (it still has an entry for `ecs::ResourceBundle`).
