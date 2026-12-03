module ui_widgets

import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.ui

// spawn_popover spawns a 50x20 parent centred at `parent_center` and a 40x30
// popover child at the origin, with one grandchild, in an 800x600 window.
fn spawn_popover(mut w ecs.World, parent_center math.Vec2, positions []PopoverPlacement) (ecs.Entity, ecs.Entity) {
	parent := w.spawn(ui.Node{})
	w.insert(parent, ui.ComputedNode{ size: math.vec2(50, 20) }) or { panic(err) }
	w.insert(parent, ui.UiGlobalTransform{
		affine: math.affine2_from_translation(parent_center)
	}) or { panic(err) }
	pop := w.spawn(ui.Node{})
	w.insert(pop, Popover{
		positions: positions
	}) or { panic(err) }
	w.insert(pop, ui.ComputedNode{ size: math.vec2(40, 30) }) or { panic(err) }
	w.insert(pop, ui.ComputedUiRenderTargetInfo{
		physical_size: math.UVec2{800, 600}
	}) or { panic(err) }
	w.insert(pop, ecs.ChildOf{parent}) or { panic(err) }
	return parent, pop
}

fn translation_of(w &ecs.World, e ecs.Entity) math.Vec2 {
	return (w.get[ui.UiGlobalTransform](e) or { panic('none') }).translation()
}

// The first unclipped position wins; the popover becomes absolute, its
// translation is set and its descendants move with it.
fn test_popover_below_parent() {
	mut w := ecs.World.new()
	_, pop := spawn_popover(mut w, math.vec2(100, 100), [
		PopoverPlacement{
			side: .bottom
			gap:  2
		},
		PopoverPlacement{
			side: .top
		},
	])
	label := w.spawn(ui.Node{})
	w.insert(label, ecs.ChildOf{pop}) or { panic(err) }
	w.run_system_once(PositionPopover{}) or { panic(err) }
	// Bottom, start-aligned: x 75..115, y 112..142.
	assert translation_of(w, pop) == math.vec2(95, 127)
	assert translation_of(w, label) == math.vec2(95, 127)
	n := w.get[ui.Node](pop) or { panic('none') }
	assert n.position_type == .absolute
	t := w.get[ui.UiTransform](pop) or { panic('none') }
	assert t.translation == ui.Val2{ui.px(95), ui.px(127)}
}

// A clipped position loses to one that fits: near the window's bottom the
// popover goes above, centred.
fn test_popover_flips_when_clipped() {
	mut w := ecs.World.new()
	_, pop := spawn_popover(mut w, math.vec2(100, 590), [
		PopoverPlacement{
			side:  .bottom
			align: .center
		},
		PopoverPlacement{
			side:  .top
			align: .center
		},
	])
	w.run_system_once(PositionPopover{}) or { panic(err) }
	assert translation_of(w, pop) == math.vec2(100, 580 - 15)
	assert PopoverSide.top.mirror() == .bottom
}
