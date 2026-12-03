module picking

import time
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.math

// Pointer events, ported from Bevy 0.20 `bevy_picking/src/events.rs`.
//
// Bevy's generic `Pointer<E>` is flat structs here, one per event, each with
// `entity` (the current target), `pointer` and the event's own fields.
// The 17 structs follow one pattern; keep them in step. Each is triggered as an
// observer event that bubbles up `ChildOf` and then to the window (Bevy's
// `PointerTraversal`), and written as a message.

// PointerCancel: the pointer is cancelled over the entity (Bevy's `PointerCancel`).
@[volery.ecs.Propagate]
pub struct PointerCancel {
pub:
	entity  ecs.Entity
	pointer Pointer
	hit     HitData
}

// event_traversal marks `PointerCancel` as routed by `traverse`; never called.
pub fn (_ PointerCancel) event_traversal() {}

// traverse returns the next entity of the bubbling (Bevy's `PointerTraversal`).
pub fn (e &PointerCancel) traverse(w &ecs.World, current ecs.Entity) ?ecs.Entity {
	return pointer_traverse(w, current, e.pointer)
}

// PointerOver: the pointer starts hovering the entity (Bevy's `PointerOver`).
@[volery.ecs.Propagate]
pub struct PointerOver {
pub:
	entity  ecs.Entity
	pointer Pointer
	hit     HitData
}

// event_traversal marks `PointerOver` as routed by `traverse`; never called.
pub fn (_ PointerOver) event_traversal() {}

// traverse returns the next entity of the bubbling (Bevy's `PointerTraversal`).
pub fn (e &PointerOver) traverse(w &ecs.World, current ecs.Entity) ?ecs.Entity {
	return pointer_traverse(w, current, e.pointer)
}

// PointerEnter: the pointer enters the entity or one of its descendants (like the web's `mouseenter`); `is_in_bounds` is whether it is over the entity itself (Bevy's `PointerEnter`).
@[volery.ecs.Propagate]
pub struct PointerEnter {
pub:
	entity       ecs.Entity
	pointer      Pointer
	hit          HitData
	is_in_bounds bool
}

// event_traversal marks `PointerEnter` as routed by `traverse`; never called.
pub fn (_ PointerEnter) event_traversal() {}

// traverse returns the next entity of the bubbling (Bevy's `PointerTraversal`).
pub fn (e &PointerEnter) traverse(w &ecs.World, current ecs.Entity) ?ecs.Entity {
	return pointer_traverse(w, current, e.pointer)
}

// PointerOut: the pointer stops hovering the entity (Bevy's `PointerOut`).
@[volery.ecs.Propagate]
pub struct PointerOut {
pub:
	entity  ecs.Entity
	pointer Pointer
	hit     HitData
}

// event_traversal marks `PointerOut` as routed by `traverse`; never called.
pub fn (_ PointerOut) event_traversal() {}

// traverse returns the next entity of the bubbling (Bevy's `PointerTraversal`).
pub fn (e &PointerOut) traverse(w &ecs.World, current ecs.Entity) ?ecs.Entity {
	return pointer_traverse(w, current, e.pointer)
}

// PointerLeave: the pointer leaves the entity and all its descendants (like `mouseleave`); sent without propagation, to each entity left (Bevy's `PointerLeave`).
@[volery.ecs.Propagate]
pub struct PointerLeave {
pub:
	entity        ecs.Entity
	pointer       Pointer
	hit           HitData
	was_in_bounds bool
}

// event_traversal marks `PointerLeave` as routed by `traverse`; never called.
pub fn (_ PointerLeave) event_traversal() {}

// traverse returns the next entity of the bubbling (Bevy's `PointerTraversal`).
pub fn (e &PointerLeave) traverse(w &ecs.World, current ecs.Entity) ?ecs.Entity {
	return pointer_traverse(w, current, e.pointer)
}

// PointerPress: the pointer presses a button over the entity; `count` counts quick repeats (Bevy's `PointerPress`).
@[volery.ecs.Propagate]
pub struct PointerPress {
pub:
	entity  ecs.Entity
	pointer Pointer
	button  PointerButton
	hit     HitData
	count   u8
}

// event_traversal marks `PointerPress` as routed by `traverse`; never called.
pub fn (_ PointerPress) event_traversal() {}

// traverse returns the next entity of the bubbling (Bevy's `PointerTraversal`).
pub fn (e &PointerPress) traverse(w &ecs.World, current ecs.Entity) ?ecs.Entity {
	return pointer_traverse(w, current, e.pointer)
}

// PointerRelease: the pointer releases a button over the entity (Bevy's `PointerRelease`).
@[volery.ecs.Propagate]
pub struct PointerRelease {
pub:
	entity  ecs.Entity
	pointer Pointer
	button  PointerButton
	hit     HitData
}

// event_traversal marks `PointerRelease` as routed by `traverse`; never called.
pub fn (_ PointerRelease) event_traversal() {}

// traverse returns the next entity of the bubbling (Bevy's `PointerTraversal`).
pub fn (e &PointerRelease) traverse(w &ecs.World, current ecs.Entity) ?ecs.Entity {
	return pointer_traverse(w, current, e.pointer)
}

// PointerClick: the pointer presses and releases a button over the same entity (Bevy's `PointerClick`).
@[volery.ecs.Propagate]
pub struct PointerClick {
pub:
	entity   ecs.Entity
	pointer  Pointer
	button   PointerButton
	hit      HitData
	duration time.Duration
	count    u8
}

// event_traversal marks `PointerClick` as routed by `traverse`; never called.
pub fn (_ PointerClick) event_traversal() {}

// traverse returns the next entity of the bubbling (Bevy's `PointerTraversal`).
pub fn (e &PointerClick) traverse(w &ecs.World, current ecs.Entity) ?ecs.Entity {
	return pointer_traverse(w, current, e.pointer)
}

// PointerMove: the pointer moves over the entity (Bevy's `PointerMove`).
@[volery.ecs.Propagate]
pub struct PointerMove {
pub:
	entity  ecs.Entity
	pointer Pointer
	hit     HitData
	delta   math.Vec2
}

// event_traversal marks `PointerMove` as routed by `traverse`; never called.
pub fn (_ PointerMove) event_traversal() {}

// traverse returns the next entity of the bubbling (Bevy's `PointerTraversal`).
pub fn (e &PointerMove) traverse(w &ecs.World, current ecs.Entity) ?ecs.Entity {
	return pointer_traverse(w, current, e.pointer)
}

// PointerDragStart: the pointer starts dragging the entity it pressed (Bevy's `PointerDragStart`).
@[volery.ecs.Propagate]
pub struct PointerDragStart {
pub:
	entity  ecs.Entity
	pointer Pointer
	button  PointerButton
	hit     HitData
}

// event_traversal marks `PointerDragStart` as routed by `traverse`; never called.
pub fn (_ PointerDragStart) event_traversal() {}

// traverse returns the next entity of the bubbling (Bevy's `PointerTraversal`).
pub fn (e &PointerDragStart) traverse(w &ecs.World, current ecs.Entity) ?ecs.Entity {
	return pointer_traverse(w, current, e.pointer)
}

// PointerDrag: the pointer drags the entity; `distance` is from the drag start, `delta` from the last drag event (Bevy's `PointerDrag`).
@[volery.ecs.Propagate]
pub struct PointerDrag {
pub:
	entity   ecs.Entity
	pointer  Pointer
	button   PointerButton
	distance math.Vec2
	delta    math.Vec2
}

// event_traversal marks `PointerDrag` as routed by `traverse`; never called.
pub fn (_ PointerDrag) event_traversal() {}

// traverse returns the next entity of the bubbling (Bevy's `PointerTraversal`).
pub fn (e &PointerDrag) traverse(w &ecs.World, current ecs.Entity) ?ecs.Entity {
	return pointer_traverse(w, current, e.pointer)
}

// PointerDragEnd: the pointer stops dragging the entity (Bevy's `PointerDragEnd`).
@[volery.ecs.Propagate]
pub struct PointerDragEnd {
pub:
	entity   ecs.Entity
	pointer  Pointer
	button   PointerButton
	distance math.Vec2
}

// event_traversal marks `PointerDragEnd` as routed by `traverse`; never called.
pub fn (_ PointerDragEnd) event_traversal() {}

// traverse returns the next entity of the bubbling (Bevy's `PointerTraversal`).
pub fn (e &PointerDragEnd) traverse(w &ecs.World, current ecs.Entity) ?ecs.Entity {
	return pointer_traverse(w, current, e.pointer)
}

// PointerDragEnter: the pointer drags `dragged` onto the entity (Bevy's `PointerDragEnter`).
@[volery.ecs.Propagate]
pub struct PointerDragEnter {
pub:
	entity  ecs.Entity
	pointer Pointer
	button  PointerButton
	dragged ecs.Entity
	hit     HitData
}

// event_traversal marks `PointerDragEnter` as routed by `traverse`; never called.
pub fn (_ PointerDragEnter) event_traversal() {}

// traverse returns the next entity of the bubbling (Bevy's `PointerTraversal`).
pub fn (e &PointerDragEnter) traverse(w &ecs.World, current ecs.Entity) ?ecs.Entity {
	return pointer_traverse(w, current, e.pointer)
}

// PointerDragOver: the pointer drags `dragged` over the entity (Bevy's `PointerDragOver`).
@[volery.ecs.Propagate]
pub struct PointerDragOver {
pub:
	entity  ecs.Entity
	pointer Pointer
	button  PointerButton
	dragged ecs.Entity
	hit     HitData
}

// event_traversal marks `PointerDragOver` as routed by `traverse`; never called.
pub fn (_ PointerDragOver) event_traversal() {}

// traverse returns the next entity of the bubbling (Bevy's `PointerTraversal`).
pub fn (e &PointerDragOver) traverse(w &ecs.World, current ecs.Entity) ?ecs.Entity {
	return pointer_traverse(w, current, e.pointer)
}

// PointerDragLeave: the pointer drags `dragged` off the entity (Bevy's `PointerDragLeave`).
@[volery.ecs.Propagate]
pub struct PointerDragLeave {
pub:
	entity  ecs.Entity
	pointer Pointer
	button  PointerButton
	dragged ecs.Entity
	hit     HitData
}

// event_traversal marks `PointerDragLeave` as routed by `traverse`; never called.
pub fn (_ PointerDragLeave) event_traversal() {}

// traverse returns the next entity of the bubbling (Bevy's `PointerTraversal`).
pub fn (e &PointerDragLeave) traverse(w &ecs.World, current ecs.Entity) ?ecs.Entity {
	return pointer_traverse(w, current, e.pointer)
}

// PointerDragDrop: the pointer drops `dropped` onto the entity (Bevy's `PointerDragDrop`).
@[volery.ecs.Propagate]
pub struct PointerDragDrop {
pub:
	entity  ecs.Entity
	pointer Pointer
	button  PointerButton
	dropped ecs.Entity
	hit     HitData
}

// event_traversal marks `PointerDragDrop` as routed by `traverse`; never called.
pub fn (_ PointerDragDrop) event_traversal() {}

// traverse returns the next entity of the bubbling (Bevy's `PointerTraversal`).
pub fn (e &PointerDragDrop) traverse(w &ecs.World, current ecs.Entity) ?ecs.Entity {
	return pointer_traverse(w, current, e.pointer)
}

// PointerScroll: the pointer scrolls over the entity (Bevy's `PointerScroll`).
@[volery.ecs.Propagate]
pub struct PointerScroll {
pub:
	entity  ecs.Entity
	pointer Pointer
	unit    input.MouseScrollUnit
	x       f32
	y       f32
	hit     HitData
	phase   input.TouchPhase
}

// event_traversal marks `PointerScroll` as routed by `traverse`; never called.
pub fn (_ PointerScroll) event_traversal() {}

// traverse returns the next entity of the bubbling (Bevy's `PointerTraversal`).
pub fn (e &PointerScroll) traverse(w &ecs.World, current ecs.Entity) ?ecs.Entity {
	return pointer_traverse(w, current, e.pointer)
}
