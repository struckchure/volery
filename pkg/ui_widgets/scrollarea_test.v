module ui_widgets

import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.picking
import volery.pkg.ui

fn scroll_area_world() (ecs.World, ecs.Entity) {
	mut w := ecs.World.new()
	w.add_observer(ecs.observer(ScrollAreaOnScroll{}))
	w.add_observer(ecs.observer(OnScrollIntoView{}))
	area := w.spawn(ScrollArea{})
	w.insert(area, ui.Node{
		overflow: ui.overflow_scroll_y()
	}) or { panic(err) }
	w.insert(area, ui.ComputedNode{
		size:         math.vec2(100, 100)
		content_size: math.vec2(100, 400)
	}) or { panic(err) }
	return w, area
}

fn area_offset(w &ecs.World, area ecs.Entity) math.Vec2 {
	return (w.get[ui.ScrollPosition](area) or { panic('none') }).offset
}

// The wheel scrolls the scrollable axis only, lines in pixels, clamped.
fn test_scroll_area_wheel() {
	mut w, area := scroll_area_world()
	w.trigger(picking.PointerScroll{
		entity: area
		unit:   .pixel
		x:      -10
		y:      -30
	})
	assert area_offset(w, area) == math.vec2(0, 30), 'x does not scroll'
	w.trigger(picking.PointerScroll{
		entity: area
		unit:   .line
		y:      -1
	})
	assert area_offset(w, area).y == 30 + picking.scroll_pixels_per_line
	w.trigger(picking.PointerScroll{
		entity: area
		unit:   .pixel
		y:      -1000
	})
	assert area_offset(w, area).y == 300, 'clamped to content minus visible'
}

// `ScrollIntoView` (bubbling from a child without a node) scrolls the area
// just enough to show the item, both ways.
fn test_scroll_into_view() {
	mut w, area := scroll_area_world()
	item := w.spawn(ui.Node{})
	w.insert(item, ui.ComputedNode{ size: math.vec2(100, 50) }) or { panic(err) }
	w.insert(item, ui.UiGlobalTransform{
		affine: math.affine2_from_translation(math.vec2(0, 150))
	}) or { panic(err) }
	w.insert(item, ecs.ChildOf{area}) or { panic(err) }
	w.insert(area, ui.UiGlobalTransform{}) or { panic(err) }
	label := w.spawn(ecs.ChildOf{item})
	w.trigger(ScrollIntoView{label})
	// Item top 125 - area top (-50) = 175; its bottom 225 must end at 100.
	assert area_offset(w, area).y == 125
	// Scrolled to 300, laid out 300 higher: above the view, so it scrolls back.
	w.insert(area, ui.ScrollPosition{math.vec2(0, 300)}) or { panic(err) }
	w.insert(item, ui.UiGlobalTransform{
		affine: math.affine2_from_translation(math.vec2(0, -150))
	}) or { panic(err) }
	w.trigger(ScrollIntoView{item})
	assert area_offset(w, area).y == 175
}
