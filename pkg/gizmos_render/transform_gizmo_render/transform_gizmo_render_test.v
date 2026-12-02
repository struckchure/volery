module transform_gizmo_render

import math as stdmath
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.gizmos.transform_gizmo as tg
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.transform

fn close(a f32, b f32) bool {
	return stdmath.abs(a - b) < 1e-4
}

fn close3(a math.Vec3, b math.Vec3) bool {
	return close(a.x, b.x) && close(a.y, b.y) && close(a.z, b.z)
}

fn test_highlight_and_inactive_colors() {
	h := highlight_color(color.srgb(0.5, 0.8, 0.1)).to_srgba()
	assert close(h.red, 0.7) && close(h.green, 1) && close(h.blue, 0.14)
	i := inactive_color(color.srgba(0.5, 0.8, 0.1, 0.3)).to_srgba()
	assert close(i.red, 0.25) && close(i.green, 0.4) && close(i.alpha, 1)
}

fn test_material_color_priority() {
	m := TransformGizmoMaterials.new()
	assert m.color(.y, false, false).to_linear() == tg.color_y.to_linear()
	assert m.color(.y, true, true).to_linear() == m.highlight_colors[1].to_linear()
	assert m.color(.z, false, true).to_linear() == m.inactive_colors[2].to_linear()
	assert m.color(.view, false, false).to_linear() == color.color_white.to_linear()
}

fn count(parts []GizmoPart, mode tg.TransformGizmoMode) int {
	return parts.filter(it.mode == mode).len
}

fn test_gizmo_parts() {
	parts := gizmo_parts()
	assert parts.len == 18
	assert count(parts, .translate) == 7
	assert count(parts, .rotate) == 4
	assert count(parts, .scale) == 7
	for mode in [tg.TransformGizmoMode.translate, .rotate, .scale] {
		assert parts.filter(it.mode == mode && it.axis == .view).len == 1
	}
	assert part_meshes().len == 7
	// The X translate shaft lies along +X, centred on its span.
	x := parts.filter(it.mode == .translate && it.axis == .x && it.mesh == part_shaft)[0]
	assert close3(x.transform.translation, math.Vec3{tg.axis_start_offset + tg.shaft_length / 2, 0, 0})
	assert close3(x.transform.rotation.mul_vec3(math.vec3_y), math.vec3_x)
	// The Z rotate ring faces Z (the torus is in XZ, its axis is Y).
	z := parts.filter(it.mode == .rotate && it.axis == .z)[0]
	assert close(stdmath.abs(z.transform.rotation.mul_vec3(math.vec3_y).z), 1)
}

fn new_world() &ecs.World {
	mut w := ecs.World.new()
	w.insert_resource(asset.Assets.new[mesh.Mesh]())
	w.insert_resource(asset.Assets.new[pbr.StandardMaterial]())
	w.insert_resource(tg.TransformGizmoSettings{})
	w.insert_resource(tg.TransformGizmoState{})
	w.register_component[tg.TransformGizmoFocus]()
	w.register_component[tg.TransformGizmoCamera]()
	w.register_component[GizmoOverlayCamera]()
	w.register_component[tg.TransformGizmoRoot]()
	w.register_component[tg.TransformGizmoMeshMarker]()
	return w
}

fn ids[K](w &ecs.World) []ecs.Entity {
	id := w.component_id[K]() or { return [] }
	return w.entities_with_id(id)
}

fn visible(w &ecs.World, e ecs.Entity) bool {
	v := w.get[camera.Visibility](e) or { panic('no visibility') }
	return u8(*v) != u8(camera.Visibility.hidden)
}

fn base_color(w &ecs.World, e ecs.Entity) color.LinearRgba {
	mm := w.get[pbr.MeshMaterial3d[pbr.StandardMaterial]](e) or { panic('no material') }
	mats := w.resource[asset.Assets[pbr.StandardMaterial]]()
	m := mats.get(mm.handle.id) or { panic('material missing') }
	return m.base_color.to_linear()
}

fn marker(w &ecs.World, e ecs.Entity) tg.TransformGizmoMeshMarker {
	return *(w.get[tg.TransformGizmoMeshMarker](e) or { panic('no marker') })
}

fn test_spawn_and_update_gizmo_meshes() {
	mut w := new_world()
	w.run_system_once(SpawnGizmoMeshes{})!
	roots := ids[tg.TransformGizmoRoot](w)
	assert roots.len == 1
	root := roots[0]
	assert !visible(w, root)
	parts := ids[tg.TransformGizmoMeshMarker](w)
	assert parts.len == 18
	for e in parts {
		assert w.parent(e) or { panic('no parent') } == root
		l := w.get[camera.RenderLayers](e) or { panic('no layers') }
		assert l.iter() == [gizmo_render_layer]
	}
	overlays := ids[GizmoOverlayCamera](w)
	assert overlays.len == 1
	oc := w.get[camera.Camera](overlays[0]) or { panic('no camera') }
	assert oc.order == 1
	// No focus yet: the update keeps the gizmo hidden.
	mut update := ecs.system(UpdateGizmoMeshes{})
	update.system.run(mut w)!
	assert !visible(w, root)
	// A camera and a focused entity at (1, 2, 3).
	cam_e := w.spawn(camera.Camera3d{})
	w.insert(cam_e, transform.from_xyz(1, 2, 13))!
	w.insert(cam_e, transform.global_from_xyz(1, 2, 13))!
	w.insert(cam_e, tg.TransformGizmoCamera{})!
	focus := w.spawn(transform.from_xyz(1, 2, 3))
	w.insert(focus, transform.global_from_xyz(1, 2, 3))!
	w.insert(focus, tg.TransformGizmoFocus{})!
	w.flush()
	update.system.run(mut w)!
	assert visible(w, root)
	// Constant screen size: 10 units away × 0.1.
	rg := w.get[transform.GlobalTransform](root) or { panic('no global') }
	assert close3(rg.translation(), math.Vec3{1, 2, 3})
	assert close3(rg.scale(), math.Vec3{1, 1, 1})
	for e in parts {
		assert visible(w, e) == (marker(w, e).mode == .translate)
		pg := w.get[transform.GlobalTransform](e) or { panic('no global') }
		assert close3(pg.translation() - math.Vec3{1, 2, 3}, (w.get[transform.Transform](e) or {
			panic('no transform')
		}).translation)
	}
	// The overlay camera follows the gizmo camera.
	ot := w.get[transform.Transform](overlays[0]) or { panic('no transform') }
	assert close3(ot.translation, math.Vec3{1, 2, 13})
	// Hovering X highlights the X parts.
	mats := TransformGizmoMaterials.new()
	mut st := w.resource_mut[tg.TransformGizmoState]()
	st.get_mut().hovered_axis = .x
	update.system.run(mut w)!
	for e in parts {
		m := marker(w, e)
		if m.mode != .translate {
			continue
		}
		want := mats.color(m.axis, m.axis == .x, false).to_linear()
		assert base_color(w, e) == want
	}
	// Dragging Y: Y highlighted, the others inactive.
	st = w.resource_mut[tg.TransformGizmoState]()
	st.get_mut().active = true
	st.get_mut().axis = .y
	update.system.run(mut w)!
	for e in parts {
		m := marker(w, e)
		if m.mode != .translate {
			continue
		}
		want := mats.color(m.axis, m.axis == .y, m.axis != .y).to_linear()
		assert base_color(w, e) == want
	}
	// Scale mode shows the scale parts only.
	mut set := w.resource_mut[tg.TransformGizmoSettings]()
	set.get_mut().mode = .scale
	update.system.run(mut w)!
	for e in parts {
		assert visible(w, e) == (marker(w, e).mode == .scale)
	}
	// Losing the focus hides the gizmo.
	w.remove[tg.TransformGizmoFocus](focus)!
	update.system.run(mut w)!
	assert !visible(w, root)
}
