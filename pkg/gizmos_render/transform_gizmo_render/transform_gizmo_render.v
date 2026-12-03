// Port of Bevy 0.20's `bevy_gizmos_render/src/transform_gizmo_render.rs`:
// mesh-based rendering of the transform gizmo.
//
// The handles are unlit `StandardMaterial` meshes on their own render layer,
// drawn by an overlay camera after the gizmo's camera so they are always on
// top (each view clears its own depth; the colour is shared).
module transform_gizmo_render

import math as stdmath
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.gizmos.transform_gizmo as tg
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.shape
import volery.pkg.transform

// gizmo_render_layer is the render layer used only by gizmo meshes.
pub const gizmo_render_layer = 15

// GizmoOverlayCamera marks the internal overlay camera that renders the
// gizmo meshes.
pub struct GizmoOverlayCamera {}

// TransformGizmoRenderStep is the set of the systems that render the
// transform gizmo, in PostUpdate (Bevy's `bevy_app::TransformGizmoRenderStep`,
// kept here: Volery's app module has no gizmo knowledge).
pub struct TransformGizmoRenderStep {}

// TransformGizmoMaterials holds the gizmo's normal, highlighted and
// inactive colours per axis (X, Y, Z, view).
pub struct TransformGizmoMaterials {
pub:
	normal_colors    [4]color.Color
	highlight_colors [4]color.Color
	inactive_colors  [4]color.Color
}

// axis_index returns the colour index of an axis.
pub fn axis_index(axis tg.TransformGizmoAxis) int {
	return match axis {
		.x { 0 }
		.y { 1 }
		.z { 2 }
		.view { 3 }
	}
}

// color returns an axis colour: highlighted wins over inactive.
pub fn (m &TransformGizmoMaterials) color(axis tg.TransformGizmoAxis, highlight bool, inactive bool) color.Color {
	i := axis_index(axis)
	if highlight {
		return m.highlight_colors[i]
	}
	if inactive {
		return m.inactive_colors[i]
	}
	return m.normal_colors[i]
}

// TransformGizmoMaterials.new derives the highlighted and inactive colours.
pub fn TransformGizmoMaterials.new() TransformGizmoMaterials {
	colors := [tg.color_x, tg.color_y, tg.color_z, tg.color_view]!
	return TransformGizmoMaterials{
		normal_colors:    colors
		highlight_colors: [highlight_color(colors[0]), highlight_color(colors[1]),
			highlight_color(colors[2]), highlight_color(colors[3])]!
		inactive_colors:  [inactive_color(colors[0]), inactive_color(colors[1]),
			inactive_color(colors[2]), inactive_color(colors[3])]!
	}
}

// highlight_color brightens a colour by 1.4 (clamped), in sRGB.
pub fn highlight_color(c color.Color) color.Color {
	s := c.to_srgba()
	return color.srgba(min1(s.red * 1.4), min1(s.green * 1.4), min1(s.blue * 1.4), s.alpha)
}

// inactive_color darkens a colour by `inactive_alpha`, opaque, in sRGB.
pub fn inactive_color(c color.Color) color.Color {
	s := c.to_srgba()
	return color.srgba(s.red * tg.inactive_alpha, s.green * tg.inactive_alpha, s.blue * tg.inactive_alpha,
		1.0)
}

fn min1(v f32) f32 {
	return if v < 1 { v } else { 1 }
}

// TransformGizmoRenderPlugin adds the mesh-based rendering of the transform
// gizmo. Add `tg.TransformGizmoPlugin` first for the interaction logic, and
// `pbr.PbrPlugin` (unlit `StandardMaterial`). Bevy's `GizmoPlugin` adds it
// when `PbrPlugin` is present; Volery's `gizmos_render` does not depend on
// `pbr`, so it is added explicitly.
pub struct TransformGizmoRenderPlugin {}

// build adds the Startup spawn of the gizmo meshes and their PostUpdate
// update, after transform propagation, visibility and camera updates.
pub fn (p TransformGizmoRenderPlugin) build(mut a app.App) {
	mut w := a.world_mut()
	w.register_component[GizmoOverlayCamera]()
	w.register_component[tg.TransformGizmoRoot]()
	w.register_component[tg.TransformGizmoMeshMarker]()
	a.add_systems(app.startup, ecs.system(SpawnGizmoMeshes{}))
	a.add_systems(app.post_update, ecs.system(UpdateGizmoMeshes{}).in_set(ecs.set(TransformGizmoRenderStep{}))
		.after(ecs.set(transform.TransformSystems.propagate))
		.after(ecs.set(camera.VisibilitySystems.visibility_propagate))
		.after(ecs.set(camera.CameraUpdateSystems.camera_update))
		.after(ecs.set(camera.VisibilitySystems.check_visibility)))
}

fn axis_vec(axis tg.TransformGizmoAxis) math.Vec3 {
	return match axis {
		.x { math.vec3_x }
		.y { math.vec3_y }
		.z { math.vec3_z }
		.view { math.Vec3{} }
	}
}

// axis_rotation turns the Y-up cylinder and cone meshes onto an axis.
fn axis_rotation(axis tg.TransformGizmoAxis) math.Quat {
	return match axis {
		.x { math.quat_from_rotation_z(-f32(stdmath.pi / 2)) }
		.y, .view { math.quat_identity }
		.z { math.quat_from_rotation_x(f32(stdmath.pi / 2)) }
	}
}

// torus_rotation turns the XZ-plane torus mesh to face an axis.
fn torus_rotation(axis tg.TransformGizmoAxis) math.Quat {
	return match axis {
		.x { math.quat_from_rotation_z(f32(stdmath.pi / 2)) }
		.y, .view { math.quat_identity }
		.z { math.quat_from_rotation_x(f32(stdmath.pi / 2)) }
	}
}

fn make_unlit_material(c color.Color) pbr.StandardMaterial {
	return pbr.StandardMaterial{
		base_color: c
		unlit:      true
		cull_mode:  .none
	}
}

// GizmoPart is one gizmo mesh part to spawn under the root.
pub struct GizmoPart {
pub:
	mesh      int // index into the part meshes
	transform transform.Transform
	axis      tg.TransformGizmoAxis
	mode      tg.TransformGizmoMode
}

// Part mesh indices.
const part_shaft = 0
const part_cone = 1
const part_scale_cube = 2
const part_rotate_torus = 3
const part_view_circle = 4
const part_view_ring = 5
const part_view_scale = 6

// part_meshes builds the gizmo's meshes, by part mesh index.
pub fn part_meshes() []mesh.Mesh {
	cube := shape.Cuboid{
		half_size: math.vec3_splat(tg.scale_cube_size / 2)
	}
	view_cube := shape.Cuboid{
		half_size: math.vec3_splat(tg.scale_cube_size * 1.5 / 2)
	}
	return [
		mesh.cylinder(shape.Cylinder{ radius: tg.shaft_radius, half_height: tg.shaft_length / 2 },
			mesh.CylinderMeshOptions{}),
		mesh.cone(shape.Cone{ radius: tg.cone_radius, height: tg.cone_height }, mesh.ConeMeshOptions{}),
		mesh.cuboid(cube),
		mesh.torus(shape.Torus{ minor_radius: 0.015, major_radius: tg.rotate_ring_radius },
			mesh.TorusMeshOptions{}),
		mesh.torus(shape.Torus{
			minor_radius: tg.view_circle_minor
			major_radius: tg.view_circle_major
		}, mesh.TorusMeshOptions{}),
		mesh.torus(shape.Torus{ minor_radius: tg.view_ring_minor, major_radius: tg.view_ring_major },
			mesh.TorusMeshOptions{}),
		mesh.cuboid(view_cube),
	]
}

// gizmo_parts lists the parts of every mode (Bevy's `spawn_gizmo_meshes`):
// translate shafts and cones with the view circle, rotate rings with the
// view ring, scale shafts and cubes with the view cube.
pub fn gizmo_parts() []GizmoPart {
	mut parts := []GizmoPart{}
	axes := [tg.TransformGizmoAxis.x, .y, .z]
	shaft_at := tg.axis_start_offset + tg.shaft_length / 2
	tip_at := tg.axis_start_offset + tg.shaft_length + tg.cone_height / 2
	// Translate.
	for axis in axes {
		parts << GizmoPart{part_shaft, transform.from_translation(axis_vec(axis).mul_scalar(shaft_at)).with_rotation(axis_rotation(axis)), axis, .translate}
		parts << GizmoPart{part_cone, transform.from_translation(axis_vec(axis).mul_scalar(tip_at)).with_rotation(axis_rotation(axis)), axis, .translate}
	}
	parts << GizmoPart{part_view_circle, transform.Transform{}, .view, .translate}
	// Rotate.
	for axis in axes {
		parts << GizmoPart{part_rotate_torus, transform.from_rotation(torus_rotation(axis)), axis, .rotate}
	}
	parts << GizmoPart{part_view_ring, transform.Transform{}, .view, .rotate}
	// Scale.
	for axis in axes {
		parts << GizmoPart{part_shaft, transform.from_translation(axis_vec(axis).mul_scalar(shaft_at)).with_rotation(axis_rotation(axis)), axis, .scale}
		parts << GizmoPart{part_scale_cube, transform.from_translation(axis_vec(axis).mul_scalar(tip_at)), axis, .scale}
	}
	parts << GizmoPart{part_view_scale, transform.Transform{}, .view, .scale}
	return parts
}

// SpawnGizmoMeshes spawns the gizmo root, its mesh parts (hidden, on the
// gizmo layer, one material per part) and the overlay camera (Bevy's
// `spawn_gizmo_meshes`). It does nothing without `TransformGizmoSettings`.
struct SpawnGizmoMeshes {
mut:
	world ecs.WorldAccess
}

fn (mut s SpawnGizmoMeshes) run() ! {
	mut w := s.world.get_mut()
	if !w.contains_resource[tg.TransformGizmoSettings]() {
		return
	}
	mut meshes := unsafe {
		&asset.Assets[mesh.Mesh](w.get_resource[asset.Assets[mesh.Mesh]]() or {
			return
		})
	}
	mut materials := unsafe {
		&asset.Assets[pbr.StandardMaterial](w.get_resource[asset.Assets[pbr.StandardMaterial]]() or {
			return
		})
	}
	mats := TransformGizmoMaterials.new()
	mut handles := []asset.Handle[mesh.Mesh]{}
	for m in part_meshes() {
		handles << meshes.add(m)
	}
	gizmo_layer := camera.RenderLayers.layer(gizmo_render_layer)
	root := w.spawn(tg.TransformGizmoRoot{})
	w.insert(root, transform.Transform{})!
	w.insert(root, camera.Visibility.hidden)!
	for part in gizmo_parts() {
		material := materials.add(make_unlit_material(mats.normal_colors[axis_index(part.axis)]))
		child := w.spawn(mesh.Mesh3d{handles[part.mesh]})
		w.insert(child, pbr.MeshMaterial3d[pbr.StandardMaterial]{material})!
		w.insert(child, part.transform)!
		w.insert(child, tg.TransformGizmoMeshMarker{
			axis: part.axis
			mode: part.mode
		})!
		w.insert(child, camera.Visibility.hidden)!
		w.insert(child, gizmo_layer)!
		w.insert(child, ecs.ChildOf{root})!
	}
	// The overlay camera renders only the gizmo layer, after the main camera
	// (order 1), without clearing its colour, so gizmo meshes are on top.
	// Bevy's default clear config relies on cameras sharing one main texture;
	// Volery does not merge cameras when view batch hooks are installed (PBR
	// post-processing), so the overlay explicitly loads the preceding scene.
	overlay := w.spawn(camera.Camera3d{})
	w.insert(overlay, camera.Camera{
		order:       1
		clear_color: camera.ClearColorConfig{
			kind: .none
		}
	})!
	w.insert(overlay, GizmoOverlayCamera{})!
	w.insert(overlay, camera.RenderLayers.layer(gizmo_render_layer))!
	w.insert(overlay, transform.Transform{})!
	w.insert_resource(mats)
	w.flush()
}

// UpdateGizmoMeshes places the gizmo on the focused entity, shows the parts
// of the current mode with their hover / drag colours and keeps the overlay
// camera on the gizmo camera (Bevy's `update_gizmo_meshes`). It sets the
// global transforms of the root, its parts and the overlay camera itself,
// as Bevy's `propagate_transforms_for` after it.
struct UpdateGizmoMeshes {
mut:
	world    ecs.WorldAccess
	warnings tg.CameraWarnings
}

fn (mut s UpdateGizmoMeshes) run() ! {
	mut w := s.world.get_mut()
	mats := unsafe {
		&TransformGizmoMaterials(w.get_resource[TransformGizmoMaterials]() or {
			return
		})
	}
	settings := unsafe {
		&tg.TransformGizmoSettings(w.get_resource[tg.TransformGizmoSettings]() or {
			return
		})
	}
	state := unsafe {
		&tg.TransformGizmoState(w.get_resource[tg.TransformGizmoState]() or {
			return
		})
	}
	root_id := w.component_id[tg.TransformGizmoRoot]() or { return }
	marker_id := w.component_id[tg.TransformGizmoMeshMarker]() or { return }
	overlay_id := w.component_id[GizmoOverlayCamera]() or { return }
	mut roots := []ecs.Entity{}
	for e in w.entities_with_id(root_id) {
		if _ := w.get_by_id(e, marker_id) {
			continue
		}
		roots << e
	}
	if roots.len != 1 {
		return
	}
	root := roots[0]
	// Bevy's `Option<Single<&GlobalTransform, With<TransformGizmoFocus>>>`.
	mut focus_gt := ?transform.GlobalTransform(none)
	if focus_id := w.component_id[tg.TransformGizmoFocus]() {
		mut found := []transform.GlobalTransform{}
		for e in w.entities_with_id(focus_id) {
			if gt := w.get[transform.GlobalTransform](e) {
				found << *gt
			}
		}
		if found.len == 1 {
			focus_gt = found[0]
		}
	}
	global_tf := focus_gt or {
		set_visibility(mut w, root, .hidden)
		return
	}
	cam := tg.resolve_world_camera(w, [overlay_id, root_id], mut s.warnings) or {
		set_visibility(mut w, root, .hidden)
		return
	}
	// Copy the gizmo camera's transform and viewport to the overlay camera.
	for e in w.entities_with_id(overlay_id) {
		mut tm := w.get_mut[transform.Transform](e) or { continue }
		tm.get_mut().translation = cam.transform.translation()
		tf := cam.transform.compute_transform()
		tm.get_mut().rotation = tf.rotation
		tm.get_mut().scale = tf.scale
		mut cm := w.get_mut[camera.Camera](e) or { continue }
		cm.get_mut().viewport = cam.camera.viewport
		w.insert(e, transform.GlobalTransform.from(tf))!
	}
	set_visibility(mut w, root, .inherited)
	pos := global_tf.translation()
	rotation := tg.gizmo_rotation(&global_tf, tg.effective_space(settings))
	scale := tg.gizmo_scale(settings, cam.transform.translation(), pos)
	root_tf := transform.Transform{
		translation: pos
		rotation:    rotation
		scale:       math.vec3_splat(scale)
	}
	if mut rm := w.get_mut[transform.Transform](root) {
		mut t := rm.get_mut()
		t.translation = root_tf.translation
		t.rotation = root_tf.rotation
		t.scale = root_tf.scale
	}
	root_global := transform.GlobalTransform.from(root_tf)
	w.insert(root, root_global)!
	active_axis := if state.active { state.axis } else { state.hovered_axis }
	dragging := state.active
	mut materials := unsafe {
		&asset.Assets[pbr.StandardMaterial](w.get_resource[asset.Assets[pbr.StandardMaterial]]() or {
			return
		})
	}
	for e in w.entities_with_id(marker_id) {
		if _ := w.get_by_id(e, root_id) {
			continue
		}
		handle := *(w.get[tg.TransformGizmoMeshMarker](e) or { continue })
		if local := w.get[transform.Transform](e) {
			w.insert(e, root_global.mul_transform(*local))!
		}
		if handle.mode != settings.mode {
			set_visibility(mut w, e, .hidden)
			continue
		}
		set_visibility(mut w, e, .inherited)
		// Update the material colour in place (avoids writing MeshMaterial3d).
		is_active := if a := active_axis { a == handle.axis } else { false }
		desired := mats.color(handle.axis, is_active, dragging && !is_active)
		mm := w.get[pbr.MeshMaterial3d[pbr.StandardMaterial]](e) or { continue }
		if material := materials.get(mm.handle.id) {
			if material.base_color.to_linear() == desired.to_linear() {
				continue
			}
		}
		if mut material := materials.get_mut(mm.handle.id) {
			material.base_color = desired
		}
	}
}

// set_visibility writes an entity's `Visibility` when it differs.
fn set_visibility(mut w ecs.World, e ecs.Entity, v camera.Visibility) {
	if cur := w.get[camera.Visibility](e) {
		if u8(*cur) == u8(v) {
			return
		}
	}
	w.insert(e, v) or {}
}
