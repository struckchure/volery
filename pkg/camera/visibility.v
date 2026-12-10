module camera

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.transform
import volery.pkg.window

// Visibility and CPU culling (Bevy's `visibility/mod.rs`). The systems are
// exclusive and work through component ids, as `volery.transform` does:
// generic world calls from helpers in other modules miscompile on the
// pinned V (spikes/v_capabilities).

// Visibility is an entity's own visibility (Bevy's `Visibility`); it
// requires `InheritedVisibility` and `ViewVisibility`.
pub enum Visibility as u8 {
	inherited
	hidden
	visible
}

// required returns the components `Visibility` requires.
pub fn (v Visibility) required() []ecs.Required {
	return [ecs.require(InheritedVisibility{}), ecs.require(ViewVisibility{})]
}

// toggle_inherited_visible swaps `inherited` and `visible`.
pub fn (mut v Visibility) toggle_inherited_visible() {
	v = match v {
		.inherited { Visibility.visible }
		.visible { Visibility.inherited }
		else { v }
	}
}

// toggle_inherited_hidden swaps `inherited` and `hidden`.
pub fn (mut v Visibility) toggle_inherited_hidden() {
	v = match v {
		.inherited { Visibility.hidden }
		.hidden { Visibility.inherited }
		else { v }
	}
}

// toggle_visible_hidden swaps `visible` and `hidden`.
pub fn (mut v Visibility) toggle_visible_hidden() {
	v = match v {
		.visible { Visibility.hidden }
		.hidden { Visibility.visible }
		else { v }
	}
}

// InheritedVisibility is whether an entity is visible in the hierarchy
// (Bevy's `InheritedVisibility`), set by `VisibilityPropagate`.
pub struct InheritedVisibility {
pub:
	visible bool
}

// get reports whether the entity is visible in the hierarchy.
pub fn (v InheritedVisibility) get() bool {
	return v.visible
}

// ViewVisibility is whether any view sees the entity this frame (Bevy's
// `ViewVisibility`): bit 0 this frame, bit 1 the previous frame, so an
// entity that stays visible is not marked changed.
pub struct ViewVisibility {
pub mut:
	bits u8
}

// view_visibility_hidden is `ViewVisibility::HIDDEN`.
pub const view_visibility_hidden = ViewVisibility{0b00}
// view_visibility_visible is `ViewVisibility::VISIBLE`.
pub const view_visibility_visible = ViewVisibility{0b11}

// get reports whether a view saw the entity this frame.
pub fn (v ViewVisibility) get() bool {
	return v.bits & 1 != 0
}

fn (v ViewVisibility) was_visible_now_hidden() bool {
	return v.bits & 0b11 == 0b10
}

// set_visible marks the entity visible this frame, marking the component
// changed only when it was hidden the previous frame (Bevy's
// `SetViewVisibility::set_visible`).
pub fn set_visible(mut m ecs.Mut[ViewVisibility]) {
	cur := m.get().bits
	if cur & 1 == 0 {
		if cur & 2 != 0 {
			mut b := m.bypass()
			b.bits |= 1
		} else {
			mut g := m.get_mut()
			g.bits |= 1
		}
	}
}

// NoFrustumCulling opts an entity out of frustum culling.
pub struct NoFrustumCulling {}

// NoCpuCulling opts an entity or a view out of CPU culling (Bevy's
// `NoCpuCulling`).
pub struct NoCpuCulling {}

// VisibilityClass lists the renderable classes an entity belongs to
// (Bevy's `VisibilityClass`, `TypeId`s); ids come from
// `visibility_class_id[K]()`.
pub struct VisibilityClass {
pub mut:
	ids []int
}

// visibility_class_id returns the class id of type `K`.
pub fn visibility_class_id[K]() int {
	return typeof[K]().idx
}

// add_visibility_class adds class `K` to the entity's `VisibilityClass`;
// call it from a component's `on_add` hook (Bevy's
// `add_visibility_class::<C>`).
pub fn add_visibility_class[K](mut dw ecs.DeferredWorld, ctx ecs.HookContext) {
	class := visibility_class_id[K]()
	mut cmds := dw.commands()
	cmds.entity(ctx.entity).queue_command(AddVisibilityClass{class})
}

// AddVisibilityClass and AddRenderable are entity commands (records, not
// closures: they run once per mesh entity, and on wasm32 every live closure
// holds a slot of a fixed pool).
struct AddVisibilityClass {
	class int
}

fn (c AddVisibilityClass) apply(e ecs.Entity, mut w ecs.World) ! {
	push_class(mut w, e, c.class)!
}

struct AddRenderable {
	class int
}

fn (c AddRenderable) apply(e ecs.Entity, mut w ecs.World) ! {
	v_id := w.register_component[Visibility]()
	if _ := w.get_by_id(e, v_id) {
	} else {
		w.insert(e, Visibility.inherited)!
	}
	push_class(mut w, e, c.class)!
}

fn push_class(mut w ecs.World, e ecs.Entity, class int) ! {
	// Resolve the concrete type in its defining module. Lookup, dynamic
	// insertion and culling all use this same registered component id.
	id := w.register_component[VisibilityClass]()
	if p := w.get_mut_by_id(e, id) {
		mut vc := unsafe { &VisibilityClass(p) }
		if class !in vc.ids {
			vc.ids << class
		}
		return
	}
	// Keep hook insertion on the registered concrete id, with no generic
	// inference boundary for an enclosing on-add component such as Frustum.
	value := VisibilityClass{[class]}
	w.insert_by_id(e, id, &value)!
}

// VisibleEntities lists, per class, the entities a view sees (Bevy's
// `VisibleEntities`).
pub struct VisibleEntities {
pub mut:
	entities map[int][]ecs.Entity
}

// get returns the visible entities of class `class`.
pub fn (v &VisibleEntities) get(class int) []ecs.Entity {
	return v.entities[class] or { []ecs.Entity{} }
}

// len returns how many entities of class `class` are visible.
pub fn (v &VisibleEntities) len(class int) int {
	return v.get(class).len
}

// push adds `e` to class `class`.
pub fn (mut v VisibleEntities) push(e ecs.Entity, class int) {
	mut l := v.entities[class] or { []ecs.Entity{} }
	l << e
	v.entities[class] = l
}

// clear_all empties every class.
pub fn (mut v VisibleEntities) clear_all() {
	for k, _ in v.entities {
		v.entities[k] = []ecs.Entity{}
	}
}

// VisibilitySystems are Bevy's visibility sets in `PostUpdate`.
pub enum VisibilitySystems {
	calculate_bounds
	update_frusta
	visibility_propagate
	check_visibility
	mark_newly_hidden_entities_invisible
}

// CameraUpdateSystems holds `camera_system` (Bevy's
// `CameraUpdateSystems`).
pub enum CameraUpdateSystems {
	camera_update
}

fn vset(s VisibilitySystems) ecs.SystemSet {
	return ecs.set(s)
}

// VisibilityPropagate computes `InheritedVisibility` down `ChildOf` (Bevy's
// `visibility_propagate_system`): entities whose `Visibility` or `ChildOf`
// changed, and entities that lost their parent.
pub struct VisibilityPropagate {
mut:
	world ecs.WorldAccess
	last  u32
	ran   bool
}

fn (mut s VisibilityPropagate) run() ! {
	mut w := s.world.get_mut()
	this := w.change_tick()
	last := s.last
	first := !s.ran
	s.ran = true
	s.last = this
	v_id := w.register_component[Visibility]()
	iv_id := w.register_component[InheritedVisibility]()
	c_id := w.register_component[ecs.ChildOf]()
	for e in w.entities_with_id(v_id) {
		if _ := w.get_by_id(e, iv_id) {
		} else {
			continue
		}
		mut hit := first
		if !hit {
			if t := w.ticks_by_id(e, v_id) {
				hit = t.is_changed(last, this)
			}
		}
		if !hit {
			if t := w.ticks_by_id(e, c_id) {
				hit = t.is_changed(last, this)
			}
		}
		if !hit {
			continue
		}
		vis := unsafe { *(&Visibility(w.get_by_id(e, v_id) or { continue })) }
		is_visible := match vis {
			.visible {
				true
			}
			.hidden {
				false
			}
			.inherited {
				parent_visible(w, e, iv_id)
			}
		}
		set_inherited(mut w, e, is_visible, v_id, iv_id)
	}
	for e in w.removed[ecs.ChildOf]() {
		if !w.contains(e) {
			continue
		}
		vp := w.get_by_id(e, v_id) or { continue }
		if _ := w.get_by_id(e, iv_id) {
		} else {
			continue
		}
		vis := unsafe { *(&Visibility(vp)) }
		set_inherited(mut w, e, vis != .hidden, v_id, iv_id)
	}
}

fn parent_visible(w &ecs.World, e ecs.Entity, iv_id ecs.ComponentId) bool {
	p := w.parent(e) or { return true }
	ip := w.get_by_id(p, iv_id) or { return true }
	return unsafe { (&InheritedVisibility(ip)).visible }
}

fn set_inherited(mut w ecs.World, e ecs.Entity, is_visible bool, v_id ecs.ComponentId, iv_id ecs.ComponentId) {
	mut visited := map[u64]bool{}
	propagate_inherited(mut w, e, is_visible, v_id, iv_id, mut visited)
}

fn propagate_inherited(mut w ecs.World, e ecs.Entity, is_visible bool, v_id ecs.ComponentId, iv_id ecs.ComponentId, mut visited map[u64]bool) {
	key := e.to_bits()
	if key in visited {
		return
	}
	visited[key] = true
	p := w.get_by_id(e, iv_id) or { return }
	if unsafe { (&InheritedVisibility(p)).visible } != is_visible {
		mp := w.get_mut_by_id(e, iv_id) or { return }
		unsafe {
			*(&InheritedVisibility(mp)) = InheritedVisibility{is_visible}
		}
	}
	// A dirty ancestor can gain a default-false InheritedVisibility while
	// existing children are visible. Skip redundant writes, not propagation.
	for c in w.children(e) {
		vp := w.get_by_id(c, v_id) or { continue }
		vis := unsafe { *(&Visibility(vp)) }
		child_visible := match vis {
			.visible { true }
			.hidden { false }
			.inherited { is_visible }
		}
		propagate_inherited(mut w, c, child_visible, v_id, iv_id, mut visited)
	}
}

// ResetViewVisibility moves each `ViewVisibility` to "hidden this frame",
// keeping last frame's bit, without marking it changed.
pub struct ResetViewVisibility {
mut:
	world ecs.WorldAccess
}

fn (mut s ResetViewVisibility) run() ! {
	mut w := s.world.get_mut()
	vv_id := w.register_component[ViewVisibility]()
	ncc_id := w.register_component[NoCpuCulling]()
	for e in w.entities_with_id(vv_id) {
		if _ := w.get_by_id(e, ncc_id) {
			continue
		}
		p := w.get_by_id(e, vv_id) or { continue }
		mut v := unsafe { &ViewVisibility(p) }
		v.bits = (v.bits & 1) << 1
	}
}

// CheckVisibility culls entities against each active camera's frustum
// and render layers (Bevy's `check_visibility_cpu_culling`): a sphere test,
// then an oriented-box test, near plane included and far plane excluded.
pub struct CheckVisibility {
mut:
	world ecs.WorldAccess
}

struct CullIds {
	vv   ecs.ComponentId
	iv   ecs.ComponentId
	vc   ecs.ComponentId
	rl   ecs.ComponentId
	aabb ecs.ComponentId
	sph  ecs.ComponentId
	gt   ecs.ComponentId
	nfc  ecs.ComponentId
	ncc  ecs.ComponentId
	vr   ecs.ComponentId
}

fn (mut s CheckVisibility) run() ! {
	mut w := s.world.get_mut()
	cam_id := w.register_component[Camera]()
	ve_id := w.register_component[VisibleEntities]()
	fr_id := w.register_component[Frustum]()
	ids := CullIds{
		vv:   w.register_component[ViewVisibility]()
		iv:   w.register_component[InheritedVisibility]()
		vc:   w.register_component[VisibilityClass]()
		rl:   w.register_component[RenderLayers]()
		aabb: w.register_component[Aabb]()
		sph:  w.register_component[Sphere]()
		gt:   w.register_component[transform.GlobalTransform]()
		nfc:  w.register_component[NoFrustumCulling]()
		ncc:  w.register_component[NoCpuCulling]()
		vr:   w.register_component[VisibilityRange]()
	}
	ranges := w.get_resource[VisibleEntityRanges]() or { &VisibleEntityRanges{} }
	for view in w.entities_with_id(cam_id) {
		cp := w.get_by_id(view, cam_id) or { continue }
		if !unsafe { (&Camera(cp)).is_active } {
			continue
		}
		fp := w.get_by_id(view, fr_id) or { continue }
		if _ := w.get_by_id(view, ve_id) {
		} else {
			continue
		}
		fr := unsafe { *(&Frustum(fp)) }
		view_mask := if lp := w.get_by_id(view, ids.rl) {
			unsafe { *(&RenderLayers(lp)) }
		} else {
			RenderLayers{}
		}
		no_cpu_view := w.get_by_id(view, ids.ncc) != none
		found := cull_view(mut w, view, ranges, fr, view_mask, no_cpu_view, ids)
		vp := w.get_mut_by_id(view, ve_id) or { continue }
		mut ve := unsafe { &VisibleEntities(vp) }
		ve.clear_all()
		for class, list in found {
			mut l := list.clone()
			l.sort(a.to_bits() < b.to_bits())
			ve.entities[class] = l
		}
	}
}

fn cull_view(mut w ecs.World, view ecs.Entity, ranges &VisibleEntityRanges, fr Frustum, view_mask RenderLayers, no_cpu_view bool, ids CullIds) map[int][]ecs.Entity {
	mut found := map[int][]ecs.Entity{}
	for e in w.entities_with_id(ids.vv) {
		if _ := w.get_by_id(e, ids.ncc) {
			continue
		}
		ip := w.get_by_id(e, ids.iv) or { continue }
		if !unsafe { (&InheritedVisibility(ip)).visible } {
			continue
		}
		gp := w.get_by_id(e, ids.gt) or { continue }
		gt := unsafe { &transform.GlobalTransform(gp) }
		if lp := w.get_by_id(e, ids.rl) {
			if !view_mask.intersects(unsafe { &RenderLayers(lp) }) {
				continue
			}
		} else if !view_mask.intersects(RenderLayers{}) {
			continue
		}
		// Bevy's visibility-range check, before frustum culling.
		if _ := w.get_by_id(e, ids.vr) {
			if !ranges.entity_is_in_range_of_view(e, view) {
				continue
			}
		}
		no_fc := w.get_by_id(e, ids.nfc) != none
		if !no_fc && !no_cpu_view {
			if ap := w.get_by_id(e, ids.aabb) {
				aabb := unsafe { &Aabb(ap) }
				world_from_local := gt.affine
				sphere := Sphere{
					center: world_from_local.transform_point3a(aabb.center)
					radius: world_from_local.matrix3.mul_vec3a(aabb.half_extents).length()
				}
				if !fr.intersects_sphere(sphere, false) {
					continue
				}
				if !fr.intersects_obb(aabb, world_from_local, true, false) {
					continue
				}
			} else if sp := w.get_by_id(e, ids.sph) {
				if !fr.intersects_sphere(unsafe { &Sphere(sp) }, false) {
					continue
				}
			}
		}
		vp := w.get_by_id(e, ids.vv) or { continue }
		cur := unsafe { (&ViewVisibility(vp)).bits }
		if cur & 1 == 0 {
			if cur & 2 != 0 {
				unsafe {
					(&ViewVisibility(vp)).bits = cur | 1
				}
			} else if mp := w.get_mut_by_id(e, ids.vv) {
				unsafe {
					(&ViewVisibility(mp)).bits = cur | 1
				}
			}
		}
		if cl := w.get_by_id(e, ids.vc) {
			for class in unsafe { (&VisibilityClass(cl)).ids } {
				mut l := found[class] or { []ecs.Entity{} }
				l << e
				found[class] = l
			}
		}
	}
	return found
}

// MarkNewlyHiddenEntitiesInvisible marks entities that were visible last
// frame and are not now as hidden, which marks them changed.
pub struct MarkNewlyHiddenEntitiesInvisible {
mut:
	world ecs.WorldAccess
}

fn (mut s MarkNewlyHiddenEntitiesInvisible) run() ! {
	mut w := s.world.get_mut()
	vv_id := w.register_component[ViewVisibility]()
	ncc_id := w.register_component[NoCpuCulling]()
	for e in w.entities_with_id(vv_id) {
		if _ := w.get_by_id(e, ncc_id) {
			continue
		}
		p := w.get_by_id(e, vv_id) or { continue }
		if unsafe { (&ViewVisibility(p)).was_visible_now_hidden() } {
			if mp := w.get_mut_by_id(e, vv_id) {
				unsafe {
					*(&ViewVisibility(mp)) = view_visibility_hidden
				}
			}
		}
	}
}

// UpdateFrusta recomputes the frustum of each view whose transform or
// projection changed (Bevy's `update_frusta`).
pub struct UpdateFrusta {
mut:
	world ecs.WorldAccess
	last  u32
	ran   bool
}

fn (mut s UpdateFrusta) run() ! {
	mut w := s.world.get_mut()
	this := w.change_tick()
	last := s.last
	first := !s.ran
	s.ran = true
	s.last = this
	gt_id := w.register_component[transform.GlobalTransform]()
	p_id := w.register_component[Projection]()
	f_id := w.register_component[Frustum]()
	for e in w.entities_with_id(f_id) {
		gp := w.get_by_id(e, gt_id) or { continue }
		pp := w.get_by_id(e, p_id) or { continue }
		mut hit := first
		for id in [gt_id, p_id] {
			if t := w.ticks_by_id(e, id) {
				hit = hit || t.is_changed(last, this)
			}
		}
		if !hit {
			continue
		}
		f := unsafe { (&Projection(pp)).compute_frustum(&transform.GlobalTransform(gp)) }
		if fp := w.get_mut_by_id(e, f_id) {
			unsafe {
				*(&Frustum(fp)) = f
			}
		}
	}
}

// CalculateBounds gives entities with a `Mesh3d` and no `Aabb` the box of
// their mesh, and refreshes it when the `Mesh3d` changes (Bevy's
// `calculate_bounds`).
pub struct CalculateBounds {
mut:
	world ecs.WorldAccess
	last  u32
	ran   bool
}

fn (mut s CalculateBounds) run() ! {
	mut w := s.world.get_mut()
	this := w.change_tick()
	last := s.last
	first := !s.ran
	s.ran = true
	s.last = this
	meshes := w.get_resource[asset.Assets[mesh.Mesh]]() or { return }
	m_id := w.register_component[mesh.Mesh3d]()
	a_id := w.register_component[Aabb]()
	nfc_id := w.register_component[NoFrustumCulling]()
	for e in w.entities_with_id(m_id) {
		if _ := w.get_by_id(e, nfc_id) {
			continue
		}
		mp := w.get_by_id(e, m_id) or { continue }
		has_aabb := w.get_by_id(e, a_id) != none
		if has_aabb && !first {
			t := w.ticks_by_id(e, m_id) or { continue }
			if !t.is_changed(last, this) {
				continue
			}
		}
		h := unsafe { (&mesh.Mesh3d(mp)).handle }
		m := meshes.get(h.id) or { continue }
		aabb := mesh_aabb(m) or { continue }
		w.insert(e, aabb)!
	}
}

// CameraSystem keeps each camera's target info, projection and
// `clip_from_view` up to date (Bevy's `camera_system`): window targets
// read the `Window` (the `PrimaryWindow` when none is named), image
// targets the `Image` asset.
pub struct CameraSystem {
mut:
	world ecs.WorldAccess
	last  u32
	ran   bool
}

fn (mut s CameraSystem) run() ! {
	mut w := s.world.get_mut()
	this := w.change_tick()
	last := s.last
	first := !s.ran
	s.ran = true
	s.last = this
	cam_id := w.register_component[Camera]()
	p_id := w.register_component[Projection]()
	rt_id := w.register_component[RenderTarget]()
	win_id := w.register_component[window.Window]()
	pw_id := w.register_component[window.PrimaryWindow]()
	images := w.get_resource[asset.Assets[image.Image]]()
	mut primary := ?ecs.Entity(none)
	for e in w.entities_with_id(pw_id) {
		primary = e
		break
	}
	for e in w.entities_with_id(cam_id) {
		cp := w.get_by_id(e, cam_id) or { continue }
		pp := w.get_by_id(e, p_id) or { continue }
		mut info := ?RenderTargetInfo(none)
		if rp := w.get_by_id(e, rt_id) {
			rt := unsafe { &RenderTarget(rp) }
			match rt.kind {
				.window {
					mut we := rt.window
					if we == none {
						we = primary
					}
					if wid := we {
						if wp := w.get_by_id(wid, win_id) {
							win := unsafe { &window.Window(wp) }
							info = RenderTargetInfo{win.physical_size(), win.scale_factor()}
						}
					}
				}
				.image {
					if ims := images {
						if im := ims.get(rt.image.id) {
							info = RenderTargetInfo{math.UVec2{im.width, im.height}, rt.scale_factor}
						}
					}
				}
				.none {}
			}
		}
		cam := unsafe { &Camera(cp) }
		mut proj_changed := first
		if t := w.ticks_by_id(e, p_id) {
			proj_changed = proj_changed || t.is_changed(last, this)
		}
		old := cam.computed.target_info
		mut info_changed := false
		if i := info {
			if o := old {
				info_changed = i.physical_size != o.physical_size || i.scale_factor != o.scale_factor
			} else {
				info_changed = true
			}
		}
		vsize := cam.physical_viewport_size()
		mut vp_changed := false
		if vs := vsize {
			if o := cam.computed.old_viewport_size {
				vp_changed = vs != o
			} else {
				vp_changed = true
			}
		}
		sub_changed := !same_sub_camera_view(cam.computed.old_sub_camera_view, cam.sub_camera_view)
		if !(proj_changed || info_changed || vp_changed || sub_changed) {
			continue
		}
		mcp := w.get_mut_by_id(e, cam_id) or { continue }
		mut c := unsafe { &Camera(mcp) }
		c.computed.target_info = info
		c.computed.old_viewport_size = c.physical_viewport_size()
		c.computed.old_sub_camera_view = c.sub_camera_view
		if size := c.logical_viewport_size() {
			if size.x > 0 && size.y > 0 {
				mut p := unsafe { &Projection(pp) }
				// A replaced projection (Bevy's `camera_projection.is_changed()`)
				// needs the viewport's aspect too.
				if info_changed || vp_changed || proj_changed {
					if mpp := w.get_mut_by_id(e, p_id) {
						p = unsafe { &Projection(mpp) }
					}
					p.update(size.x, size.y)
				}
				c.computed.clip_from_view = if sub := c.sub_camera_view {
					p.get_clip_from_view_for_sub(sub)
				} else {
					p.get_clip_from_view()
				}
			}
		}
	}
}

// VisibilityPlugin adds visibility propagation and CPU culling in
// `PostUpdate`, after transform propagation (Bevy's `VisibilityPlugin`).
// Bevy makes `Mesh3d` and `Mesh2d` require `Visibility` and
// `VisibilityClass`; Volery's `on_add` hooks insert them.
pub struct VisibilityPlugin {}

// build configures the sets, adds the systems and the mesh hooks.
pub fn (p VisibilityPlugin) build(mut a app.App) {
	after_transform := ecs.set(transform.TransformSystems.propagate)
	a.configure_sets(app.post_update, vset(.update_frusta).before(vset(.check_visibility)).after(after_transform),
		vset(.visibility_propagate).before(vset(.check_visibility)).after(after_transform),
		vset(.calculate_bounds).before(vset(.check_visibility)).after(after_transform),
		vset(.mark_newly_hidden_entities_invisible).after(vset(.check_visibility)))
	a.add_systems(app.post_update, ecs.system(CalculateBounds{}).in_set(vset(.calculate_bounds)),
		ecs.chain([ecs.system(VisibilityPropagate{}), ecs.system(ResetViewVisibility{})]).in_set(vset(.visibility_propagate)),
		ecs.chain([ecs.system(CheckVisibilityRanges{}), ecs.system(CheckVisibility{})]).in_set(vset(.check_visibility)),
		ecs.system(MarkNewlyHiddenEntitiesInvisible{}).in_set(vset(.mark_newly_hidden_entities_invisible)))
	// Bevy's `VisibilityRangePlugin`.
	a.init_resource[VisibleEntityRanges]()
	mut w := a.world_mut()
	mesh3d_class := visibility_class_id[mesh.Mesh3d]()
	mesh2d_class := visibility_class_id[mesh.Mesh2d]()
	mut h3 := w.register_component_hooks[mesh.Mesh3d]()
	h3.on_add = fn [mesh3d_class] (mut dw ecs.DeferredWorld, ctx ecs.HookContext) {
		add_renderable(mut dw, ctx.entity, mesh3d_class)
	}
	mut h2 := w.register_component_hooks[mesh.Mesh2d]()
	h2.on_add = fn [mesh2d_class] (mut dw ecs.DeferredWorld, ctx ecs.HookContext) {
		add_renderable(mut dw, ctx.entity, mesh2d_class)
	}
}

fn add_renderable(mut dw ecs.DeferredWorld, entity ecs.Entity, class int) {
	mut cmds := dw.commands()
	cmds.entity(entity).queue_command(AddRenderable{class})
}

// CameraPlugin adds the `ClearColor` resource, `camera_system` and frustum
// updates (Bevy's `CameraPlugin` with `CameraProjectionPlugin`), and the
// `VisibilityPlugin`.
pub struct CameraPlugin {}

// build adds the camera systems.
pub fn (p CameraPlugin) build(mut a app.App) {
	a.init_resource[ClearColor]()
	a.add_plugins(VisibilityPlugin{})
	a.configure_sets(app.post_update, ecs.set(CameraUpdateSystems.camera_update).before(vset(.update_frusta)))
	a.add_systems(app.post_update, ecs.system(CameraSystem{}).in_set(ecs.set(CameraUpdateSystems.camera_update)),
		ecs.system(UpdateFrusta{}).in_set(vset(.update_frusta)))
}
