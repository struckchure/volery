module ui_widgets

import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.picking
import volery.pkg.ui

fn scrollbar_world() (ecs.World, ecs.Entity, ecs.Entity, ecs.Entity) {
	mut w := ecs.World.new()
	for o in [ecs.observer(ScrollbarOnPointerDown{}), ecs.observer(ScrollbarOnDragStart{}),
		ecs.observer(ScrollbarOnDrag{}), ecs.observer(ScrollbarOnDragEnd{}),
		ecs.observer(ScrollbarOnDragCancel{})] {
		w.add_observer(o)
	}
	area := w.spawn(ui.ScrollPosition{})
	w.insert(area, ui.ComputedNode{
		size:         math.vec2(100, 100)
		content_size: math.vec2(100, 400)
	}) or { panic(err) }
	bar := w.spawn(Scrollbar.new(area, .vertical, 8))
	w.insert(bar, ui.ComputedNode{ size: math.vec2(10, 100) }) or { panic(err) }
	w.insert(bar, ui.UiGlobalTransform{}) or { panic(err) }
	w.insert(bar, ui.ComputedUiRenderTargetInfo{}) or { panic(err) }
	thumb := w.spawn(ScrollbarThumb{})
	w.insert(thumb, ecs.ChildOf{bar}) or { panic(err) }
	return w, area, bar, thumb
}

fn scroll_y(w &ecs.World, area ecs.Entity) f32 {
	return (w.get[ui.ScrollPosition](area) or { panic('none') }).offset.y
}

fn press_at(mut w ecs.World, e ecs.Entity, y f32) {
	w.trigger(picking.PointerPress{
		entity:  e
		pointer: picking.Pointer{
			position: math.vec2(0, y)
		}
	})
}

// Pressing the track pages towards the press; pressing the thumb does not.
fn test_scrollbar_track_press_pages() {
	mut w, area, bar, thumb := scrollbar_world()
	press_at(mut w, bar, 40)
	assert scroll_y(w, area) == 100
	press_at(mut w, bar, 40)
	assert scroll_y(w, area) == 200
	press_at(mut w, bar, -50)
	assert scroll_y(w, area) == 100
	press_at(mut w, thumb, 40)
	assert scroll_y(w, area) == 100, 'a thumb press is left to the drag'
}

// Dragging the thumb scrolls by the drag scaled by content over track, clamped.
fn test_scrollbar_thumb_drag() {
	mut w, area, _, thumb := scrollbar_world()
	assert w.get[ScrollbarDragState](thumb) != none, 'the thumb requires its drag state'
	w.trigger(picking.PointerDragStart{
		entity: thumb
	})
	w.trigger(picking.PointerDrag{
		entity:   thumb
		distance: math.vec2(0, 10)
	})
	assert scroll_y(w, area) == 40
	w.trigger(picking.PointerDrag{
		entity:   thumb
		distance: math.vec2(0, 500)
	})
	assert scroll_y(w, area) == 300, 'clamped to content minus visible'
	w.trigger(picking.PointerDragEnd{
		entity: thumb
	})
	assert !(w.get[ScrollbarDragState](thumb) or { panic('none') }).dragging
}

// The thumb's size is the visible fraction of the track; its centre follows
// the scroll position.
fn test_update_scrollbar_thumb() {
	mut w, area, _, thumb := scrollbar_world()
	w.insert(area, ui.ScrollPosition{math.vec2(0, 150)}) or { panic(err) }
	w.run_system_once(UpdateScrollbarThumb{}) or { panic(err) }
	n := w.get[ui.ComputedNode](thumb) or { panic('none') }
	assert n.size == math.vec2(10, 25)
	tf := w.get[ui.UiGlobalTransform](thumb) or { panic('none') }
	// 150 * (100 - 25) / 300 = 37.5 along the track, from the track's top.
	assert tf.translation() == math.vec2(0, 37.5 + 0.5 * (25 - 100))
}
