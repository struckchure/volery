module ui

import math as stdmath
import volery.pkg.text
import volery.pkg.app
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.ui.layout

// Tests ported from Bevy 0.20 `bevy_ui/src/layout/mod.rs`.

const target_width = u32(1000)
const target_height = u32(100)

fn setup_ui_test_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(UiPlugin{})
	mut w := a.world_mut()
	w.spawn(camera.Camera{
		computed: camera.ComputedCameraValues{
			target_info: camera.RenderTargetInfo{
				physical_size: math.UVec2{target_width, target_height}
				scale_factor:  1
			}
		}
		viewport: camera.Viewport{
			physical_size: math.UVec2{target_width, target_height}
		}
	})
	return a
}

fn surface(mut w ecs.World) &UiSurface {
	return w.resource_ptr[UiSurface]()
}

fn add_child(mut w ecs.World, parent ecs.Entity, child ecs.Entity) {
	w.insert(child, ecs.ChildOf{parent}) or { panic(err) }
}

fn test_ui_nodes_with_percent_100_dimensions_should_fill_their_parent() ! {
	mut a := setup_ui_test_app()
	mut w := a.world_mut()
	root := w.spawn(Node{
		width:  percent(100)
		height: percent(100)
	})
	child := w.spawn(Node{
		width:  percent(100)
		height: percent(100)
	})
	add_child(mut w, root, child)
	a.update()
	mut s := surface(mut w)
	for e in [root, child] {
		l, _ := s.get_layout(e, true)!
		assert l.size.width == f32(target_width)
		assert l.size.height == f32(target_height)
	}
}

fn test_ui_surface_tracks_ui_entities() {
	mut a := setup_ui_test_app()
	mut w := a.world_mut()
	assert surface(mut w).count() == 0
	e := w.spawn(Node{})
	a.update()
	assert surface(mut w).is_node(e)
	assert surface(mut w).count() == 1
	w.despawn(e)
	a.update()
	assert !surface(mut w).is_node(e)
	assert surface(mut w).count() == 0
}

fn test_despawning_a_ui_entity_should_remove_its_corresponding_ui_node() {
	mut a := setup_ui_test_app()
	mut w := a.world_mut()
	e := w.spawn(Node{})
	a.update()
	n := surface(mut w).get(e) or { panic('no node') }
	w.despawn(e)
	a.update()
	// Bevy panics on the stale id; the arena reports an error.
	if _ := surface(mut w).taffy.style(n.id) {
		assert false
	}
}

fn test_changes_to_children_of_a_ui_entity_change_its_corresponding_ui_nodes_children() ! {
	mut a := setup_ui_test_app()
	mut w := a.world_mut()
	parent := w.spawn(Node{})
	a.update()
	parent_node := surface(mut w).get(parent)?
	assert surface(mut w).child_count(parent)! == 0
	mut children := []ecs.Entity{}
	for _ in 0 .. 10 {
		c := w.spawn(Node{})
		add_child(mut w, parent, c)
		children << c
	}
	a.update()
	assert surface(mut w).count() == 1 + children.len
	assert surface(mut w).child_count(parent)! == children.len
	mut child_nodes := map[u64]LayoutNode{}
	for c in children {
		child_nodes[c.to_bits()] = surface(mut w).get(c)?
		assert surface(mut w).taffy.parent(child_nodes[c.to_bits()].id)? == parent_node.id
	}
	mut deleted := []ecs.Entity{}
	for i := children.len - 1; i >= 0; i -= 2 {
		c := children[i]
		children.delete(i)
		w.despawn(c)
		deleted << c
	}
	a.update()
	assert surface(mut w).count() == 1 + children.len
	assert surface(mut w).child_count(parent)! == children.len
	kids := surface(mut w).taffy.children(parent_node.id)!
	for c in children {
		n := child_nodes[c.to_bits()]
		assert surface(mut w).get(c)? == n
		assert surface(mut w).parent(c)? == parent_node.id
		assert n.id in kids
	}
	for c in deleted {
		assert !surface(mut w).is_node(c)
		assert child_nodes[c.to_bits()].id !in kids
	}
	for c in children {
		w.despawn(c)
	}
	w.despawn(parent)
	a.update()
	assert surface(mut w).count() == 0
}

fn test_node_removal_and_reinsert_should_work() ! {
	mut a := setup_ui_test_app()
	a.update()
	mut w := a.world_mut()
	assert surface(mut w).count() == 0
	e := w.spawn(Node{})
	a.update()
	assert surface(mut w).is_node(e)
	assert surface(mut w).count() == 1
	w.remove[Node](e)!
	w.insert(e, Node{})!
	a.update()
	assert surface(mut w).is_node(e)
	assert surface(mut w).count() == 1
}

fn test_node_addition_should_sync_children() ! {
	mut a := setup_ui_test_app()
	mut w := a.world_mut()
	root := w.spawn_empty()
	child := w.spawn(Node{})
	add_child(mut w, root, child)
	a.update()
	w.insert(root, Node{})!
	a.update()
	assert surface(mut w).child_count(root)! == 1
}

fn test_node_addition_should_sync_parent_and_children() ! {
	mut a := setup_ui_test_app()
	mut w := a.world_mut()
	d := w.spawn(Node{})
	c := w.spawn_empty()
	add_child(mut w, c, d)
	b := w.spawn(Node{})
	e := w.spawn(Node{})
	add_child(mut w, e, b)
	add_child(mut w, e, c)
	a.update()
	w.insert(c, Node{})!
	a.update()
	assert surface(mut w).child_count(e)! == 2
	assert surface(mut w).child_count(b)! == 0
	assert surface(mut w).child_count(c)! == 1
	assert surface(mut w).child_count(d)! == 0
}

fn test_ui_root_node_should_act_like_position_absolute() {
	mut a := setup_ui_test_app()
	mut w := a.world_mut()
	mut roots := []ecs.Entity{}
	for size in [f32(150), 100, 50] {
		roots << w.spawn(Node{
			width:  px(size)
			height: px(size)
		})
	}
	a.update()
	mut overlapping := false
	mut prev := ?math.Rect(none)
	for e in roots {
		n := w.get[ComputedNode](e) or { panic('no computed node') }
		t := w.get[UiGlobalTransform](e) or { panic('no transform') }
		r := math.rect_from_center_size(t.translation(), n.size)
		assert r.width() + r.height() > 0
		assert t.affine != math.affine2_identity
		if p := prev {
			if p.contains(r.center()) {
				overlapping = true
			}
		}
		prev = r
	}
	assert overlapping
}

fn test_ui_node_should_be_set_to_its_content_size() ! {
	mut a := setup_ui_test_app()
	mut w := a.world_mut()
	e := w.spawn(Node{
		align_self: .start
	})
	w.insert(e, content_size_fixed(50, 25))!
	a.update()
	l, _ := surface(mut w).get_layout(e, true)!
	assert l.size.width == 50
	assert l.size.height == 25
}

fn test_measured_node_includes_border_and_padding() ! {
	mut a := setup_ui_test_app()
	mut w := a.world_mut()
	e := w.spawn(Node{
		align_self: .start
		border:     UiRect{px(2), px(6), px(4), px(8)}
		padding:    UiRect{px(3), px(5), px(7), px(11)}
	})
	w.insert(e, content_size_fixed(50, 25))!
	a.update()
	l, _ := surface(mut w).get_layout(e, true)!
	assert l.border.left == 2
	assert l.border.right == 6
	assert l.border.top == 4
	assert l.border.bottom == 8
	assert l.padding.left == 3
	assert l.padding.right == 5
	assert l.padding.top == 7
	assert l.padding.bottom == 11
	assert l.size.width == 66
	assert l.size.height == 55
	assert w.get[ComputedNode](e)?.padding_box().size() == math.vec2(58, 43)
	assert l.content_box_width() == 50
	assert l.content_box_height() == 25
}

fn test_measure_funcs_should_be_removed_on_content_size_clear() ! {
	mut a := setup_ui_test_app()
	mut w := a.world_mut()
	e := w.spawn(Node{
		align_self: .start
	})
	w.insert(e, content_size_fixed(50, 25))!
	a.update()
	n := surface(mut w).get(e)?
	assert surface(mut w).taffy.get_node_context(n.id) != none
	l, _ := surface(mut w).get_layout(e, true)!
	assert l.size == layout_dims(50, 25)
	mut cs := w.get_mut[ContentSize](e)?
	cs.get_mut().measure = none
	a.update()
	assert surface(mut w).taffy.get_node_context(n.id) == none
	l2, _ := surface(mut w).get_layout(e, true)!
	assert l2.size == layout_dims(0, 0)
}

fn test_measure_funcs_should_persist_until_cleared() ! {
	mut a := setup_ui_test_app()
	mut w := a.world_mut()
	e := w.spawn(Node{})
	w.insert(e, content_size_fixed(50, 25))!
	a.update()
	n := surface(mut w).get(e)?
	assert surface(mut w).taffy.get_node_context(n.id) != none
	w.insert(e, Node{})!
	a.update()
	assert surface(mut w).taffy.get_node_context(n.id) != none
	l, _ := surface(mut w).get_layout(e, true)!
	assert l.size == layout_dims(50, 25)
	mut cs := w.get_mut[ContentSize](e)?
	cs.get_mut().measure = none
	a.update()
	assert surface(mut w).taffy.get_node_context(n.id) == none
	l2, _ := surface(mut w).get_layout(e, true)!
	assert l2.size == layout_dims(0, 0)
}

fn test_ui_rounding_test() ! {
	mut a := setup_ui_test_app()
	mut w := a.world_mut()
	parent := w.spawn(Node{
		display:               .grid
		grid_template_columns: [repeated(2, [grid_min_content()])]
		margin:                ui_rect_all(px(4))
	})
	mut children := []ecs.Entity{}
	for _ in 0 .. 2 {
		c := w.spawn(Node{
			display: .grid
			width:   px(160)
			height:  px(160)
		})
		add_child(mut w, parent, c)
		children << c
	}
	// Bevy sweeps twelve reciprocals; three keep the test quick.
	for n in [3, 7, 13] {
		r := f32(1) / f32(n)
		mut s := 1 - r
		for s <= 5 {
			mut us := w.resource_mut[UiScale]()
			us.get_mut().scale = s
			a.update()
			mut width_sum := f32(0)
			for c in children {
				width_sum += w.get[ComputedNode](c)?.size.x
			}
			parent_width := w.get[ComputedNode](parent)?.size.x
			assert stdmath.abs(width_sum - parent_width) < 0.001
			assert stdmath.abs(width_sum - 320 * s) <= 1
			s += r
		}
	}
}

fn test_no_camera_ui() ! {
	mut a := app.App.new()
	a.add_plugins(UiPlugin{})
	mut w := a.world_mut()
	root := w.spawn(Node{
		width:  px(100)
		height: px(100)
	})
	child := w.spawn(Node{
		width:  px(50)
		height: px(50)
	})
	add_child(mut w, root, child)
	a.update()
	// Without a camera the target is 0×0 at scale 1; layout still runs.
	assert w.get[ComputedNode](root)?.size == math.vec2(100, 100)
	assert w.get[ComputedNode](child)?.size == math.vec2(50, 50)
}

fn test_no_viewport_node_leak_on_root_despawned() {
	mut a := setup_ui_test_app()
	mut w := a.world_mut()
	e := w.spawn(Node{})
	a.update()
	assert surface(mut w).root_count() == 1
	assert surface(mut w).total_count() == 2
	w.despawn(e)
	a.update()
	assert surface(mut w).root_count() == 0
	assert surface(mut w).total_count() == 0
}

fn test_no_viewport_node_leak_on_parented_root() {
	mut a := setup_ui_test_app()
	mut w := a.world_mut()
	r1 := w.spawn(Node{})
	r2 := w.spawn(Node{})
	a.update()
	assert surface(mut w).root_count() == 2
	assert surface(mut w).total_count() == 4
	add_child(mut w, r1, r2)
	a.update()
	assert surface(mut w).root_count() == 1
	assert surface(mut w).total_count() == 3
}

fn test_fixed_root_is_a_root_node() ! {
	mut a := setup_ui_test_app()
	mut w := a.world_mut()
	e := w.spawn(Node{})
	w.insert(e, FixedNode{})!
	a.update()
	n := surface(mut w).get(e)?
	vp := surface(mut w).root_entity_to_viewport_node[e.to_bits()] or { panic('no viewport') }
	assert n.viewport_id == vp
	assert surface(mut w).taffy.parent(n.id)? == vp
}

fn test_fixed_child_is_a_root_node() ! {
	mut a := setup_ui_test_app()
	mut w := a.world_mut()
	parent := w.spawn(Node{})
	fixed := w.spawn(Node{})
	w.insert(fixed, FixedNode{})!
	add_child(mut w, parent, fixed)
	a.update()
	s := surface(mut w)
	pn := s.get(parent)?
	fnode := s.get(fixed)?
	assert pn.viewport_id == s.root_entity_to_viewport_node[parent.to_bits()]
	assert s.parent(parent)? == pn.viewport_id
	assert fnode.viewport_id == s.root_entity_to_viewport_node[fixed.to_bits()]
	assert s.parent(fixed)? == fnode.viewport_id
	assert s.child_count(parent)! == 0
}

fn test_removing_node_from_ui_child_should_relayout_parent() ! {
	mut a := setup_ui_test_app()
	mut w := a.world_mut()
	root := w.spawn(Node{})
	child := w.spawn(Node{
		width:  px(50)
		height: px(30)
	})
	add_child(mut w, root, child)
	a.update()
	assert w.get[ComputedNode](root)?.size == math.vec2(50, 30)
	w.remove[Node](child)!
	a.update()
	assert w.get[ComputedNode](root)?.size == math.vec2(0, 0)
}

fn test_block_layouts_margins_collapse() ! {
	mut a := setup_ui_test_app()
	mut w := a.world_mut()
	na := w.spawn(Node{
		height: px(50)
		margin: UiRect{
			bottom: px(100)
		}
	})
	nb := w.spawn(Node{
		height: px(50)
		margin: UiRect{
			top: px(50)
		}
	})
	p := w.spawn(Node{
		display: .block
	})
	add_child(mut w, p, na)
	add_child(mut w, p, nb)
	a.update()
	a_bottom := 0.5 * w.get[ComputedNode](na)?.size.y + w.get[UiGlobalTransform](na)?.translation().y
	b_top := -0.5 * w.get[ComputedNode](nb)?.size.y + w.get[UiGlobalTransform](nb)?.translation().y
	assert stdmath.abs(b_top - a_bottom - 100) <= 1e-5
}

fn test_block_layouts_nested_margins_collapse() ! {
	mut a := setup_ui_test_app()
	mut w := a.world_mut()
	na := w.spawn(Node{
		height: px(50)
	})
	nested_child := w.spawn(Node{
		display: .block
		margin:  ui_rect_vertical(px(40))
	})
	nested := w.spawn(Node{
		display: .block
	})
	add_child(mut w, nested, nested_child)
	nb := w.spawn(Node{
		height: px(50)
	})
	p := w.spawn(Node{
		display: .block
	})
	add_child(mut w, p, na)
	add_child(mut w, p, nested)
	add_child(mut w, p, nb)
	a.update()
	a_bottom := 0.5 * w.get[ComputedNode](na)?.size.y + w.get[UiGlobalTransform](na)?.translation().y
	b_top := -0.5 * w.get[ComputedNode](nb)?.size.y + w.get[UiGlobalTransform](nb)?.translation().y
	assert stdmath.abs(b_top - a_bottom - 40) <= 1e-5
}

fn test_move_child_by_parent_scroll_position() ! {
	mut a := setup_ui_test_app()
	mut w := a.world_mut()
	parent := w.spawn(Node{
		width:    px(100)
		height:   px(100)
		overflow: Overflow{.scroll, .scroll}
	})
	child := w.spawn(Node{
		min_width:  px(200)
		min_height: px(200)
	})
	add_child(mut w, parent, child)
	a.update()
	mut sp := w.get_mut[ScrollPosition](parent)?
	sp.get_mut().offset = math.vec2(50, 100)
	a.update()
	assert w.get[UiGlobalTransform](child)?.translation() == math.vec2(50, 0)
}

fn test_move_node_with_uitransform() ! {
	mut a := setup_ui_test_app()
	mut w := a.world_mut()
	e := w.spawn(Node{
		width:  px(100)
		height: px(100)
	})
	a.update()
	assert w.get[UiGlobalTransform](e)?.translation() == math.vec2(50, 50)
	w.insert(e, UiTransform{
		translation: Val2{px(25), percent(50)}
	})!
	a.update()
	assert w.get[UiGlobalTransform](e)?.translation() == math.vec2(75, 100)
}

fn test_rem_sized_node_is_rem_sized() ! {
	mut a := setup_ui_test_app()
	mut w := a.world_mut()
	e := w.spawn(Node{
		width:  rem(2)
		height: rem(3)
	})
	a.update()
	assert w.get[ComputedNode](e)?.size == math.vec2(2 * default_rem_size_px, 3 * default_rem_size_px)
	mut rs := w.resource_mut[text.RemSize]()
	rs.get_mut().size = 10
	a.update()
	assert w.get[ComputedNode](e)?.size == math.vec2(20, 30)
}

fn test_ui_target_camera_propagation() ! {
	mut a := setup_ui_test_app()
	mut w := a.world_mut()
	cam2 := w.spawn(camera.Camera{
		order:    -1
		computed: camera.ComputedCameraValues{
			target_info: camera.RenderTargetInfo{
				physical_size: math.UVec2{200, 200}
				scale_factor:  2
			}
		}
	})
	root := w.spawn(Node{
		width:  percent(100)
		height: percent(100)
	})
	child := w.spawn(Node{
		width: px(10)
	})
	add_child(mut w, root, child)
	a.update()
	assert w.get[ComputedUiRenderTargetInfo](child)?.physical_size == math.UVec2{target_width, target_height}
	assert w.get[ComputedNode](root)?.size == math.vec2(f32(target_width), f32(target_height))
	w.insert(root, UiTargetCamera{cam2})!
	a.update()
	assert w.get[ComputedUiTargetCamera](child)?.camera? == cam2
	info := w.get[ComputedUiRenderTargetInfo](child)?
	assert info.scale_factor == 2
	assert info.physical_size == math.UVec2{200, 200}
	assert w.get[ComputedNode](root)?.size == math.vec2(200, 200)
	assert w.get[ComputedNode](child)?.size.x == 20
	assert w.get[ComputedNode](child)?.inverse_scale_factor == 0.5
}

fn test_clipping_from_overflow() ! {
	mut a := setup_ui_test_app()
	mut w := a.world_mut()
	parent := w.spawn(Node{
		width:    px(100)
		height:   px(100)
		overflow: overflow_clip()
	})
	child := w.spawn(Node{
		width:  px(200)
		height: px(50)
	})
	add_child(mut w, parent, child)
	a.update()
	assert w.get[CalculatedClip](parent) == none
	clip := w.get[CalculatedClip](child)?
	assert clip.rects.len == 1
	assert clip.contains_point(math.vec2(10, 10))
	assert !clip.contains_point(math.vec2(150, 10))
	// Visible overflow removes the clip again.
	mut n := w.get_mut[Node](parent)?
	n.get_mut().overflow = Overflow{}
	a.update()
	assert w.get[CalculatedClip](child) == none
}

fn layout_dims(w f32, h f32) layout.Size {
	return layout.Size{w, h}
}

// Ghost node tests

fn compare_taffy_children(mut w ecs.World, parent ecs.Entity, children []ecs.Entity) bool {
	s := surface(mut w)
	got := s.taffy.children(s.entity_to_taffy[parent.to_bits()].id) or { return false }
	return got == children.map(s.entity_to_taffy[it.to_bits()].id)
}

fn taffy_parent_is(mut w ecs.World, child ecs.Entity, parent ?ecs.Entity) bool {
	s := surface(mut w)
	got := s.taffy.parent(s.entity_to_taffy[child.to_bits()].id)
	if p := parent {
		g := got or { return false }
		return g == s.entity_to_taffy[p.to_bits()].id
	}
	return got == none
}

fn spawn_ghost(mut w ecs.World, children []ecs.Entity) ecs.Entity {
	g := w.spawn(GhostNode{})
	for c in children {
		add_child(mut w, g, c)
	}
	return g
}

fn test_unparenting_ghost_child_should_unparent_taffy_child() ! {
	mut a := setup_ui_test_app()
	mut w := a.world_mut()
	child := w.spawn(Node{})
	ghost := spawn_ghost(mut w, [child])
	root := w.spawn(Node{})
	add_child(mut w, root, ghost)
	a.update()
	assert compare_taffy_children(mut w, root, [child])
	assert taffy_parent_is(mut w, child, root)
	assert !surface(mut w).is_root(child)
	w.remove[ecs.ChildOf](child)!
	a.update()
	assert compare_taffy_children(mut w, root, [])
	vp := surface(mut w).root_entity_to_viewport_node[child.to_bits()] or {
		panic('detached child should become a UI root')
	}
	assert surface(mut w).parent(child)? == vp
}

fn test_adding_intermediate_ghost_node_attaches_taffy_nodes() ! {
	mut a := setup_ui_test_app()
	mut w := a.world_mut()
	child := w.spawn(Node{})
	mid := w.spawn_empty()
	add_child(mut w, mid, child)
	root := w.spawn(Node{})
	add_child(mut w, root, mid)
	a.update()
	assert compare_taffy_children(mut w, root, [])
	assert taffy_parent_is(mut w, child, none)
	w.insert(mid, GhostNode{})!
	a.update()
	assert compare_taffy_children(mut w, root, [child])
	assert taffy_parent_is(mut w, child, root)
}

fn test_ghosts_and_fixed_nodes_attach_and_detach() ! {
	mut a := setup_ui_test_app()
	mut w := a.world_mut()
	fixed := w.spawn(Node{})
	w.insert(fixed, FixedNode{})!
	ghost1 := spawn_ghost(mut w, [fixed])
	a.update()
	assert surface(mut w).is_root(fixed)
	assert surface(mut w).total_count() == 2
	spawn_ghost(mut w, [ghost1])
	a.update()
	assert surface(mut w).is_root(fixed)
	assert surface(mut w).total_count() == 2
	fixed2 := w.spawn(Node{})
	w.insert(fixed2, FixedNode{})!
	spawn_ghost(mut w, [fixed2])
	a.update()
	assert surface(mut w).is_root(fixed)
	assert surface(mut w).is_root(fixed2)
	assert surface(mut w).total_count() == 4
	w.remove[ecs.ChildOf](fixed)!
	w.remove[ecs.ChildOf](fixed2)!
	a.update()
	assert surface(mut w).is_root(fixed)
	assert surface(mut w).is_root(fixed2)
	assert surface(mut w).total_count() == 4
}

fn test_fixed_ghost_child_is_a_root_node() ! {
	mut a := setup_ui_test_app()
	mut w := a.world_mut()
	fixed := w.spawn(Node{})
	w.insert(fixed, FixedNode{})!
	child := w.spawn(Node{})
	ghost := spawn_ghost(mut w, [fixed, child])
	root := w.spawn(Node{})
	add_child(mut w, root, ghost)
	a.update()
	s := surface(mut w)
	fixed_node := s.get(fixed)?
	child_node := s.get(child)?
	root_node := s.get(root)?
	assert s.root_count() == 2
	assert s.total_count() == 5
	assert fixed_node.viewport_id == s.root_entity_to_viewport_node[fixed.to_bits()]
	assert root_node.viewport_id == s.root_entity_to_viewport_node[root.to_bits()]
	assert s.parent(fixed)? == fixed_node.viewport_id
	assert s.parent(child)? == root_node.id
	assert s.child_count(fixed)! == 0
	assert s.child_count(root)! == 1
	assert s.taffy.children(root_node.id)! == [layout.NodeId(child_node.id)]
}

fn test_unghost_ghost_node_with_fixed_and_normal_children() ! {
	mut a := setup_ui_test_app()
	mut w := a.world_mut()
	fixed := w.spawn(Node{})
	w.insert(fixed, FixedNode{})!
	child := w.spawn(Node{})
	ghost := spawn_ghost(mut w, [fixed, child])
	a.update()
	assert surface(mut w).is_root(fixed)
	assert surface(mut w).is_root(child)
	w.remove[GhostNode](ghost)!
	w.insert(ghost, Node{})!
	a.update()
	assert surface(mut w).is_root(fixed)
	assert !surface(mut w).is_root(child)
}

fn test_removing_and_replacing_intermediate_ghost_should_relayout_parent() ! {
	mut a := setup_ui_test_app()
	mut w := a.world_mut()
	child := w.spawn(Node{
		width:  px(50)
		height: px(30)
	})
	ghost := spawn_ghost(mut w, [child])
	root := w.spawn(Node{})
	add_child(mut w, root, ghost)
	a.update()
	w.remove[GhostNode](ghost)!
	a.update()
	assert w.get[ComputedNode](root)?.size == math.vec2(0, 0)
	w.insert(ghost, GhostNode{})!
	a.update()
	assert w.get[ComputedNode](root)?.size == math.vec2(50, 30)
}
