module picking

import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.math

// Pointers, ported from Bevy 0.20 `bevy_picking/src/pointer.rs`.
//
// A pointer is an entity with a `PointerId`; it requires `PointerLocation`,
// `PointerPressState` and `PointerInteraction`, and its hooks keep
// `PointerMap` up to date. Input plugins write `PointerInput` messages that
// move and press pointers.

// PointerKind says what drives a pointer (the variants of Bevy's `PointerId`).
pub enum PointerKind {
	mouse
	touch
	custom
}

// PointerId identifies a pointer (Bevy's `PointerId` enum): the mouse, a
// touch by finger id, or a custom pointer. Bevy's custom pointers carry a
// UUID; here `id` is any `u64` the caller chooses.
pub struct PointerId {
pub:
	kind PointerKind
	id   u64
}

// pointer_mouse is the mouse pointer (`PointerId::Mouse`).
pub const pointer_mouse = PointerId{}

// pointer_touch returns the pointer of touch `id` (`PointerId::Touch`).
pub fn pointer_touch(id u64) PointerId {
	return PointerId{
		kind: .touch
		id:   id
	}
}

// pointer_custom returns custom pointer `id` (`PointerId::Custom`).
pub fn pointer_custom(id u64) PointerId {
	return PointerId{
		kind: .custom
		id:   id
	}
}

// is_touch reports a touch pointer.
pub fn (p PointerId) is_touch() bool {
	return p.kind == .touch
}

// is_mouse reports the mouse pointer.
pub fn (p PointerId) is_mouse() bool {
	return p.kind == .mouse
}

// is_custom reports a custom pointer.
pub fn (p PointerId) is_custom() bool {
	return p.kind == .custom
}

// get_touch_id returns the finger id of a touch pointer.
pub fn (p PointerId) get_touch_id() ?u64 {
	if p.kind == .touch {
		return p.id
	}
	return none
}

// key is the pointer as a map key (V maps take strings, not structs).
pub fn (p PointerId) key() string {
	return match p.kind {
		.mouse { 'm' }
		.touch { 't${p.id}' }
		.custom { 'c${p.id}' }
	}
}

// str prints like Bevy's `Debug`.
pub fn (p PointerId) str() string {
	return match p.kind {
		.mouse { 'Mouse' }
		.touch { 'Touch(${p.id})' }
		.custom { 'Custom(${p.id})' }
	}
}

// required returns the components a pointer requires.
pub fn (p PointerId) required() []ecs.Required {
	return [ecs.require(PointerLocation{}), ecs.require(PointerPressState{}),
		ecs.require(PointerInteraction{})]
}

// on_insert records the pointer in `PointerMap`.
pub fn (p &PointerId) on_insert(mut dw ecs.DeferredWorld, ctx ecs.HookContext) {
	id := *(dw.get[PointerId](ctx.entity) or { return })
	if !dw.contains_resource[PointerMap]() {
		return
	}
	mut m := dw.resource_mut[PointerMap]()
	m.get_mut().inner[id.key()] = ctx.entity
}

// on_remove forgets the pointer in `PointerMap`.
pub fn (p &PointerId) on_remove(mut dw ecs.DeferredWorld, ctx ecs.HookContext) {
	id := *(dw.get[PointerId](ctx.entity) or { return })
	if !dw.contains_resource[PointerMap]() {
		return
	}
	mut m := dw.resource_mut[PointerMap]()
	m.get_mut().inner.delete(id.key())
}

// EntityHit is an entity and where it was hit (Bevy's `(Entity, HitData)`).
pub struct EntityHit {
pub:
	entity ecs.Entity
	hit    HitData
}

// PointerInteraction holds the entities a pointer hovers, nearest first
// (Bevy's `PointerInteraction`).
pub struct PointerInteraction {
pub mut:
	sorted_entities []EntityHit
}

// get_nearest_hit returns the nearest hovered entity.
pub fn (p &PointerInteraction) get_nearest_hit() ?EntityHit {
	if p.sorted_entities.len == 0 {
		return none
	}
	return p.sorted_entities[0]
}

// PointerMap finds a pointer's entity by its id (Bevy's `PointerMap`).
pub struct PointerMap {
pub mut:
	inner map[string]ecs.Entity
}

// get_entity returns the entity of pointer `id`.
pub fn (m &PointerMap) get_entity(id PointerId) ?ecs.Entity {
	return m.inner[id.key()] or { return none }
}

// PointerPressState is which buttons a pointer holds (Bevy's
// `PointerPressState`).
pub struct PointerPressState {
pub mut:
	primary   bool
	secondary bool
	middle    bool
}

// is_primary_pressed reports the primary button held.
pub fn (s &PointerPressState) is_primary_pressed() bool {
	return s.primary
}

// is_secondary_pressed reports the secondary button held.
pub fn (s &PointerPressState) is_secondary_pressed() bool {
	return s.secondary
}

// is_middle_pressed reports the middle button held.
pub fn (s &PointerPressState) is_middle_pressed() bool {
	return s.middle
}

// is_any_pressed reports any button held.
pub fn (s &PointerPressState) is_any_pressed() bool {
	return s.primary || s.middle || s.secondary
}

// PressDirection is a press or a release (Bevy's `PressDirection`).
pub enum PressDirection {
	pressed
	released
}

// PointerButton is a pointer's button (Bevy's `PointerButton`).
pub enum PointerButton {
	primary
	secondary
	middle
}

// pointer_buttons lists the buttons in Bevy's `PointerButton::iter` order.
pub const pointer_buttons = [PointerButton.primary, .secondary, .middle]

// str gives Bevy's name.
pub fn (b PointerButton) str() string {
	return match b {
		.primary { 'Primary' }
		.secondary { 'Secondary' }
		.middle { 'Middle' }
	}
}

// NormalizedRenderTarget is a render target with the primary window resolved
// (Bevy's `NormalizedRenderTarget`): a window entity, or an image asset.
pub struct NormalizedRenderTarget {
pub:
	kind   camera.RenderTargetKind
	window ecs.Entity
	image  string // the image asset's id, for comparing image targets
}

// normalize_render_target resolves `t` against the primary window (Bevy's
// `RenderTarget::normalize`); none for a window target without a window.
pub fn normalize_render_target(t &camera.RenderTarget, primary ?ecs.Entity) ?NormalizedRenderTarget {
	return match t.kind {
		.window {
			e := t.window or { primary? }
			NormalizedRenderTarget{
				kind:   .window
				window: e
			}
		}
		.image {
			NormalizedRenderTarget{
				kind:  .image
				image: '${t.image.id.index}/${t.image.id.uuid}'
			}
		}
		.none {
			NormalizedRenderTarget{
				kind: .none
			}
		}
	}
}

// window_target returns the target of window entity `e`.
pub fn window_target(e ecs.Entity) NormalizedRenderTarget {
	return NormalizedRenderTarget{
		kind:   .window
		window: e
	}
}

// == compares two targets.
pub fn (a NormalizedRenderTarget) == (b NormalizedRenderTarget) bool {
	return a.kind == b.kind && match a.kind {
		.window { a.window == b.window }
		.image { a.image == b.image }
		.none { true }
	}
}

// PointerLocation is where a pointer is, if anywhere (Bevy's
// `PointerLocation`).
pub struct PointerLocation {
pub mut:
	location ?Location
}

// pointer_location returns a location component at `l`.
pub fn pointer_location(l Location) PointerLocation {
	return PointerLocation{
		location: l
	}
}

// Location is a position on a render target, in logical pixels (Bevy's
// `Location`).
pub struct Location {
pub:
	target   NormalizedRenderTarget
	position math.Vec2
}

// is_in_viewport reports whether the location is on `cam`'s target and
// inside its viewport.
pub fn (l &Location) is_in_viewport(cam &camera.Camera, target &camera.RenderTarget, primary ?ecs.Entity) bool {
	t := normalize_render_target(target, primary) or { return false }
	if t != l.target {
		return false
	}
	r := cam.logical_viewport_rect() or { return false }
	return r.contains(l.position)
}

// PointerActionPress presses a button (Bevy's `PointerAction::Press`).
pub struct PointerActionPress {
pub:
	button PointerButton
}

// PointerActionRelease releases a button (`PointerAction::Release`).
pub struct PointerActionRelease {
pub:
	button PointerButton
}

// PointerActionMove moves the pointer (`PointerAction::Move`).
pub struct PointerActionMove {
pub:
	delta math.Vec2
}

// PointerActionScroll scrolls (`PointerAction::Scroll`).
pub struct PointerActionScroll {
pub:
	unit  input.MouseScrollUnit
	x     f32
	y     f32
	phase input.TouchPhase
}

// PointerActionCancel cancels the pointer (`PointerAction::Cancel`).
pub struct PointerActionCancel {}

// PointerAction is what a pointer did (Bevy's `PointerAction` enum).
pub type PointerAction = PointerActionCancel
	| PointerActionMove
	| PointerActionPress
	| PointerActionRelease
	| PointerActionScroll

// PointerInput is one pointer action at a location (Bevy's `PointerInput`
// message).
pub struct PointerInput {
pub:
	pointer_id PointerId
	location   Location
	action     PointerAction
}

// button_just_pressed reports a press of `b`.
pub fn (p &PointerInput) button_just_pressed(b PointerButton) bool {
	a := p.action
	return a is PointerActionPress && a.button == b
}

// button_just_released reports a release of `b`.
pub fn (p &PointerInput) button_just_released(b PointerButton) bool {
	a := p.action
	return a is PointerActionRelease && a.button == b
}

// PointerInputReceive applies `PointerInput` messages to the pointers'
// press state and location (Bevy's `PointerInput::receive`).
pub struct PointerInputReceive {
mut:
	world  ecs.WorldAccess
	cursor ecs.MessageCursor
}

fn (mut s PointerInputReceive) run() ! {
	mut w := s.world.get_mut()
	events := read_messages[PointerInput](w, mut s.cursor)
	if events.len == 0 {
		return
	}
	id_cid := w.component_id[PointerId]() or { return }
	for ev in events {
		for e in w.entities_with_id(id_cid) {
			pid := *(w.get[PointerId](e) or { continue })
			if pid != ev.pointer_id {
				continue
			}
			mut down := false
			mut button := ?PointerButton(none)
			action := ev.action
			if action is PointerActionPress {
				down = true
				button = action.button
			} else if action is PointerActionRelease {
				button = action.button
			}
			if b := button {
				mut m := w.get_mut[PointerPressState](e) or { continue }
				mut st := m.get_mut()
				match b {
					.primary { st.primary = down }
					.secondary { st.secondary = down }
					.middle { st.middle = down }
				}
				continue
			}
			match ev.action {
				PointerActionMove {
					mut m := w.get_mut[PointerLocation](e) or { continue }
					m.get_mut().location = ev.location
				}
				else {}
			}
		}
	}
}

// read_messages reads the messages `cursor` has not seen, for exclusive
// systems (a `WorldAccess` system takes no other params).
fn read_messages[M](w &ecs.World, mut cursor ecs.MessageCursor) []M {
	m := w.get_resource[ecs.Messages[M]]() or { return []M{} }
	return cursor.read[M](m)
}
