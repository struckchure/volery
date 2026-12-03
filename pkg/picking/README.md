# volery.pkg.picking

Bevy 0.20's `bevy_picking`: pointers, hit backends, hover and pointer events.
Phase 9 T9a ([spec](../../docs/phases/phase-09-interaction-and-widgets.md)).

The pipeline is Bevy's. Input (`PointerInputPlugin`) turns window events into
`PointerInput` messages; `PointerInputReceive` moves and presses the pointer
entities; backends write `PointerHits`; `GenerateHoverMap` builds `HoverMap`
(top layer first, nearest first, until an entity blocks); `PointerEvents`
compares it with `PreviousHoverMap` and the input to trigger the events.
Backends are separate plugins: UI (`pkg/ui`, `UiPickingPlugin`, added by
`UiPlugin`), sprites (`pkg/sprite`, `SpritePickingPlugin`) and meshes
(`MeshPickingPlugin`, here, opt-in as in Bevy).
The window itself is a hit behind everything (`UpdateWindowHits`).

## Differences from Bevy

- **Events are flat structs** (`PointerClick`, `PointerDragStart`, …) where Bevy
  has `Pointer<E>`; each has `entity`, `pointer` and its own fields
  (`event_types.v`). They are triggered as observer events and written as
  messages, as in Bevy.
- **Bubbling** uses the ECS's `EventTraversal` (added for this): up `ChildOf`,
  then from a root that is not a window to the pointer's window (Bevy's
  `PointerTraversal`). The event's `entity` follows the current target.
- **`PointerEnter` bubbles**, as Bevy 0.20's code does (`auto_propagate`, sent
  with a propagating pointer; only `PointerLeave` is sent without propagation),
  even though its docs describe enter events per entity. So a child's enter also
  reaches the parent's observers as an in-bounds enter. Bevy's own
  `enter_leave_events` test expects counts without those bubbled enters; our
  port (`picking_test.v`) keeps every other count and records the difference.
  Running the upstream test was not allowed in the session that ported it; to
  settle it, run `cargo test -p bevy_picking enter_leave_events` in `.ref/bevy`.
- **`PointerId::Custom`** carries a `u64` instead of a UUID. Maps keyed by
  pointer use `PointerId.key()` (V map keys are strings or numbers).
- **Run conditions on `PickingSettings`** are checks at the start of each
  system; the systems are exclusive (`WorldAccess`) and read messages with
  their own `MessageCursor`.
- `HitData.extra` is an empty interface (Bevy's `Arc<dyn Any>`); match it with
  `is`.
- `PointerScroll.phase` is always `.moved`: our `MouseWheel` has no phase yet.
- Map iteration is in insertion order, so events for several entities in one
  frame come in a fixed order (Bevy's hash maps give no order).

## Mesh picking

`mesh_picking.v` is Bevy's `mesh_picking` module: `MeshPickingPlugin`,
`mesh_ray_cast` (Bevy's `MeshRayCast::cast_ray`: world bounding boxes first,
nearest first, then triangles until the nearest blocking hit),
`ray_mesh_intersection`, `ray_triangle_intersection` (Möller–Trumbore) and
`ray_aabb_intersection_3d`. Bevy's borrowed closures in `MeshRayCastSettings`
are optional function fields; the culling pass runs on one thread (Bevy uses
`par_iter`). Meshes are found through their `camera.Aabb`, as in Bevy.

## Tests

`picking_test.v`: Bevy's hover tests (`update_is_hovered_*`, the six capture
tests), `enter_leave_events` (see above), hover map layering and blocking,
interaction state, click order and multi-click counts, the drag sequence, and
bubbling to the window. `app_test.v`: the plugins in an `App` with window events. `mesh_picking_test.v`:
Bevy's ten ray cast tests, world-space hit data, the box test, and casting over
meshes in a world (nearest first, blocking, visibility).
