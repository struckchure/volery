module picking

import time
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.platform
import volery.pkg.window

// Ports of Bevy 0.20's `hover.rs` tests, plus hover map building.

fn make_hit(cam ecs.Entity) HitData {
	return hit_data(cam, 0, none, none)
}

fn picking_world() ecs.World {
	mut w := ecs.World.new()
	w.init_resource[PickingSettings]()
	w.init_resource[PointerMap]()
	w.init_resource[HoverMap]()
	w.init_resource[PreviousHoverMap]()
	w.init_resource[PointerCaptureMap]()
	w.init_resource[PointerState]()
	w.add_message[PointerInput]()
	w.add_message[PointerHits]()
	add_world_event_messages(mut w)
	return w
}

fn add_world_event_messages(mut w ecs.World) {
	w.add_message[PointerCancel]()
	w.add_message[PointerClick]()
	w.add_message[PointerPress]()
	w.add_message[PointerDragDrop]()
	w.add_message[PointerDragEnd]()
	w.add_message[PointerDragEnter]()
	w.add_message[PointerDrag]()
	w.add_message[PointerDragLeave]()
	w.add_message[PointerDragOver]()
	w.add_message[PointerDragStart]()
	w.add_message[PointerMove]()
	w.add_message[PointerOut]()
	w.add_message[PointerOver]()
	w.add_message[PointerLeave]()
	w.add_message[PointerEnter]()
	w.add_message[PointerRelease]()
	w.add_message[PointerScroll]()
}

fn test_pointer_hooks_keep_the_pointer_map() {
	mut w := picking_world()
	e := w.spawn(pointer_touch(7))
	assert w.get[PointerLocation](e) != none, 'PointerId requires PointerLocation'
	assert w.get[PointerPressState](e) != none
	assert w.get[PointerInteraction](e) != none
	pm := w.get_resource[PointerMap]() or { panic('no map') }
	assert pm.get_entity(pointer_touch(7)) or { panic('missing') } == e
	w.despawn(e)
	pm2 := w.get_resource[PointerMap]() or { panic('no map') }
	assert pm2.get_entity(pointer_touch(7)) == none
}

fn test_update_is_hovered_memoized() {
	mut w := picking_world()
	cam := w.spawn(Pickable{})
	child := w.spawn(Pickable{})
	parent := w.spawn(Hovered{false})
	w.entity(parent).add_child(child)
	mut hm := w.resource_mut[HoverMap]()
	hm.get_mut().insert(pointer_mouse, [EntityHit{child, make_hit(cam)}])
	w.run_system_once(UpdateIsHovered{}) or { panic(err) }
	assert (w.get[Hovered](parent) or { panic('none') }).get()
	w.run_system_once(UpdateIsHovered{}) or { panic(err) }
	assert (w.get[Hovered](parent) or { panic('none') }).get()
	mut hm2 := w.resource_mut[HoverMap]()
	hm2.get_mut().map.clear()
	w.run_system_once(UpdateIsHovered{}) or { panic(err) }
	assert !(w.get[Hovered](parent) or { panic('none') }).get()
}

fn test_update_is_hovered_direct_self_and_child() {
	mut w := picking_world()
	cam := w.spawn(Pickable{})
	child := w.spawn(DirectlyHovered{false})
	parent := w.spawn(DirectlyHovered{false})
	w.entity(parent).add_child(child)
	mut hm := w.resource_mut[HoverMap]()
	hm.get_mut().insert(pointer_mouse, [EntityHit{child, make_hit(cam)}])
	w.run_system_once(UpdateIsDirectlyHovered{}) or { panic(err) }
	assert (w.get[DirectlyHovered](child) or { panic('none') }).get()
	assert !(w.get[DirectlyHovered](parent) or { panic('none') }).get(), 'only the entity itself'
}

fn test_capture_overrides_hover_map() {
	cam := ecs.Entity.from_bits(1)
	a := ecs.Entity.from_bits(2)
	b := ecs.Entity.from_bits(3)
	mut hm := HoverMap{}
	hm.insert(pointer_mouse, [EntityHit{a, make_hit(cam)}])
	mut cm := PointerCaptureMap{}
	cm.capture(pointer_mouse, b, make_hit(cam))
	apply_pointer_captures(&cm, mut hm)
	h := hm.get(pointer_mouse) or { panic('none') }
	assert !hm.contains(pointer_mouse, a), 'original hover should be evicted'
	assert hm.contains(pointer_mouse, b), 'captured entity should be sole entry'
	assert h.hits.len == 1
}

fn test_capture_does_not_affect_uncaptured_pointers() {
	cam := ecs.Entity.from_bits(1)
	a := ecs.Entity.from_bits(2)
	b := ecs.Entity.from_bits(3)
	touch := pointer_touch(0)
	mut hm := HoverMap{}
	hm.insert(pointer_mouse, [EntityHit{a, make_hit(cam)}])
	hm.insert(touch, [EntityHit{b, make_hit(cam)}])
	mut cm := PointerCaptureMap{}
	cm.capture(touch, a, make_hit(cam))
	apply_pointer_captures(&cm, mut hm)
	assert hm.contains(pointer_mouse, a)
	assert (hm.get(pointer_mouse) or { panic('none') }).hits.len == 1
	assert hm.contains(touch, a)
	assert !hm.contains(touch, b)
	assert (hm.get(touch) or { panic('none') }).hits.len == 1
}

fn test_capture_creates_entry_for_pointer_absent_from_hover_map() {
	cam := ecs.Entity.from_bits(1)
	e := ecs.Entity.from_bits(2)
	mut hm := HoverMap{}
	mut cm := PointerCaptureMap{}
	cm.capture(pointer_mouse, e, make_hit(cam))
	apply_pointer_captures(&cm, mut hm)
	assert hm.contains(pointer_mouse, e)
	assert (hm.get(pointer_mouse) or { panic('none') }).hits.len == 1
}

fn test_pointer_capture_map_api() {
	cam := ecs.Entity.from_bits(1)
	e := ecs.Entity.from_bits(2)
	mut m := PointerCaptureMap{}
	assert !m.is_captured(pointer_mouse)
	assert m.get(pointer_mouse) == none
	m.capture(pointer_mouse, e, make_hit(cam))
	assert m.is_captured(pointer_mouse)
	assert (m.get(pointer_mouse) or { panic('none') }).entity == e
	released := m.release(pointer_mouse) or { panic('none') }
	assert released.entity == e
	assert !m.is_captured(pointer_mouse)
	assert m.get(pointer_mouse) == none
	assert m.release(pointer_mouse) == none, 'double release is a no-op'
}

fn input_at(id PointerId, action PointerAction) PointerInput {
	return PointerInput{
		pointer_id: id
		location:   Location{
			target: NormalizedRenderTarget{
				kind:  .image
				image: 'texture-view-5'
			}
		}
		action:     action
	}
}

fn test_release_and_cancel_release_capture() {
	cam := ecs.Entity.from_bits(1)
	e := ecs.Entity.from_bits(2)
	mut m := PointerCaptureMap{}
	m.capture(pointer_mouse, e, make_hit(cam))
	release_captures_on_release_or_cancel([
		input_at(pointer_mouse, PointerActionRelease{.primary}),
	], mut m)
	assert !m.is_captured(pointer_mouse)
	m.capture(pointer_mouse, e, make_hit(cam))
	release_captures_on_release_or_cancel([input_at(pointer_mouse, PointerActionCancel{})], mut
		m)
	assert !m.is_captured(pointer_mouse)
}

fn test_generate_hovermap_cleans_up_capture_for_removed_pointer() {
	mut w := picking_world()
	pe := w.spawn(pointer_touch(3))
	target := w.spawn(Pickable{})
	mut cm := w.resource_mut[PointerCaptureMap]()
	cm.get_mut().capture(pointer_touch(3), target, make_hit(target))
	w.despawn(pe)
	w.run_system_once(GenerateHoverMap{}) or { panic(err) }
	c := w.get_resource[PointerCaptureMap]() or { panic('none') }
	assert !c.is_captured(pointer_touch(3))
}

fn hits(entities []ecs.Entity, depths []f32) []EntityHit {
	mut out := []EntityHit{}
	for i, e in entities {
		out << EntityHit{e, hit_data(e, depths[i], none, none)}
	}
	return out
}

fn test_hover_map_layers_depth_and_blocking() {
	mut w := picking_world()
	w.spawn(pointer_mouse)
	far := w.spawn(Pickable{})
	near := w.spawn(Pickable{
		should_block_lower: false
	})
	ghost := w.spawn(pickable_ignore)
	top := w.spawn(Pickable{
		should_block_lower: false
	})
	// Two layers: order 0 has far and near; order 1 (on top) has ghost and top.
	w.write_message(PointerHits{pointer_mouse, hits([far, near], [f32(5), 1]), 0})
	w.write_message(PointerHits{pointer_mouse, hits([top, ghost], [f32(3), 2]), 1})
	w.run_system_once(GenerateHoverMap{}) or { panic(err) }
	hm := w.get_resource[HoverMap]() or { panic('none') }
	// ghost neither hovers nor blocks; top hovers and lets through; near
	// lets through; far is an ordinary blocker.
	assert (hm.get(pointer_mouse) or { panic('none') }).entities() == [top, near, far]
	assert !hm.contains(pointer_mouse, ghost)
}

fn test_hover_map_entity_without_pickable_blocks() {
	mut w := picking_world()
	w.spawn(pointer_mouse)
	front := w.spawn(PointerLocation{})
	back := w.spawn(Pickable{})
	w.write_message(PointerHits{pointer_mouse, hits([back, front], [f32(2), 1]), 0})
	w.run_system_once(GenerateHoverMap{}) or { panic(err) }
	hm := w.get_resource[HoverMap]() or { panic('none') }
	assert (hm.get(pointer_mouse) or { panic('none') }).entities() == [front]
}

fn test_update_interactions_press_wins() {
	mut w := picking_world()
	mouse := w.spawn(pointer_mouse)
	touch := w.spawn(pointer_touch(1))
	e := w.spawn(Pickable{})
	mut ps := w.get_mut[PointerPressState](touch) or { panic('none') }
	ps.get_mut().primary = true
	mut hm := w.resource_mut[HoverMap]()
	hm.get_mut().insert(pointer_mouse, hits([e], [f32(1)]))
	hm.get_mut().insert(pointer_touch(1), hits([e], [f32(1)]))
	w.run_system_once(UpdateInteractions{}) or { panic(err) }
	assert *(w.get[PickingInteraction](e) or { panic('none') }) == .pressed
	pi := w.get[PointerInteraction](mouse) or { panic('none') }
	assert (pi.get_nearest_hit() or { panic('none') }).entity == e
	// Hovered last frame and not now: back to none.
	mut prev := w.resource_mut[PreviousHoverMap]()
	prev.get_mut().map = (w.get_resource[HoverMap]() or { panic('none') }).map.clone()
	mut hm2 := w.resource_mut[HoverMap]()
	hm2.get_mut().map.clear()
	w.run_system_once(UpdateInteractions{}) or { panic(err) }
	assert *(w.get[PickingInteraction](e) or { panic('none') }) == .none
}

// Pointer event tests: Bevy 0.20's `enter_leave_events`, and event order for
// clicks and drags.

struct EventLog {
mut:
	items  []string
	counts map[string]int
}

fn count_key(e ecs.Entity, b bool) string {
	return '${e.to_bits()}/${b}'
}

struct ObserveEnter {
mut:
	ev  ecs.On[PointerEnter]
	log ecs.ResMut[EventLog]
}

fn (mut o ObserveEnter) run() ! {
	k := count_key(o.ev.event().entity, o.ev.event().is_in_bounds)
	o.log.get_mut().counts['enter ${k}']++
}

struct ObserveLeave {
mut:
	ev  ecs.On[PointerLeave]
	log ecs.ResMut[EventLog]
}

fn (mut o ObserveLeave) run() ! {
	k := count_key(o.ev.event().entity, o.ev.event().was_in_bounds)
	o.log.get_mut().counts['leave ${k}']++
}

fn stub_location() Location {
	return Location{
		target:   NormalizedRenderTarget{
			kind:  .image
			image: 'texture-view-5'
		}
		position: math.vec2(3, 4)
	}
}

fn event_world() ecs.World {
	mut w := picking_world()
	w.init_resource[EventLog]()
	w.spawn(PointerSpawn{pointer_mouse, pointer_location(stub_location())})
	return w
}

// set_hovered moves the hover map to the previous one and hovers `entities`
// (Bevy's `update_hover_map_with_hovered_entities`).
fn set_hovered(mut w ecs.World, cam ecs.Entity, entities []ecs.Entity) {
	cur := (w.get_resource[HoverMap]() or { panic('none') }).map.clone()
	mut prev := w.resource_mut[PreviousHoverMap]()
	prev.get_mut().map = cur
	mut hm := w.resource_mut[HoverMap]()
	hm.get_mut().map.clear()
	mut hs := []EntityHit{}
	for e in entities {
		hs << EntityHit{e, make_hit(cam)}
	}
	hm.get_mut().insert(pointer_mouse, hs)
}

fn message_len[M](w &ecs.World) int {
	return (w.get_resource[ecs.Messages[M]]() or { panic('none') }).len()
}

fn counts(w &ecs.World, e ecs.Entity) []int {
	log := w.get_resource[EventLog]() or { panic('none') }
	return [log.counts['enter ${count_key(e, true)}'], log.counts['enter ${count_key(e, false)}'],
		log.counts['leave ${count_key(e, true)}'], log.counts['leave ${count_key(e, false)}']]
}

fn run_events(mut w ecs.World, mut cursor ecs.MessageCursor) {
	pointer_events(mut w, mut cursor, platform.instant_now())
	w.increment_change_tick()
}

// Bevy's `enter_leave_events`, with one difference recorded in the README:
// `PointerEnter` bubbles (`auto_propagate`, and it is sent with a propagating
// pointer), so a child's enter also reaches the parent's observer as an
// in-bounds enter. Bevy's test expects the parent's in-bounds count without
// those (0, 0, 0, 0, 0, 1 below where this has 1, 2, 2, 3, 3, 5); the message
// counts and every other count are Bevy's.
fn test_enter_leave_events() {
	mut w := event_world()
	mut cursor := ecs.MessageCursor{}
	assert message_len[PointerEnter](w) == 0
	assert message_len[PointerLeave](w) == 0
	cam := w.spawn(Pickable{})
	child_one := w.spawn(Pickable{})
	child_two := w.spawn(Pickable{})
	parent := w.spawn(Pickable{})
	w.entity(parent).add_children([child_one, child_two])
	for e in [child_one, child_two, parent] {
		w.observe(e, ecs.observer(ObserveEnter{}))
		w.observe(e, ecs.observer(ObserveLeave{}))
	}
	// FIRST: child_one is hovered.
	set_hovered(mut w, cam, [child_one])
	run_events(mut w, mut cursor)
	assert message_len[PointerEnter](w) == 2
	assert message_len[PointerLeave](w) == 0
	assert counts(w, parent) == [1, 1, 0, 0]
	assert counts(w, child_one) == [1, 0, 0, 0]
	assert counts(w, child_two) == [0, 0, 0, 0]
	// SECOND: child_one is left; child_two and parent are hovered.
	set_hovered(mut w, cam, [child_two, parent])
	run_events(mut w, mut cursor)
	assert message_len[PointerEnter](w) == 3
	assert message_len[PointerLeave](w) == 1
	assert counts(w, parent) == [2, 1, 0, 0]
	assert counts(w, child_one) == [1, 0, 1, 0]
	assert counts(w, child_two) == [1, 0, 0, 0]
	// THIRD: child_two is left; parent is still hovered.
	set_hovered(mut w, cam, [parent])
	run_events(mut w, mut cursor)
	assert message_len[PointerEnter](w) == 3
	assert message_len[PointerLeave](w) == 2
	assert counts(w, parent) == [2, 1, 0, 0]
	assert counts(w, child_one) == [1, 0, 1, 0]
	assert counts(w, child_two) == [1, 0, 1, 0]
	// FOURTH: child_two is hovered again; parent no longer directly.
	set_hovered(mut w, cam, [child_two])
	run_events(mut w, mut cursor)
	assert message_len[PointerEnter](w) == 4
	assert message_len[PointerLeave](w) == 2
	assert counts(w, parent) == [3, 1, 0, 0]
	assert counts(w, child_one) == [1, 0, 1, 0]
	assert counts(w, child_two) == [2, 0, 1, 0]
	// FIFTH: child_two is left; the parent gets an indirect leave.
	set_hovered(mut w, cam, [])
	run_events(mut w, mut cursor)
	assert message_len[PointerEnter](w) == 4
	assert message_len[PointerLeave](w) == 4
	assert counts(w, parent) == [3, 1, 0, 1]
	assert counts(w, child_one) == [1, 0, 1, 0]
	assert counts(w, child_two) == [2, 0, 2, 0]
	// FINAL: parent and child_one are hovered directly.
	set_hovered(mut w, cam, [parent, child_one])
	run_events(mut w, mut cursor)
	assert message_len[PointerEnter](w) == 6
	assert message_len[PointerLeave](w) == 4
	assert counts(w, parent) == [5, 1, 0, 1]
	assert counts(w, child_one) == [2, 0, 1, 0]
	assert counts(w, child_two) == [2, 0, 2, 0]
}

struct LogPress {
mut:
	ev  ecs.On[PointerPress]
	log ecs.ResMut[EventLog]
}

fn (mut o LogPress) run() ! {
	o.log.get_mut().items << 'press ${o.ev.entity().index()} count=${o.ev.event().count}'
}

struct LogRelease {
mut:
	ev  ecs.On[PointerRelease]
	log ecs.ResMut[EventLog]
}

fn (mut o LogRelease) run() ! {
	o.log.get_mut().items << 'release ${o.ev.entity().index()}'
}

struct LogClick {
mut:
	ev  ecs.On[PointerClick]
	log ecs.ResMut[EventLog]
}

fn (mut o LogClick) run() ! {
	o.log.get_mut().items << 'click ${o.ev.entity().index()} count=${o.ev.event().count}'
}

struct LogOver {
mut:
	ev  ecs.On[PointerOver]
	log ecs.ResMut[EventLog]
}

fn (mut o LogOver) run() ! {
	o.log.get_mut().items << 'over ${o.ev.entity().index()}'
}

struct LogOut {
mut:
	ev  ecs.On[PointerOut]
	log ecs.ResMut[EventLog]
}

fn (mut o LogOut) run() ! {
	o.log.get_mut().items << 'out ${o.ev.entity().index()}'
}

struct LogMove {
mut:
	ev  ecs.On[PointerMove]
	log ecs.ResMut[EventLog]
}

fn (mut o LogMove) run() ! {
	o.log.get_mut().items << 'move ${o.ev.entity().index()}'
}

struct LogDragStart {
mut:
	ev  ecs.On[PointerDragStart]
	log ecs.ResMut[EventLog]
}

fn (mut o LogDragStart) run() ! {
	o.log.get_mut().items << 'drag_start ${o.ev.entity().index()}'
}

struct LogDrag {
mut:
	ev  ecs.On[PointerDrag]
	log ecs.ResMut[EventLog]
}

fn (mut o LogDrag) run() ! {
	o.log.get_mut().items << 'drag ${o.ev.entity().index()} distance=${o.ev.event().distance.x},${o.ev.event().distance.y} delta=${o.ev.event().delta.x},${o.ev.event().delta.y}'
}

struct LogDragEnd {
mut:
	ev  ecs.On[PointerDragEnd]
	log ecs.ResMut[EventLog]
}

fn (mut o LogDragEnd) run() ! {
	o.log.get_mut().items << 'drag_end ${o.ev.entity().index()} distance=${o.ev.event().distance.x},${o.ev.event().distance.y}'
}

struct LogDragEnter {
mut:
	ev  ecs.On[PointerDragEnter]
	log ecs.ResMut[EventLog]
}

fn (mut o LogDragEnter) run() ! {
	o.log.get_mut().items << 'drag_enter ${o.ev.entity().index()} dragged=${o.ev.event().dragged.index()}'
}

struct LogDragDrop {
mut:
	ev  ecs.On[PointerDragDrop]
	log ecs.ResMut[EventLog]
}

fn (mut o LogDragDrop) run() ! {
	o.log.get_mut().items << 'drag_drop ${o.ev.entity().index()} dropped=${o.ev.event().dropped.index()}'
}

fn add_loggers(mut w ecs.World) {
	w.add_observer(ecs.observer(LogPress{}))
	w.add_observer(ecs.observer(LogRelease{}))
	w.add_observer(ecs.observer(LogClick{}))
	w.add_observer(ecs.observer(LogOver{}))
	w.add_observer(ecs.observer(LogOut{}))
	w.add_observer(ecs.observer(LogMove{}))
	w.add_observer(ecs.observer(LogDragStart{}))
	w.add_observer(ecs.observer(LogDrag{}))
	w.add_observer(ecs.observer(LogDragEnd{}))
	w.add_observer(ecs.observer(LogDragEnter{}))
	w.add_observer(ecs.observer(LogDragDrop{}))
}

fn take_log(mut w ecs.World) []string {
	mut log := w.resource_mut[EventLog]()
	items := log.get_mut().items.clone()
	log.get_mut().items.clear()
	return items
}

fn send(mut w ecs.World, action PointerAction, position math.Vec2) {
	w.write_message(PointerInput{pointer_mouse, Location{
		target:   stub_location().target
		position: position
	}, action})
}

fn test_press_release_click_order_and_counts() {
	mut w := event_world()
	mut cursor := ecs.MessageCursor{}
	add_loggers(mut w)
	cam := w.spawn(Pickable{})
	a := w.spawn(Pickable{})
	ai := a.index()
	t0 := platform.instant_now()
	set_hovered(mut w, cam, [a])
	pointer_events(mut w, mut cursor, t0)
	assert take_log(mut w) == ['over ${ai}']
	set_hovered(mut w, cam, [a])
	send(mut w, PointerActionPress{.primary}, math.vec2(3, 4))
	pointer_events(mut w, mut cursor, t0)
	send(mut w, PointerActionRelease{.primary}, math.vec2(3, 4))
	pointer_events(mut w, mut cursor, t0.add(10 * time.millisecond))
	// A second click inside the multi-click interval counts 2.
	send(mut w, PointerActionPress{.primary}, math.vec2(3, 4))
	pointer_events(mut w, mut cursor, t0.add(100 * time.millisecond))
	send(mut w, PointerActionRelease{.primary}, math.vec2(3, 4))
	pointer_events(mut w, mut cursor, t0.add(120 * time.millisecond))
	// After the interval the count starts again.
	send(mut w, PointerActionPress{.primary}, math.vec2(3, 4))
	pointer_events(mut w, mut cursor, t0.add(time.second))
	assert take_log(mut w) == ['press ${ai} count=1', 'click ${ai} count=1', 'release ${ai}',
		'press ${ai} count=2', 'click ${ai} count=2', 'release ${ai}', 'press ${ai} count=1']
}

fn test_click_needs_press_on_the_same_entity() {
	mut w := event_world()
	mut cursor := ecs.MessageCursor{}
	add_loggers(mut w)
	cam := w.spawn(Pickable{})
	a := w.spawn(Pickable{})
	b := w.spawn(Pickable{})
	set_hovered(mut w, cam, [a])
	set_hovered(mut w, cam, [a])
	send(mut w, PointerActionPress{.primary}, math.vec2(3, 4))
	pointer_events(mut w, mut cursor, platform.instant_now())
	set_hovered(mut w, cam, [b])
	set_hovered(mut w, cam, [b])
	take_log(mut w)
	send(mut w, PointerActionRelease{.primary}, math.vec2(3, 4))
	pointer_events(mut w, mut cursor, platform.instant_now())
	assert take_log(mut w) == ['release ${b.index()}']
}

fn test_drag_sequence() {
	mut w := event_world()
	mut cursor := ecs.MessageCursor{}
	add_loggers(mut w)
	cam := w.spawn(Pickable{})
	a := w.spawn(Pickable{})
	target := w.spawn(Pickable{})
	ai := a.index()
	ti := target.index()
	set_hovered(mut w, cam, [a])
	set_hovered(mut w, cam, [a])
	send(mut w, PointerActionPress{.primary}, math.vec2(3, 4))
	pointer_events(mut w, mut cursor, platform.instant_now())
	take_log(mut w)
	// The pointer moves onto `target` while holding `a`.
	set_hovered(mut w, cam, [target])
	send(mut w, PointerActionMove{math.vec2(5, 0)}, math.vec2(8, 4))
	pointer_events(mut w, mut cursor, platform.instant_now())
	assert take_log(mut w) == ['out ${ai}', 'over ${ti}', 'drag_start ${ai}',
		'drag_enter ${ti} dragged=${ai}', 'drag ${ai} distance=5.0,0.0 delta=5.0,0.0', 'move ${ti}']
	set_hovered(mut w, cam, [target])
	send(mut w, PointerActionRelease{.primary}, math.vec2(8, 4))
	pointer_events(mut w, mut cursor, platform.instant_now())
	assert take_log(mut w) == ['release ${ti}', 'drag_drop ${ti} dropped=${ai}',
		'drag_end ${ai} distance=5.0,0.0']
}

struct WindowLog {
mut:
	ev  ecs.On[PointerClick]
	log ecs.ResMut[EventLog]
}

fn (mut o WindowLog) run() ! {
	o.log.get_mut().items << 'at ${o.ev.entity().index()}'
}

fn test_events_bubble_to_the_window() {
	mut w := event_world()
	add_loggers(mut w)
	win := w.spawn(window.Window{})
	child := w.spawn(Pickable{})
	root := w.spawn(Pickable{})
	w.entity(root).add_child(child)
	for e in [child, root, win] {
		w.observe(e, ecs.observer(WindowLog{}))
	}
	p := Pointer{
		id:     pointer_mouse
		target: window_target(win)
	}
	w.trigger(PointerClick{
		entity:  child
		pointer: p
	})
	log := take_log(mut w)
	assert log.filter(it.starts_with('at ')) == ['at ${child.index()}', 'at ${root.index()}',
		'at ${win.index()}']
	// A pointer that does not propagate stops at its target.
	w.trigger(PointerClick{
		entity:  child
		pointer: p.without_propagate()
	})
	assert take_log(mut w).filter(it.starts_with('at ')) == ['at ${child.index()}']
}

fn test_cursor_follows_the_hovered_entity() {
	mut w := picking_world()
	w.init_resource[DefaultCursor]()
	w.init_resource[OverrideCursor]()
	win := w.spawn(window.Window{})
	parent := w.spawn(EntityCursor{window.CursorIcon(window.SystemCursorIcon.pointer)})
	child := w.spawn(Pickable{})
	w.entity(parent).add_child(child)
	mut hm := w.resource_mut[HoverMap]()
	hm.get_mut().insert(pointer_mouse, [EntityHit{child, make_hit(win)}])
	w.run_system_once(UpdateCursor{}) or { panic(err) }
	icon := *(w.get[window.CursorIcon](win) or { panic('no icon') })
	assert icon is window.SystemCursorIcon && icon == window.SystemCursorIcon.pointer
	// The override wins.
	mut o := w.resource_mut[OverrideCursor]()
	o.get_mut().cursor = EntityCursor{window.CursorIcon(window.SystemCursorIcon.wait)}
	w.run_system_once(UpdateCursor{}) or { panic(err) }
	icon2 := *(w.get[window.CursorIcon](win) or { panic('no icon') })
	assert icon2 is window.SystemCursorIcon && icon2 == window.SystemCursorIcon.wait
	// Nothing hovered, no override: the default.
	o.get_mut().cursor = none
	mut hm2 := w.resource_mut[HoverMap]()
	hm2.get_mut().map.clear()
	w.run_system_once(UpdateCursor{}) or { panic(err) }
	icon3 := *(w.get[window.CursorIcon](win) or { panic('no icon') })
	assert icon3 is window.SystemCursorIcon && icon3 == window.SystemCursorIcon.default
}
