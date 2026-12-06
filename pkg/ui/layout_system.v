module ui

import math as stdmath
import volery.pkg.text
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.window

// The UI layout systems, ported from Bevy 0.20 `bevy_ui/src/layout/mod.rs`
// (`ui_layout_system`) and `bevy_ui/src/update.rs` (`propagate_ui_target_cameras`).
// They are exclusive systems working through component ids, like
// `transform.PropagateTransforms`.

// PropagateUiTargetCameras sets `ComputedUiTargetCamera` and
// `ComputedUiRenderTargetInfo` on every UI root from its `UiTargetCamera` (or the
// default UI camera) and propagates them to its descendants (Bevy's
// `propagate_ui_target_cameras` plus `HierarchyPropagatePlugin`).
pub struct PropagateUiTargetCameras {
mut:
	world ecs.WorldAccess
}

fn (mut s PropagateUiTargetCameras) run() ! {
	mut w := s.world.get_mut()
	ids := ui_ids(mut w)
	cam_id := w.register_component[camera.Camera]()
	target_id := w.register_component[UiTargetCamera]()
	ct_id := w.register_component[ComputedUiTargetCamera]()
	info_id := w.register_component[ComputedUiRenderTargetInfo]()
	default_marker := w.register_component[IsDefaultUiCamera]()
	rt_id := w.register_component[camera.RenderTarget]()
	primary_id := w.register_component[window.PrimaryWindow]()
	ui_scale := if r := w.get_resource[UiScale]() { r.scale } else { f32(1) }
	default_camera := default_ui_camera(w, cam_id, default_marker, rt_id, primary_id)

	for root in ui_root_nodes(w, ids) {
		mut cam := default_camera
		if p := w.get_by_id(root, target_id) {
			cam = unsafe { &UiTargetCamera(p) }.entity
		}
		mut info := ComputedUiRenderTargetInfo{
			scale_factor: 1
		}
		if c := cam {
			if p := w.get_by_id(c, cam_id) {
				cm := unsafe { &camera.Camera(p) }
				info.scale_factor = (cm.target_scaling_factor() or { 1 }) * ui_scale
				info.physical_size = cm.physical_viewport_size() or { math.UVec2{} }
			}
		}
		propagate_target(mut w, root, ComputedUiTargetCamera{cam}, info, ct_id, info_id)
	}
}

// default_ui_camera is the camera marked `IsDefaultUiCamera`, else the camera with
// the highest order (then entity) rendering to the primary window.
fn default_ui_camera(w &ecs.World, cam_id ecs.ComponentId, marker_id ecs.ComponentId, rt_id ecs.ComponentId, primary_id ecs.ComponentId) ?ecs.Entity {
	marked := w.entities_with_id(marker_id).filter(has(w, it, cam_id))
	if marked.len == 1 {
		return marked[0]
	}
	if marked.len > 1 {
		eprintln('ui: two or more entities with IsDefaultUiCamera found when only one camera with this marker is allowed')
	}
	mut best := ?ecs.Entity(none)
	mut best_order := 0
	for e in w.entities_with_id(cam_id) {
		rt := if p := w.get_by_id(e, rt_id) {
			*unsafe { &camera.RenderTarget(p) }
		} else {
			camera.RenderTarget{}
		}
		if rt.kind != .window {
			continue
		}
		if win := rt.window {
			if !has(w, win, primary_id) {
				continue
			}
		}
		order := unsafe { &camera.Camera(w.get_by_id(e, cam_id) or { continue }) }.order
		if b := best {
			if order < best_order || (order == best_order && e.to_bits() < b.to_bits()) {
				continue
			}
		}
		best = e
		best_order = order
	}
	return best
}

fn propagate_target(mut w ecs.World, e ecs.Entity, ct ComputedUiTargetCamera, info ComputedUiRenderTargetInfo, ct_id ecs.ComponentId, info_id ecs.ComponentId) {
	if p := w.get_by_id(e, ct_id) {
		old := unsafe { &ComputedUiTargetCamera(p) }
		if old.camera != ct.camera {
			if q := w.get_mut_by_id(e, ct_id) {
				unsafe {
					*(&ComputedUiTargetCamera(q)) = ct
				}
			}
		}
	} else {
		mut v := ct
		w.insert_by_id(e, ct_id, &v) or {}
	}
	if p := w.get_by_id(e, info_id) {
		old := unsafe { &ComputedUiRenderTargetInfo(p) }
		if old.scale_factor != info.scale_factor || old.physical_size != info.physical_size {
			if q := w.get_mut_by_id(e, info_id) {
				unsafe {
					*(&ComputedUiRenderTargetInfo(q)) = info
				}
			}
		}
	} else {
		mut v := info
		w.insert_by_id(e, info_id, &v) or {}
	}
	for c in w.children(e) {
		propagate_target(mut w, c, ct, info, ct_id, info_id)
	}
}

// UiLayoutSystem syncs nodes to the layout tree, computes layout for every UI root
// and writes `ComputedNode` and `UiGlobalTransform` (Bevy's `ui_layout_system`).
pub struct UiLayoutSystem {
mut:
	world ecs.WorldAccess
	last  u32
	ran   bool
}

struct GeometryIds {
	computed      ecs.ComponentId
	ui_transform  ecs.ComponentId
	global        ecs.ComponentId
	node          ecs.ComponentId
	em            ecs.ComponentId
	layout_config ecs.ComponentId
	outline       ecs.ComponentId
	scroll        ecs.ComponentId
	ignore_scroll ecs.ComponentId
	fixed         ecs.ComponentId
}

fn (mut s UiLayoutSystem) run() ! {
	mut w := s.world.get_mut()
	this := w.change_tick()
	last := s.last
	first := !s.ran
	s.ran = true
	s.last = this
	ids := ui_ids(mut w)
	content_id := w.register_component[ContentSize]()
	info_id := w.register_component[ComputedUiRenderTargetInfo]()
	em_id := w.register_component[EmSize]()
	g := GeometryIds{
		computed:      w.register_component[ComputedNode]()
		ui_transform:  w.register_component[UiTransform]()
		global:        w.register_component[UiGlobalTransform]()
		node:          ids.node
		em:            em_id
		layout_config: w.register_component[LayoutConfig]()
		outline:       w.register_component[Outline]()
		scroll:        w.register_component[ScrollPosition]()
		ignore_scroll: w.register_component[IgnoreScroll]()
		fixed:         ids.fixed
	}
	if !w.contains_resource[UiSurface]() {
		w.init_resource[UiSurface]()
	}
	rem_size := if r := w.get_resource[text.RemSize]() { r.size } else { default_rem_size_px }
	mut rem_changed := first
	if t := w.resource_ticks[text.RemSize]() {
		rem_changed = rem_changed || t.is_changed(last, this)
	}
	mut surf := w.resource_ptr[UiSurface]()

	// Sync Node and ContentSize to the layout tree
	nodes := w.entities_with_id(ids.node)
	for e in nodes {
		content_changed := component_changed(w, last, this, first, e, content_id)
		if !(component_changed(w, last, this, first, e, ids.node) || content_changed || component_changed(w, last, this, first, e, info_id) || rem_changed
			|| component_changed(w, last, this, first, e, em_id)) {
			continue
		}
		node := unsafe { &Node(w.get_by_id(e, ids.node) or { continue }) }
		info := if p := w.get_by_id(e, info_id) {
			*unsafe { &ComputedUiRenderTargetInfo(p) }
		} else {
			ComputedUiRenderTargetInfo{}
		}
		em_size := if p := w.get_by_id(e, em_id) {
			unsafe { &EmSize(p) }.size
		} else {
			default_rem_size_px
		}
		ctx := LayoutContext{
			scale_factor:  info.scale_factor
			physical_size: math.vec2(f32(info.physical_size.x), f32(info.physical_size.y))
			em_size:       em_size
			rem_size:      rem_size
		}
		mut measure := ?NodeMeasure(none)
		if content_changed {
			if p := w.get_by_id(e, content_id) {
				measure = unsafe { &ContentSize(p) }.measure
			}
			if measure == none {
				surf.try_remove_node_context(e)
			}
		}
		surf.upsert_node(&ctx, e, node, measure)
	}

	// Remove the nodes of entities that are gone or no longer UI nodes
	mut removed := []ecs.Entity{}
	for bits, _ in surf.entity_to_taffy {
		e := ecs.Entity.from_bits(bits)
		if !w.contains(e) || !has(w, e, ids.node) {
			removed << e
		}
	}
	surf.remove_entities(removed)

	// Lay out every root (and fixed node, which is a root of its own)
	mut roots := ui_root_nodes(w, ids)
	for e in w.entities_with_id(ids.fixed) {
		if _ := w.parent(e) {
			roots << e
		}
	}
	for root in roots {
		update_children_recursively(mut surf, w, ids, root)
		info := if p := w.get_by_id(root, info_id) {
			*unsafe { &ComputedUiRenderTargetInfo(p) }
		} else {
			eprintln('ui: UI root ${root} not found')
			continue
		}
		surf.compute_layout(root, info.physical_size)
		update_uinode_geometry_recursive(mut w, g, ids, root, root, mut surf, true, math.vec2(f32(info.physical_size.x),
			f32(info.physical_size.y)), math.affine2_identity, 1 / info.scale_factor,
			math.vec2(0, 0), math.vec2(0, 0), rem_size)
	}
}

fn update_children_recursively(mut surface UiSurface, w &ecs.World, ids UiIds, e ecs.Entity) {
	children := ui_children(w, ids, e).filter(!has(w, it, ids.fixed))
	if surface.is_node(e) {
		surface.update_children(e, children)
	}
	for c in children {
		update_children_recursively(mut surface, w, ids, c)
	}
}

fn update_uinode_geometry_recursive(mut w ecs.World, g GeometryIds, ids UiIds, root ecs.Entity, e ecs.Entity, mut surface UiSurface, inherited_use_rounding bool, target_size math.Vec2, inherited_transform_in math.Affine2, inverse_target_scale_factor f32, parent_size math.Vec2, parent_scroll_position math.Vec2, rem_size f32) {
	if has(w, e, g.fixed) && root != e {
		return
	}
	cp := w.get_by_id(e, g.computed) or { return }
	np := w.get_by_id(e, g.node) or { return }
	node := unsafe { &Node(np) }
	mut use_rounding := inherited_use_rounding
	if p := w.get_by_id(e, g.layout_config) {
		use_rounding = unsafe { &LayoutConfig(p) }.use_rounding
	}
	l, unrounded_size := surface.get_layout(e, use_rounding) or { return }
	layout_size := math.vec2(l.size.width, l.size.height)
	layout_location := math.vec2(l.location.x, l.location.y)

	// IgnoreScroll makes the parent's scroll position ignored per axis.
	mut effective_parent_scroll := parent_scroll_position
	if p := w.get_by_id(e, g.ignore_scroll) {
		ig := unsafe { &IgnoreScroll(p) }
		effective_parent_scroll = math.vec2(if ig.x { f32(0) } else { parent_scroll_position.x },
			if ig.y { f32(0) } else { parent_scroll_position.y })
	}
	// The centre of the node relative to its parent's centre.
	local_center := layout_location - effective_parent_scroll + (layout_size - parent_size) * math.vec2(0.5,
		0.5)

	old := *unsafe { &ComputedNode(cp) }
	mut n := old
	n.size = layout_size
	n.unrounded_size = unrounded_size
	n.inverse_scale_factor = inverse_target_scale_factor
	n.content_size = math.vec2(l.scrollable_overflow_rect.right, l.scrollable_overflow_rect.bottom)
	n.border = BorderRect{math.vec2(l.border.left, l.border.top), math.vec2(l.border.right, l.border.bottom)}
	n.padding = BorderRect{math.vec2(l.padding.left, l.padding.top), math.vec2(l.padding.right, l.padding.bottom)}
	em_size := if p := w.get_by_id(e, g.em) {
		unsafe { &EmSize(p) }.size
	} else {
		default_rem_size_px
	}
	n.em_size = em_size
	n.rem_size = rem_size
	scale_factor := 1 / inverse_target_scale_factor

	// The node's new global transform
	mut inherited_transform := inherited_transform_in
	ut := if p := w.get_by_id(e, g.ui_transform) {
		*unsafe { &UiTransform(p) }
	} else {
		UiTransform{}
	}
	mut local_transform := ut.compute_affine(scale_factor, layout_size, target_size, em_size,
		rem_size)
	local_transform.translation = local_transform.translation + local_center
	inherited_transform = inherited_transform * local_transform
	if gp := w.get_by_id(e, g.global) {
		if unsafe { &UiGlobalTransform(gp) }.affine != inherited_transform {
			if q := w.get_mut_by_id(e, g.global) {
				unsafe {
					*(&UiGlobalTransform(q)) = UiGlobalTransform{inherited_transform}
				}
			}
		}
	}

	n.border_radius = node.border_radius.resolve(scale_factor, n.size, target_size, em_size,
		rem_size)

	if p := w.get_by_id(e, g.outline) {
		outline := unsafe { &Outline(p) }
		n.outline_width = if node.display != .none {
			max_f32_(outline.width.resolve(scale_factor, n.size.x, target_size, em_size, rem_size) or {
				0
			}, 0)
		} else {
			0
		}
		// Clamp offsets to at least the length of the node's shorter side
		n.outline_offset = max_f32_(outline.offset.resolve(scale_factor, n.size.x, target_size,
			em_size, rem_size) or { 0 }, -0.5 * min_f32(n.size.x, n.size.y))
	} else {
		n.outline_width = 0
		n.outline_offset = 0
	}
	n.scrollbar_size = math.vec2(l.scrollbar_size.width, l.scrollbar_size.height)

	mut scroll_position := math.vec2(0, 0)
	if p := w.get_by_id(e, g.scroll) {
		sp := unsafe { &ScrollPosition(p) }.offset
		scroll_position = math.vec2(if node.overflow.x == .scroll {
			sp.x * scale_factor
		} else {
			f32(0)
		}, if node.overflow.y == .scroll { sp.y * scale_factor } else { f32(0) })
	}
	clamped := math.vec2(clamp_f32(scroll_position.x, 0, l.scroll_width()), clamp_f32(scroll_position.y,
		0, l.scroll_height()))
	physical_scroll_position := math.vec2(f32(stdmath.floor(clamped.x)), f32(stdmath.floor(clamped.y)))
	n.scroll_position = physical_scroll_position

	if n != old {
		if q := w.get_mut_by_id(e, g.computed) {
			unsafe {
				*(&ComputedNode(q)) = n
			}
		}
	}

	for child in ui_children(w, ids, e) {
		update_uinode_geometry_recursive(mut w, g, ids, root, child, mut surface, use_rounding,
			target_size, inherited_transform, inverse_target_scale_factor, layout_size,
			physical_scroll_position, rem_size)
	}
}

// component_changed reports whether component `id` of `e` changed since the
// system's last run (everything counts on its first run). A plain function:
// these systems run every frame, and a capturing closure per run would use
// up the web's fixed closure pool.
fn component_changed(w &ecs.World, last u32, this u32, first bool, e ecs.Entity, id ecs.ComponentId) bool {
	if first {
		return true
	}
	t := w.ticks_by_id(e, id) or { return false }
	return t.is_changed(last, this)
}
