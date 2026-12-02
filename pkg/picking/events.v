module picking

import time
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.math
import volery.pkg.platform
import volery.pkg.window

// Pointer is the pointer part of every pointer event (Bevy's `Pointer`):
// which pointer, and where. `propagate` false stops the event at its target
// (Bevy sends `PointerLeave` that way).
pub struct Pointer {
pub:
	id        PointerId
	target    NormalizedRenderTarget
	position  math.Vec2
	propagate bool = true
}

// new_pointer returns the pointer part for pointer `id` at `l`.
pub fn new_pointer(id PointerId, l Location) Pointer {
	return Pointer{
		id:       id
		target:   l.target
		position: l.position
	}
}

fn (p Pointer) without_propagate() Pointer {
	return Pointer{
		...p
		propagate: false
	}
}

// location returns where the pointer is.
pub fn (p Pointer) location() Location {
	return Location{
		target:   p.target
		position: p.position
	}
}

// pointer_traverse is Bevy's `PointerTraversal`: up `ChildOf`, and from a root
// that is not a window to the window the pointer is on.
fn pointer_traverse(w &ecs.World, current ecs.Entity, p Pointer) ?ecs.Entity {
	if !p.propagate {
		return none
	}
	if parent := w.parent(current) {
		return parent
	}
	if p.target.kind == .window && w.get[window.Window](current) == none {
		return p.target.window
	}
	return none
}

// to_lines converts a pixel scroll to lines (Bevy's `PointerScroll::to_lines`).
pub fn (s PointerScroll) to_lines(pixels_per_line f32) PointerScroll {
	if s.unit != .pixel {
		return s
	}
	return PointerScroll{
		...s
		unit: .line
		x:    s.x / pixels_per_line
		y:    s.y / pixels_per_line
	}
}

// to_pixels converts a line scroll to pixels (`PointerScroll::to_pixels`).
pub fn (s PointerScroll) to_pixels(pixels_per_line f32) PointerScroll {
	if s.unit != .line {
		return s
	}
	return PointerScroll{
		...s
		unit: .pixel
		x:    s.x * pixels_per_line
		y:    s.y * pixels_per_line
	}
}

// DragEntry is where a drag started and last was (Bevy's `DragEntry`).
pub struct DragEntry {
pub mut:
	start_pos  math.Vec2
	latest_pos math.Vec2
}

// PressEntry is a press waiting for its release.
pub struct PressEntry {
pub:
	location Location
	instant  platform.Instant
	hit      HitData
}

// ClickEntry is the last click on an entity and the repeat count.
pub struct ClickEntry {
pub:
	instant platform.Instant
	count   u8
}

// PointerButtonState is one button's presses, clicks and drags, keyed by
// entity bits (Bevy's `PointerButtonState`).
pub struct PointerButtonState {
pub mut:
	pressing      map[u64]PressEntry
	clicking      map[u64]ClickEntry
	dragging      map[u64]DragEntry
	dragging_over map[u64]HitData
}

// clear forgets presses and drags (clicks are kept for repeat counts).
pub fn (mut s PointerButtonState) clear() {
	s.pressing.clear()
	s.dragging.clear()
	s.dragging_over.clear()
}

// PointerState is the button state of every pointer, and the cached
// ancestors of hovered entities (Bevy's `PointerState`).
pub struct PointerState {
pub mut:
	pointer_buttons          map[string]PointerButtonState
	hovered_entity_ancestors map[u64]map[u64]bool
}

fn button_key(p PointerId, b PointerButton) string {
	return '${p.key()}/${int(b)}'
}

// get returns the state of `pointer`'s `button`, if any.
pub fn (s &PointerState) get(pointer PointerId, button PointerButton) ?&PointerButtonState {
	k := button_key(pointer, button)
	if k in s.pointer_buttons {
		return unsafe { &s.pointer_buttons[k] }
	}
	return none
}

// get_mut returns the state of `pointer`'s `button`, creating it.
pub fn (mut s PointerState) get_mut(pointer PointerId, button PointerButton) &PointerButtonState {
	k := button_key(pointer, button)
	if k !in s.pointer_buttons {
		s.pointer_buttons[k] = PointerButtonState{}
	}
	return unsafe { &s.pointer_buttons[k] }
}

// get_ancestors returns the cached ancestors of a hovered entity.
pub fn (s &PointerState) get_ancestors(e ecs.Entity) ?map[u64]bool {
	return s.hovered_entity_ancestors[e.to_bits()] or { return none }
}

// clear forgets `pointer`'s presses and drags on every button.
pub fn (mut s PointerState) clear(pointer PointerId) {
	for b in pointer_buttons {
		k := button_key(pointer, b)
		if k in s.pointer_buttons {
			unsafe {
				s.pointer_buttons[k].clear()
			}
		}
	}
}

fn ancestors_union(cache map[u64]map[u64]bool, entities map[u64]bool) map[u64]bool {
	mut out := map[u64]bool{}
	for e, _ in entities {
		if set := cache[e] {
			for a, _ in set {
				out[a] = true
			}
		}
	}
	return out
}

fn ancestor_set(w &ecs.World, e ecs.Entity) map[u64]bool {
	mut out := map[u64]bool{}
	for a in w.ancestors(e) {
		out[a.to_bits()] = true
	}
	return out
}

// emit triggers `ev` (deferred, as Bevy's `commands.trigger`) and writes it as
// a message.
fn emit[E](mut w ecs.World, mut c ecs.Commands, ev E) {
	c.trigger(ev)
	w.write_message(ev)
}

// PointerEvents turns hover changes and pointer input into pointer events
// (Bevy's `pointer_events`).
pub struct PointerEvents {
mut:
	world  ecs.WorldAccess
	cursor ecs.MessageCursor
}

fn (mut s PointerEvents) run() ! {
	mut w := s.world.get_mut()
	pointer_events(mut w, mut s.cursor, platform.instant_now())
}

// pointer_events is the body of `PointerEvents`, with the clock passed in for
// tests.
pub fn pointer_events(mut w ecs.World, mut cursor ecs.MessageCursor, now platform.Instant) {
	settings := w.get_resource[PickingSettings]() or { return }
	if !settings.is_enabled || !settings.is_hover_enabled {
		return
	}
	multi_click := settings.multi_click_interval
	inputs := read_messages[PointerInput](w, mut cursor)
	hover := w.get_resource[HoverMap]() or { return }
	prev_r := w.get_resource[PreviousHoverMap]() or { return }
	prev := &prev_r.HoverMap
	pointer_map := (w.get_resource[PointerMap]() or { return }).inner.clone()
	mut state_r := w.resource_mut[PointerState]()
	mut state := state_r.get_mut()
	mut c := w.commands()
	// Rebuild the ancestor cache for this frame's hovered entities.
	mut ancestors := map[u64]map[u64]bool{}
	for _, ph in hover.map {
		for k, _ in ph.hits {
			if k in ancestors {
				continue
			}
			if old := state.hovered_entity_ancestors[k] {
				ancestors[k] = old.clone()
			} else {
				ancestors[k] = ancestor_set(w, ecs.Entity.from_bits(k))
			}
		}
	}
	mut sent_leave := map[string]bool{}
	mut sent_enter := map[string]bool{}
	// Out and Leave: hovered last frame, not now.
	for _, ph in prev.map {
		pointer_id := ph.pointer
		for k, hit in ph.hits {
			if hover.contains(pointer_id, ecs.Entity.from_bits(k)) {
				continue
			}
			e := ecs.Entity.from_bits(k)
			location := location_of(w, pointer_map, pointer_id) or { continue }
			pointer := new_pointer(pointer_id, location)
			emit(mut w, mut c, PointerOut{
				entity:  e
				pointer: pointer
				hit:     hit
			})
			mut leave := if a := state.hovered_entity_ancestors[k] {
				a.clone()
			} else {
				ancestor_set(w, e)
			}
			leave[k] = true
			for lk in leave.keys() {
				if '${pointer_id.key()}/${lk}' in sent_leave {
					leave.delete(lk)
				}
			}
			if leave.len > 0 {
				new_hovered := hover.hovered_set(pointer_id)
				new_anc := ancestors_union(ancestors, new_hovered)
				for lk in leave.keys() {
					if lk in new_hovered || lk in new_anc {
						leave.delete(lk)
					}
				}
				for lk, _ in leave {
					le := ecs.Entity.from_bits(lk)
					emit(mut w, mut c, PointerLeave{
						entity:        le
						pointer:       pointer.without_propagate()
						hit:           hit
						was_in_bounds: prev.contains(pointer_id, le)
					})
					sent_leave['${pointer_id.key()}/${lk}'] = true
				}
			}
			for b in pointer_buttons {
				mut st := state.get_mut(pointer_id, b)
				st.dragging_over.delete(k)
				for dk, _ in st.dragging {
					emit(mut w, mut c, PointerDragLeave{
						entity:  e
						pointer: pointer
						button:  b
						dragged: ecs.Entity.from_bits(dk)
						hit:     hit
					})
				}
			}
		}
	}
	// Over and Enter: hovered now; drag enter for new drag targets.
	for _, ph in hover.map {
		pointer_id := ph.pointer
		for k, hit in ph.hits {
			e := ecs.Entity.from_bits(k)
			location := location_of(w, pointer_map, pointer_id) or { continue }
			pointer := new_pointer(pointer_id, location)
			for b in pointer_buttons {
				mut st := state.get_mut(pointer_id, b)
				if st.dragging.len > 0 && k !in st.dragging_over {
					st.dragging_over[k] = hit
					for dk, _ in st.dragging {
						emit(mut w, mut c, PointerDragEnter{
							entity:  e
							pointer: pointer
							button:  b
							dragged: ecs.Entity.from_bits(dk)
							hit:     hit
						})
					}
				}
			}
			if prev.contains(pointer_id, e) {
				continue
			}
			mut enter := (ancestors[k] or { ancestor_set(w, e) }).clone()
			enter[k] = true
			for ek in enter.keys() {
				if '${pointer_id.key()}/${ek}' in sent_enter {
					enter.delete(ek)
				}
			}
			if enter.len > 0 {
				prev_hovered := prev.hovered_set(pointer_id)
				prev_anc := ancestors_union(state.hovered_entity_ancestors, prev_hovered)
				for ek in enter.keys() {
					if ek in prev_hovered || ek in prev_anc {
						enter.delete(ek)
					}
				}
				for ek, _ in enter {
					ee := ecs.Entity.from_bits(ek)
					emit(mut w, mut c, PointerEnter{
						entity:       ee
						pointer:      pointer
						hit:          hit
						is_in_bounds: hover.contains(pointer_id, ee)
					})
					sent_enter['${pointer_id.key()}/${ek}'] = true
				}
			}
			emit(mut w, mut c, PointerOver{
				entity:  e
				pointer: pointer
				hit:     hit
			})
		}
	}
	state.hovered_entity_ancestors = ancestors.move()
	// Input: presses, releases, moves, scrolls and cancels.
	for ev in inputs {
		pointer_id := ev.pointer_id
		location := ev.location
		pointer := new_pointer(pointer_id, location)
		match ev.action {
			PointerActionPress {
				button := ev.action.button
				mut st := state.get_mut(pointer_id, button)
				expire_clicks(mut st, now, multi_click)
				for eh in hover.entity_hits(pointer_id) {
					k := eh.entity.to_bits()
					count := if ce := st.clicking[k] { sat_inc(ce.count) } else { u8(1) }
					st.clicking[k] = ClickEntry{now, count}
					emit(mut w, mut c, PointerPress{
						entity:  eh.entity
						pointer: pointer
						button:  button
						hit:     eh.hit
						count:   count
					})
					st.pressing[k] = PressEntry{location, now, eh.hit}
				}
			}
			PointerActionRelease {
				button := ev.action.button
				mut st := state.get_mut(pointer_id, button)
				expire_clicks(mut st, now, multi_click)
				for eh in prev.entity_hits(pointer_id) {
					k := eh.entity.to_bits()
					if pe := st.pressing[k] {
						count := if ce := st.clicking[k] { ce.count } else { u8(1) }
						st.clicking[k] = ClickEntry{now, count}
						emit(mut w, mut c, PointerClick{
							entity:   eh.entity
							pointer:  pointer
							button:   button
							hit:      eh.hit
							duration: now.duration_since(pe.instant)
							count:    count
						})
					}
					emit(mut w, mut c, PointerRelease{
						entity:  eh.entity
						pointer: pointer
						button:  button
						hit:     eh.hit
					})
				}
				for dk, drag in st.dragging {
					for ok, ohit in st.dragging_over {
						emit(mut w, mut c, PointerDragDrop{
							entity:  ecs.Entity.from_bits(ok)
							pointer: pointer
							button:  button
							dropped: ecs.Entity.from_bits(dk)
							hit:     ohit
						})
					}
					emit(mut w, mut c, PointerDragEnd{
						entity:   ecs.Entity.from_bits(dk)
						pointer:  pointer
						button:   button
						distance: drag.latest_pos - drag.start_pos
					})
					for ok, ohit in st.dragging_over {
						emit(mut w, mut c, PointerDragLeave{
							entity:  ecs.Entity.from_bits(ok)
							pointer: pointer
							button:  button
							dragged: ecs.Entity.from_bits(dk)
							hit:     ohit
						})
					}
				}
				st.clear()
			}
			PointerActionMove {
				delta := ev.action.delta
				if delta == math.Vec2{} {
					continue
				}
				hovered := hover.entity_hits(pointer_id)
				for b in pointer_buttons {
					mut st := state.get_mut(pointer_id, b)
					for pk, press in st.pressing {
						if pk in st.dragging {
							continue
						}
						st.dragging[pk] = DragEntry{press.location.position, press.location.position}
						emit(mut w, mut c, PointerDragStart{
							entity:  ecs.Entity.from_bits(pk)
							pointer: pointer
							button:  b
							hit:     press.hit
						})
						for eh in hovered {
							if eh.entity.to_bits() == pk {
								continue
							}
							st.dragging_over[eh.entity.to_bits()] = eh.hit
							emit(mut w, mut c, PointerDragEnter{
								entity:  eh.entity
								pointer: pointer
								button:  b
								dragged: ecs.Entity.from_bits(pk)
								hit:     eh.hit
							})
						}
					}
					for dk in st.dragging.keys() {
						mut drag := st.dragging[dk] or { continue }
						d := location.position - drag.latest_pos
						if d == math.Vec2{} {
							continue
						}
						emit(mut w, mut c, PointerDrag{
							entity:   ecs.Entity.from_bits(dk)
							pointer:  pointer
							button:   b
							distance: location.position - drag.start_pos
							delta:    d
						})
						drag.latest_pos = location.position
						st.dragging[dk] = drag
						for eh in hovered {
							if eh.entity.to_bits() == dk {
								continue
							}
							emit(mut w, mut c, PointerDragOver{
								entity:  eh.entity
								pointer: pointer
								button:  b
								dragged: ecs.Entity.from_bits(dk)
								hit:     eh.hit
							})
						}
					}
				}
				for eh in hovered {
					emit(mut w, mut c, PointerMove{
						entity:  eh.entity
						pointer: pointer
						hit:     eh.hit
						delta:   delta
					})
				}
			}
			PointerActionScroll {
				a := ev.action
				for eh in hover.entity_hits(pointer_id) {
					emit(mut w, mut c, PointerScroll{
						entity:  eh.entity
						pointer: pointer
						unit:    a.unit
						x:       a.x
						y:       a.y
						hit:     eh.hit
						phase:   a.phase
					})
				}
			}
			PointerActionCancel {
				for eh in hover.entity_hits(pointer_id) {
					emit(mut w, mut c, PointerCancel{
						entity:  eh.entity
						pointer: pointer
						hit:     eh.hit
					})
				}
				state.clear(pointer_id)
			}
		}
	}
	w.flush_commands()
}

fn location_of(w &ecs.World, pointer_map map[string]ecs.Entity, id PointerId) ?Location {
	pe := pointer_map[id.key()] or { return none }
	pl := w.get[PointerLocation](pe) or { return none }
	return pl.location
}

fn expire_clicks(mut st PointerButtonState, now platform.Instant, interval time.Duration) {
	for k in st.clicking.keys() {
		ce := st.clicking[k] or { continue }
		if now.duration_since(ce.instant) > interval {
			st.clicking.delete(k)
		}
	}
}

fn sat_inc(n u8) u8 {
	return if n == 255 { n } else { n + 1 }
}

// scroll_pixels_per_line is Bevy's default `MouseScrollPixelsPerLine`.
pub const scroll_pixels_per_line = input.scroll_unit_conversion_factor
