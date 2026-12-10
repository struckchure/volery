# One specialisation per registered type

Written 2026-12-10. Task list: [10-12-26-registration-descriptors-todo.md](10-12-26-registration-descriptors-todo.md).
Follows [the component-registration plan](archive/10-12-26-component-registration-specialisations-plan.md).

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

(filled in as tasks land)
