# Fewer specialisations per component type

Written 2026-12-10. Task list: [10-12-26-component-registration-specialisations-todo.md](10-12-26-component-registration-specialisations-todo.md).

## Why

A game build with the default plugins spends about 53% of its time specialising generic code and about 30%
compiling the generated C. The game registers 340 component types, and each one costs ten or more generic
functions from `pkg/ecs`: `component_descriptor[K]` calls six generic helpers, and two of those walk every
field type. In the starter game that is 3,658 functions and 1.63 MB of the 13.0 MB of generated C.

Most of these functions do nothing for most types: few components have hook methods, required components,
or a field that can hold a component reference (an asset handle).

## Baseline

Game sources against engine `7f2125e`, V pin `9b07bd5` with patches A–Q, macOS arm64:

- 13,559 C functions, 13.0 MB of generated C
- generics stage 4.5–4.8 s, C compile 2.5–2.7 s, total 8.4–9.3 s
- 70.5–71.5 G instructions retired

## Changes

- **CR1.** `component_descriptor[K]` asks for hooks, required components and the reference-source functions
  only when `K` has the method or marker that they look for. The helpers keep their code; they are no
  longer specialised for types that cannot use them.
- **CR2.** The two reference visitors of a component are plain generic functions
  (`visit_component_fields[K]`, `audit_component_fields[K]`), not closures made by another generic
  function. That is two specialisations per component, not four.
- **CR3.** Measure against the baseline and record the numbers here.
- **CR4.** One walker over the types reachable from a component's fields, shared by the claim visitor and
  the audit, in place of `visit_component_reference[T]` and `audit_reference_value[T]` (469
  specialisations each).

Behaviour must not change: hooks, required components, relationship hooks, reference claims and the
reference audit keep their results. Checks: `v -W test pkg/ecs pkg/asset pkg/text`, one 3D example, and the
starter game.

## Results

Measured 2026-12-10 with the same compiler binary, runs alternated on a quiet machine. (The baseline
section above was measured under more load; these are the figures to compare.)

| | Before | After |
|---|---|---|
| C functions | 13,559 | 11,222 |
| Component-registration functions | 3,658 | 2,001 |
| Generics stage | about 4.0 s | 3.6–3.8 s |
| Instructions retired | 70.3–70.7 G | 66.9–67.1 G |
| Whole build | 7.79–8.04 s | 7.38–7.52 s |

Specialisations left per helper: `component_hooks` 6, `required_of` 17, `component_reference_source` 7,
`component_reference_source_removal` 7, `add_relationship_hooks` 6 (each was 340).

Checks: `v -W test pkg/ecs` (32 files), `pkg/asset pkg/text` (23), `pkg/camera pkg/sprite pkg/app` (16) pass;
`examples/3d/3d_scene.v` and the starter game build.

### CR4

Measured 2026-12-10 after CR1–CR3, with compiler patches R and S in place (see `PATCHES.md`), two runs:

| | Before | After |
|---|---|---|
| C functions | 11,222 | 10,521 |
| Generics stage | 2.99–3.08 s | 2.75–2.79 s |
| Instructions retired | 61.4–61.6 G | 59.3–60.2 G |
| Whole build | 6.59–6.66 s | 6.27–6.53 s |

`walk_reference_value[T]` and `walk_component_fields[K]` replace the two walkers and the two per-component
visitors. `ComponentInfo.reference_audit` is gone: an audit runs the component's one walker in audit mode. A
type that takes part in only one pass (`text.FontSource` has claims but no audit key) is a leaf in that
pass and is walked through in the other, as before.

Checks: `v -W test pkg/ecs pkg/asset pkg/text` (55 files) pass; the starter game builds.

## Not done

- **No visitor for components without reference fields.** It needs `$if field.typ is ...` inside
  `component_descriptor`, and the compiler then fails in six `pkg/ecs` test files with "cannot evaluate `$if`
  condition `field.typ is ...` at compile time" (the issue recorded in `pkg/ecs/README.md`). It would also
  stop journalling writes to those components (179 of 340 in the game).
