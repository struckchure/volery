module ui

import volery.pkg.app
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.input_focus
import volery.pkg.math
import volery.pkg.picking
import volery.pkg.text
import volery.pkg.window

fn setup_text_test_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(text.TextPlugin{})
	a.add_plugins(UiPlugin{})
	a.add_plugins(camera.VisibilityPlugin{})
	mut w := a.world_mut()
	w.spawn(camera.Camera{
		computed: camera.ComputedCameraValues{
			target_info: camera.RenderTargetInfo{
				physical_size: math.UVec2{400, 300}
				scale_factor:  1
			}
		}
		viewport: camera.Viewport{
			physical_size: math.UVec2{400, 300}
		}
	})
	return a
}

fn test_text_node_is_measured_wrapped_and_laid_out() ! {
	mut a := setup_text_test_app()
	mut w := a.world_mut()
	root := w.spawn(Node{
		width:          px(120)
		flex_direction: .column
		align_items:    .start
	})
	long := w.spawn(Text{'the quick brown fox jumps over the lazy dog'})
	w.insert(long, ecs.ChildOf{root})!
	short := w.spawn(Text{'hi'})
	w.insert(short, ecs.ChildOf{root})!
	nowrap := w.spawn(Text{'no wrap here, too wide for the column'})
	w.insert(nowrap, text.TextLayout.no_wrap())!
	w.insert(nowrap, ecs.ChildOf{root})!
	a.update()
	a.update()
	l := w.get[ComputedNode](long) or { return error('no computed node') }
	s := w.get[ComputedNode](short) or { return error('no computed node') }
	n := w.get[ComputedNode](nowrap) or { return error('no computed node') }
	// Wrapped to the column width over several lines
	assert l.size.x <= 120
	assert l.size.y > 2 * s.size.y
	assert s.size.x > 0 && s.size.x < 40
	// NoWrap keeps one line wider than the column
	assert n.size.x > 120
	assert n.size.y == s.size.y
	info := w.get[text.TextLayoutInfo](long) or { return error('no layout info') }
	assert info.glyphs.len > 30
	assert info.size.y > 2 * s.size.y
	flags := w.get[TextNodeFlags](long) or { return error('no flags') }
	assert !flags.needs_measure_fn && !flags.needs_recompute
}

// picking_test_app is the text test app with picking, a primary window entity
// (the camera draws to it), and the mouse pointer at `at` on that window.
fn picking_test_app(at math.Vec2) (&app.App, ecs.Entity) {
	mut a := setup_text_test_app()
	a.add_plugins(picking.PickingPlugin{})
	a.add_plugins(picking.InteractionPlugin{})
	mut w := a.world_mut()
	win := w.spawn(window.PrimaryWindow{})
	w.spawn(picking.PointerSpawn{picking.pointer_mouse, picking.pointer_location(picking.Location{
		target:   picking.window_target(win)
		position: at
	})})
	return a, win
}

fn test_ui_backend_picks_the_topmost_node() ! {
	mut a, _ := picking_test_app(math.vec2(10, 10))
	mut w := a.world_mut()
	root := w.spawn(Node{
		width:  px(200)
		height: px(200)
	})
	child := w.spawn(Node{
		width:  px(50)
		height: px(50)
	})
	w.insert(child, ecs.ChildOf{root})!
	a.update()
	// The child blocks the root below it (no `Pickable`).
	hits := ui_picking(w)
	assert hits.len == 1
	assert hits[0].picks.map(it.entity) == [child]
	assert hits[0].order == 0.5
	// With `Pickable` that does not block, the root is hit too, a little deeper.
	w.insert(child, picking.Pickable{ should_block_lower: false })!
	hits2 := ui_picking(w)
	assert hits2[0].picks.map(it.entity) == [child, root]
	assert hits2[0].picks[1].hit.depth > hits2[0].picks[0].hit.depth
}

fn test_ui_backend_drives_hovered() ! {
	mut a, _ := picking_test_app(math.vec2(100, 100))
	mut w := a.world_mut()
	root := w.spawn(Node{
		width:  px(200)
		height: px(200)
	})
	w.insert(root, picking.Hovered{})!
	child := w.spawn(Node{
		width:  px(50)
		height: px(50)
	})
	w.insert(child, picking.Hovered{})!
	w.insert(child, ecs.ChildOf{root})!
	a.update()
	a.update()
	assert (w.get[picking.Hovered](root) or { return error('none') }).get()
	assert !(w.get[picking.Hovered](child) or { return error('none') }).get()
	// Over the child: both are hovered (the root as an ancestor).
	pm := w.get_resource[picking.PointerMap]() or { return error('no map') }
	pe := pm.get_entity(picking.pointer_mouse) or { return error('no pointer') }
	mut pl := w.get_mut[picking.PointerLocation](pe) or { return error('none') }
	old := pl.get().location or { return error('none') }
	pl.get_mut().location = picking.Location{
		target:   old.target
		position: math.vec2(10, 10)
	}
	a.update()
	assert (w.get[picking.Hovered](root) or { return error('none') }).get()
	assert (w.get[picking.Hovered](child) or { return error('none') }).get()
}

fn test_contains_point_respects_rounded_corners() {
	n := ComputedNode{
		size:          math.vec2(100, 100)
		border_radius: ResolvedBorderRadius{
			top_left: math.vec2(40, 40)
		}
	}
	tf := UiGlobalTransform{}
	assert n.contains_point(&tf, math.vec2(0, 0))
	assert n.contains_point(&tf, math.vec2(45, -45)), 'square top-right corner'
	assert !n.contains_point(&tf, math.vec2(-48, -48)), 'cut off by the rounded top-left corner'
	assert n.contains_point(&tf, math.vec2(-20, -20))
	assert !n.contains_point(&tf, math.vec2(60, 0))
}

fn test_changing_text_remeasures() ! {
	mut a := setup_text_test_app()
	mut w := a.world_mut()
	e := w.spawn(Text{'hi'})
	a.update()
	a.update()
	before := (w.get[ComputedNode](e) or { return error('no node') }).size.x
	mut m := w.get_mut[Text](e) or { return error('no text') }
	m.get_mut().text = 'a much longer label'
	a.update()
	after := (w.get[ComputedNode](e) or { return error('no node') }).size.x
	assert after > before * 3
}

// Automatic directional navigation picks neighbours from the laid-out nodes
// (Bevy's `AutoDirectionalNavigator`).
fn test_auto_directional_navigation() ! {
	mut a, _ := picking_test_app(math.vec2(0, 0))
	mut w := a.world_mut()
	w.init_resource[input_focus.InputFocus]()
	mut ids := []ecs.Entity{}
	for p in [[f32(10), 10], [f32(200), 10], [f32(10), 150]] {
		e := w.spawn(Node{
			position_type: .absolute
			left:          px(p[0])
			top:           px(p[1])
			width:         px(50)
			height:        px(50)
		})
		w.insert(e, AutoDirectionalNavigation{})!
		ids << e
	}
	a.update()
	w.insert_resource(input_focus.InputFocus.from_entity(ids[0]))
	assert auto_directional_navigate(mut w, .east)! == ids[1]
	assert auto_directional_navigate(mut w, .west)! == ids[0]
	assert auto_directional_navigate(mut w, .south)! == ids[2]
	// Nothing further south: an error, and the focus stays.
	if _ := auto_directional_navigate(mut w, .south) {
		assert false, 'expected no neighbour'
	}
	focus := unsafe {
		&input_focus.InputFocus(w.get_resource[input_focus.InputFocus]() or {
			return error('none')
		})
	}
	assert focus.get()? == ids[2]
}

// A node without `Node` (a scrollbar thumb: computed node, stack index,
// transform and visibility) is picked above its parent.
fn test_ui_backend_picks_a_node_without_node() ! {
	mut a, _ := picking_test_app(math.vec2(10, 10))
	mut w := a.world_mut()
	root := w.spawn(Node{
		width:  px(200)
		height: px(200)
	})
	thumb := w.spawn(ComputedNode{
		size: math.vec2(20, 20)
	})
	w.insert(thumb, ComputedStackIndex{})!
	w.insert(thumb, UiGlobalTransform{math.affine2_from_translation(math.vec2(10, 10))})!
	w.insert(thumb, camera.Visibility.inherited)!
	w.insert(thumb, ecs.ChildOf{root})!
	a.update()
	assert (w.get[ComputedStackIndex](thumb) or { return error('none') }).index == 1
	hits := ui_picking(w)
	assert hits.len == 1
	assert hits[0].picks.map(it.entity) == [thumb]
}
