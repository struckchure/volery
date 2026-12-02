# volery.pkg.animation

Bevy 0.20's `bevy_animation` (Phase 10, T10l–T10m): clips of curves on
animatable fields, animation graphs evaluated per target, players,
transitions and animation events. D19 governs the design.

```sh
VJOBS=1 v -nocache test pkg/animation
```

| File | What |
|---|---|
| `animatable.v` | `ValueKind`, `AnimValue`, `interpolate`, `blend`, `interpolate_with_cubic_bezier` (Bevy's `animatable.rs`) |
| `curves.v` | `AnimatedField` / `animated_field[C, V]`, the curve sum type `CurveData` (constant, keyframes, wide keyframes, `CustomCurve`), `VariableCurve` (Bevy's `animation_curves.rs`, `gltf_curves.rs`, `morph.rs`) |
| `animation.v` | `AnimationTargetId`, `AnimatedBy`, `AnimationClip` and its events, `ActiveAnimation`, `AnimationPlayer`, event windows (Bevy's `lib.rs`) |
| `evaluator.v` | The per-property evaluators and `EvaluationState` (the stack machine) |
| `graph.v`, `graph_ron.v` | `AnimationGraph`, the threaded post-order graph and per-target subgraphs, `.animgraph.ron` load/save (Bevy's `graph.rs`) |
| `transition.v` | `AnimationTransitions` (Bevy's `transition.rs`) |
| `plugin.v` | `AnimationPlugin` and its six systems, `AnimationSystems` |

## Design (D19)

- **Values are a closed set.** `AnimValue` is a kind (f32, vec2, vec3, vec4 and
  four-f32 colours, quat, rot2, bool) and four f32. Evaluators are not generic:
  one `Evaluator` per property, keyed by an integer (`component type index << 32
  | field index`, or `weights_evaluator_key` for morph weights), found through a
  map, replacing Bevy's `TypeId`-keyed `Box<dyn AnimationCurveEvaluator>`.
- **Curves are a sum type**: `ConstantCurve | KeyframeCurve | WideKeyframeCurve |
  CustomCurveBox`. `KeyframeCurve` holds flat values with linear, step or cubic
  (glTF Hermite) interpolation; `animatable_curve_from[V]` wraps any
  `curve.Curve[V]` (easing, adaptors) as a `CustomCurve`.
- **Fields are byte offsets.** `animated_field[C, V]('name')` finds the field at
  compile time and keeps its offset; commit copies the value into the component
  storage (`get_mut_by_id`, so change detection marks it). D19's ParsedPath
  route is not needed for named struct fields.
- **Copied exactly from Bevy:** `ActiveAnimation::update` wrap and completion
  rules, event windows (forward, reverse, looping), the post-order threading
  (children descending) and pruned subgraphs, the running weighted average and
  additive semantics, bool taking the heaviest value, slerp for rotations,
  greedy transition weights, 64 mask groups, blake3 target ids.
- **Systems are exclusive** (`animate_targets` writes any component, D19) and
  run chained in `PostUpdate` before transform propagation. Evaluation is on one
  thread.

## Divergences

- Graphs are re-threaded when the graph's or a clip's asset revision changes
  (Bevy reacts to asset events); only graphs used by players are threaded.
- `trigger_untargeted_animation_events` skips a player whose graph is missing;
  Bevy returns from the whole system.
- Events: `add_event[E]` triggers a copy of any struct through observers, setting
  its `entity` field (if any) to the target; no derive. Event functions are plain
  closures.
- Wide cubic morph weights use the glTF tangent order; Bevy's
  `cubic_spline_interpolate_slices` swaps the next key's in-tangent and value.
- `AnimationSystems` lives here, not in `app`.
- The asset stores are found by component name: under the pinned V, a nested
  generic `get_resource[asset.Assets[AnimationGraph]]` called in this module
  from a program whose main module is another one is emitted with an
  unqualified type and finds nothing (`plugin.v`, `clips_of`).

## Tests

Bevy's: the six event-trigger tests, `test_animation_target_id` (no golden UUID
exists in Bevy; version and variant bits are checked), `test_sample_at_time`,
`test_sample_animation_curve`, the animated-field test, the four `test_rot2_*`
blend tests and the four `subgraph_*` tests. Our own: post-order order, masks,
keyframe/step/cubic/quat sampling, custom curves, wrap rules, player controls,
and an ECS level suite (`evaluation_test.v`): blending, additive nodes, masks,
transitions, events through observers, morph weights, re-threading; plus the
plugin in an App and Bevy's `Fox.animgraph.ron`.
