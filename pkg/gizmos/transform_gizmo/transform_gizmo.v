// Port of Bevy 0.20's `bevy_gizmos/src/transform_gizmo.rs`: an interactive
// transform gizmo for translating, rotating and scaling entities.
//
// The gizmo shows handles on a focused entity; the user clicks and drags
// them to translate, rotate or scale it. The plugin does not handle keyboard
// input: users set `TransformGizmoSettings.mode` however they like
// (keyboard shortcuts, UI buttons, gamepad, ...).
//
// Quick start:
//
// 1. Add `TransformGizmoPlugin` (and, to see it,
//    `gizmos_render.transform_gizmo_render.TransformGizmoRenderPlugin`).
// 2. Mark the camera with `TransformGizmoCamera`.
// 3. Tag the entity to manipulate with `TransformGizmoFocus`.
//
// With exactly one camera in the world the `TransformGizmoCamera` marker is
// optional. With several, it is required so the gizmo knows which to use.
//
// As in Bevy, hovering and dragging are screen-space hit tests of the
// cursor against the projected handles, with the primary window's cursor
// and the left mouse button; picking is not involved.
module transform_gizmo

import log
import volery.pkg.app
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.math
import volery.pkg.math.ops
import volery.pkg.shape
import volery.pkg.transform
import volery.pkg.window

// axis_length is the default length of each axis handle.
pub const axis_length = f32(1.0)
// axis_tip_length is the length of the arrow tip on translate handles.
pub const axis_tip_length = f32(0.2)
// axis_start_offset is the gap between the gizmo centre and the start of
// each axis handle.
pub const axis_start_offset = f32(0.2)
// rotate_ring_radius is the default radius of the rotation rings.
pub const rotate_ring_radius = f32(1.0)
// scale_cube_size is the half-size of the scale cube tip.
pub const scale_cube_size = f32(0.07)

// color_x is the colour of the X axis (magenta-pink).
pub const color_x = color.srgb(1.0, 0.0, 0.49)
// color_y is the colour of the Y axis (green).
pub const color_y = color.srgb(0.0, 1.0, 0.49)
// color_z is the colour of the Z axis (blue).
pub const color_z = color.srgb(0.0, 0.49, 1.0)
// color_view is the colour of the view-plane handle (white).
pub const color_view = color.color_white
// inactive_alpha scales inactive (not hovered) axes during a drag.
pub const inactive_alpha = f32(0.5)

const min_scale = f32(0.01)
// axis_hit_distance is the default screen-space pixel distance for hover
// detection.
pub const axis_hit_distance = f32(35.0)

// shaft_radius is the radius of the cylinder mesh of the axis shafts.
pub const shaft_radius = f32(0.015)
// shaft_length is the height of the cylinder mesh of the axis shafts.
pub const shaft_length = f32(0.6)
// cone_radius is the radius of the cone mesh of the translate arrow tips.
pub const cone_radius = f32(0.05)
// cone_height is the height of the cone mesh of the translate arrow tips.
pub const cone_height = f32(0.2)
// view_circle_minor is the tube radius of the view-plane circle torus.
pub const view_circle_minor = f32(0.01)
// view_circle_major is the ring radius of the view-plane circle torus.
pub const view_circle_major = f32(0.15)
// view_ring_minor is the tube radius of the view-axis rotation ring torus.
pub const view_ring_minor = f32(0.01)
// view_ring_major is the ring radius of the view-axis rotation ring torus.
pub const view_ring_major = f32(1.15)

const gizmo_epsilon = f32(1.1920929e-07)
const gizmo_float_max = f32(3.40282347e+38)
const tau = f32(6.28318530717958647692528676655900577)

// TransformGizmoFocus marks the entity the transform gizmo operates on.
// Only one entity should carry it at a time; with several, the gizmo picks
// the first one found.
@[volery.ecs.SparseSet]
pub struct TransformGizmoFocus {}

// TransformGizmoCamera marks the camera the transform gizmo uses. It is
// optional when exactly one camera exists. When several cameras carry it,
// the first one found is used and a warning is logged.
@[volery.ecs.SparseSet]
pub struct TransformGizmoCamera {}

// TransformGizmoMode is the gizmo's manipulation mode.
pub enum TransformGizmoMode {
	// translate moves the entity along an axis.
	translate
	// rotate rotates the entity around an axis.
	rotate
	// scale scales the entity along an axis.
	scale
}

// TransformGizmoSpace is whether the gizmo uses world or local axes.
pub enum TransformGizmoSpace {
	// world axes are aligned to the world.
	world
	// local axes follow the entity's rotation.
	local
}

// TransformGizmoAxis is the axis the user interacts with.
pub enum TransformGizmoAxis {
	// x is the X axis (red).
	x
	// y is the Y axis (green).
	y
	// z is the Z axis (blue).
	z
	// view is the view plane / view axis (white).
	view
}

// TransformGizmoSettings configures the transform gizmo (Bevy's
// `TransformGizmoSettings`).
pub struct TransformGizmoSettings {
pub mut:
	// mode is the manipulation mode.
	mode TransformGizmoMode
	// space is whether the gizmo transforms in world or local axes.
	space TransformGizmoSpace
	// axis_length is the length of the axis handles (`axis_length`).
	axis_length f32 = 1.0
	// rotate_ring_radius is the radius of the rotation rings
	// (`rotate_ring_radius`).
	rotate_ring_radius f32 = 1.0
	// axis_hit_distance is the screen-space pixel distance for hover
	// detection (`axis_hit_distance`).
	axis_hit_distance f32 = 35.0
	// snap_translate snaps translation to this increment.
	snap_translate ?f32
	// snap_rotate snaps rotation to this increment (radians).
	snap_rotate ?f32
	// snap_scale snaps scale to this increment.
	snap_scale ?f32
	// confine_cursor confines the cursor to the window during a drag.
	confine_cursor bool = true
	// screen_scale_factor keeps the gizmo a constant size on screen; 0
	// disables it.
	screen_scale_factor f32 = 0.1
	// scale_sensitivity is how fast objects change scale with the scale
	// handles.
	scale_sensitivity f32 = 1.0
}

// TransformGizmoState is the gizmo's runtime state: drag and hover (Bevy's
// `TransformGizmoState`).
pub struct TransformGizmoState {
pub mut:
	// hovered_axis is the axis under the cursor, if any.
	hovered_axis ?TransformGizmoAxis
	// active is true while the user drags.
	active bool
	// axis is the axis being dragged, if any.
	axis ?TransformGizmoAxis
	// start_transform is the transform when the drag started.
	start_transform transform.Transform
	// entity is the entity being dragged, if any.
	entity ?ecs.Entity
	// drag_start_world is the world-space point (the normalized direction
	// for rotation) where the drag started.
	drag_start_world math.Vec3
	// gizmo_origin is the world-space gizmo origin at drag start.
	gizmo_origin math.Vec3
}

// TransformGizmoSystems is the set of the transform gizmo systems, all in
// PostUpdate. Configure it with a run condition to control when the gizmo
// is active.
pub struct TransformGizmoSystems {}

// TransformGizmoRoot marks the root entity of the gizmo mesh hierarchy.
pub struct TransformGizmoRoot {}

// TransformGizmoMeshMarker marks a gizmo mesh part.
pub struct TransformGizmoMeshMarker {
pub:
	// axis is the axis this part represents.
	axis TransformGizmoAxis
	// mode is the mode this part is used in.
	mode TransformGizmoMode
}

// TransformGizmoPlugin is the opt-in plugin of the interactive transform
// gizmo: hover detection, drag handling and state. Pair it with
// `TransformGizmoRenderPlugin` for the mesh-based visualization.
pub struct TransformGizmoPlugin {}

// build inits the settings and state and adds the drag system (before
// transform propagation) and the hover system (after it) in PostUpdate.
pub fn (p TransformGizmoPlugin) build(mut a app.App) {
	a.init_resource[TransformGizmoSettings]()
	a.init_resource[TransformGizmoState]()
	mut w := a.world_mut()
	w.register_component[TransformGizmoFocus]()
	w.register_component[TransformGizmoCamera]()
	w.register_component[TransformGizmoRoot]()
	w.register_component[TransformGizmoMeshMarker]()
	gizmo_set := ecs.set(TransformGizmoSystems{})
	a.add_systems(app.post_update, ecs.system(TransformGizmoDrag{}).in_set(gizmo_set)
		.before(ecs.set(transform.TransformSystems.propagate)))
	a.add_systems(app.post_update, ecs.system(TransformGizmoHover{}).in_set(gizmo_set)
		.after(ecs.set(transform.TransformSystems.propagate)))
}

// GizmoCamera is a camera the gizmo may project through.
pub struct GizmoCamera {
pub:
	entity    ecs.Entity
	camera    camera.Camera
	transform transform.GlobalTransform
}

// gizmo_cameras returns the cameras marked with `TransformGizmoCamera` and
// all cameras, both skipping entities with any component of `without`.
pub fn gizmo_cameras(w &ecs.World, without []ecs.ComponentId) ([]GizmoCamera, []GizmoCamera) {
	mut marked := []GizmoCamera{}
	mut all := []GizmoCamera{}
	cam_id := w.component_id[camera.Camera]() or { return marked, all }
	gt_id := w.component_id[transform.GlobalTransform]() or { return marked, all }
	marker := w.component_id[TransformGizmoCamera]()
	outer: for e in w.entities_with_id(cam_id) {
		for id in without {
			if _ := w.get_by_id(e, id) {
				continue outer
			}
		}
		cp := w.get_by_id(e, cam_id) or { continue }
		gp := w.get_by_id(e, gt_id) or { continue }
		c := GizmoCamera{
			entity:    e
			camera:    unsafe { *(&camera.Camera(cp)) }
			transform: unsafe { *(&transform.GlobalTransform(gp)) }
		}
		all << c
		if m := marker {
			if _ := w.get_by_id(e, m) {
				marked << c
			}
		}
	}
	return marked, all
}

// CameraResolution says why `resolve_gizmo_camera` chose a camera or none.
pub enum CameraResolution {
	marked
	several_marked
	only_camera
	several_unmarked
	no_camera
}

// resolve_gizmo_camera picks the camera the gizmo uses (Bevy's
// `resolve_gizmo_camera!`): the first marked camera, else the only camera.
// Several marked cameras (first one used) and several unmarked cameras (none
// used) deserve a warning.
pub fn resolve_gizmo_camera(marked []GizmoCamera, all []GizmoCamera) (?GizmoCamera, CameraResolution) {
	if marked.len > 0 {
		return marked[0], if marked.len > 1 { CameraResolution.several_marked } else { .marked }
	}
	if all.len == 1 {
		return all[0], .only_camera
	}
	if all.len > 1 {
		return none, .several_unmarked
	}
	return none, .no_camera
}

// CameraWarnings logs the camera resolution warnings once each (Bevy's
// `warn_once!`).
pub struct CameraWarnings {
mut:
	several_marked   bool
	several_unmarked bool
}

// warn logs the warning of `r`, the first time.
pub fn (mut c CameraWarnings) warn(r CameraResolution) {
	if r == .several_marked && !c.several_marked {
		c.several_marked = true
		log.warn('Multiple cameras have the TransformGizmoCamera component; using the first one found.')
	} else if r == .several_unmarked && !c.several_unmarked {
		c.several_unmarked = true
		log.warn('Multiple cameras exist but none has the TransformGizmoCamera component. Add TransformGizmoCamera to the camera the gizmo should use.')
	}
}

// resolve_world_camera resolves the gizmo camera of a world, skipping
// entities with any component of `without`.
pub fn resolve_world_camera(w &ecs.World, without []ecs.ComponentId, mut warnings CameraWarnings) ?GizmoCamera {
	marked, all := gizmo_cameras(w, without)
	c, r := resolve_gizmo_camera(marked, all)
	warnings.warn(r)
	return c
}

// focused_entity returns the first entity with `TransformGizmoFocus` and a
// global transform (Bevy's `Single`/first focus).
pub fn focused_entity(w &ecs.World) ?ecs.Entity {
	id := w.component_id[TransformGizmoFocus]()?
	gt := w.component_id[transform.GlobalTransform]()?
	for e in w.entities_with_id(id) {
		if _ := w.get_by_id(e, gt) {
			return e
		}
	}
	return none
}

// primary_window returns the only primary window (Bevy's
// `Single<&Window, With<PrimaryWindow>>`).
pub fn primary_window(w &ecs.World) ?ecs.Entity {
	id := w.component_id[window.PrimaryWindow]()?
	es := w.entities_with_id(id)
	if es.len != 1 {
		return none
	}
	if _ := w.get[window.Window](es[0]) {
		return es[0]
	}
	return none
}

// gizmo_scale is the gizmo's world-space scale: proportional to its camera
// distance when `screen_scale_factor` is set, so it keeps its screen size.
pub fn gizmo_scale(settings &TransformGizmoSettings, cam_pos math.Vec3, gizmo_pos math.Vec3) f32 {
	if settings.screen_scale_factor > 0 {
		return (cam_pos - gizmo_pos).length() * settings.screen_scale_factor
	}
	return 1
}

// hovered_axis returns the handle under the cursor (Bevy's
// `transform_gizmo_hover`): the nearest axis handle within
// `axis_hit_distance` pixels, or the view handle when it is nearer.
pub fn hovered_axis(settings &TransformGizmoSettings, cam &camera.Camera, cam_tf &transform.GlobalTransform, focus &transform.GlobalTransform, cursor_pos math.Vec2) ?TransformGizmoAxis {
	gizmo_pos := focus.translation()
	rotation := gizmo_rotation(focus, effective_space(settings))
	scale := gizmo_scale(settings, cam_tf.translation(), gizmo_pos)
	axes := [TransformGizmoAxis.x, .y, .z]
	dirs := [rotation.mul_vec3(math.vec3_x), rotation.mul_vec3(math.vec3_y),
		rotation.mul_vec3(math.vec3_z)]
	mut best_axis := ?TransformGizmoAxis(none)
	mut best_dist := gizmo_float_max
	threshold := settings.axis_hit_distance
	for i, axis in axes {
		dir := dirs[i]
		mut dist := gizmo_float_max
		if settings.mode == .rotate {
			dist = point_to_ring_screen_dist(cursor_pos, cam, cam_tf, gizmo_pos, dir, settings.rotate_ring_radius * scale)
		} else {
			start := gizmo_pos + dir.mul_scalar(axis_start_offset * scale)
			endpoint := gizmo_pos + dir.mul_scalar(settings.axis_length * scale)
			start_screen := cam.world_to_viewport(cam_tf, start) or { continue }
			end_screen := cam.world_to_viewport(cam_tf, endpoint) or { continue }
			dist = point_to_segment_dist(cursor_pos, start_screen, end_screen)
		}
		if dist < threshold && dist < best_dist {
			best_dist = dist
			best_axis = axis
		}
	}
	// View handle hover detection.
	view_dist := match settings.mode {
		.translate {
			// Within the view circle's radius in screen space: project a
			// point on the circle's edge.
			mut d := gizmo_float_max
			if center_screen := cam.world_to_viewport(cam_tf, gizmo_pos) {
				edge_world := gizmo_pos + cam_tf.right().mul_scalar(view_circle_major * scale)
				if edge_screen := cam.world_to_viewport(cam_tf, edge_world) {
					r := (edge_screen - center_screen).length()
					// A hit within the torus ring area.
					d = ops.abs((cursor_pos - center_screen).length() - r)
				}
			}
			d
		}
		.rotate {
			// The view ring: distance to a screen-space circle.
			point_to_ring_screen_dist(cursor_pos, cam, cam_tf, gizmo_pos, cam_tf.forward(),
				view_ring_major * scale)
		}
		.scale {
			mut d := gizmo_float_max
			if center_screen := cam.world_to_viewport(cam_tf, gizmo_pos) {
				d = (cursor_pos - center_screen).length()
			}
			d
		}
	}
	if view_dist < threshold && view_dist < best_dist {
		best_axis = .view
	}
	return best_axis
}

// drag_start_point returns where a drag starts (Bevy's drag start in
// `transform_gizmo_drag`): the cursor ray's hit on the constraint plane,
// projected on the axis for axis translation and scale, or the normalized
// direction from the gizmo for rotation.
pub fn drag_start_point(mode TransformGizmoMode, axis TransformGizmoAxis, ray shape.Ray3d, axis_dir math.Vec3, cam_forward math.Vec3, gizmo_pos math.Vec3) ?math.Vec3 {
	if mode == .rotate {
		rot_axis := if axis == .view { cam_forward } else { axis_dir.normalize() }
		intersection := intersect_plane(ray, rot_axis, gizmo_pos)?
		return (intersection - gizmo_pos).normalize()
	}
	if axis == .view {
		// View-plane translate: the camera forward is the normal.
		return intersect_plane(ray, cam_forward, gizmo_pos)
	}
	plane_normal := translation_plane_normal(ray, axis_dir)
	intersection := intersect_plane(ray, plane_normal, gizmo_pos)?
	n := axis_dir.normalize()
	return n.mul_scalar((intersection - gizmo_pos).dot(n)) + gizmo_pos
}

// drag_transform returns `current` changed by dragging to `ray` (Bevy's
// drag continuation in `transform_gizmo_drag`): the translation, rotation
// or scale of the drag's start transform moved by the cursor's motion on
// the constraint plane. None when the ray misses the plane.
pub fn drag_transform(settings &TransformGizmoSettings, state &TransformGizmoState, axis TransformGizmoAxis, ray shape.Ray3d, axis_dir math.Vec3, cam_forward math.Vec3, current transform.Transform) ?transform.Transform {
	gizmo_origin := state.gizmo_origin
	start := state.start_transform
	mut out := current
	match settings.mode {
		.translate {
			if axis == .view {
				// View-plane translate.
				intersection := intersect_plane(ray, cam_forward, gizmo_origin)?
				new_pos := start.translation + (intersection - state.drag_start_world)
				out.translation = if inc := settings.snap_translate {
					math.Vec3{snap_value(new_pos.x, inc), snap_value(new_pos.y, inc), snap_value(new_pos.z, inc)}
				} else {
					new_pos
				}
			} else {
				plane_normal := translation_plane_normal(ray, axis_dir)
				intersection := intersect_plane(ray, plane_normal, gizmo_origin)?
				axis_norm := axis_dir.normalize()
				new_projected := axis_norm.mul_scalar((intersection - gizmo_origin).dot(axis_norm)) +
					gizmo_origin
				delta := new_projected - state.drag_start_world
				out.translation = if inc := settings.snap_translate {
					start.translation + axis_norm.mul_scalar(snap_value(delta.dot(axis_norm), inc))
				} else {
					start.translation + delta
				}
			}
		}
		.rotate {
			rot_axis := if axis == .view { cam_forward } else { axis_dir.normalize() }
			intersection := intersect_plane(ray, rot_axis, gizmo_origin)?
			cursor_vector := (intersection - gizmo_origin).normalize()
			drag_start := state.drag_start_world // a normalized direction
			dot := drag_start.dot(cursor_vector)
			det := rot_axis.dot(drag_start.cross(cursor_vector))
			raw_angle := ops.atan2(det, dot)
			angle := if inc := settings.snap_rotate {
				snap_value(raw_angle, inc)
			} else {
				raw_angle
			}
			out.rotation = math.quat_from_axis_angle(rot_axis, angle).mul_quat(start.rotation)
		}
		.scale {
			mut plane_normal := cam_forward
			mut projection_dir := axis_dir.normalize()
			if axis == .view {
				start_vec := state.drag_start_world - gizmo_origin
				len := start_vec.length()
				if len <= gizmo_epsilon {
					return none
				}
				projection_dir = start_vec.div_scalar(len)
			} else {
				plane_normal = translation_plane_normal(ray, axis_dir)
			}
			intersection := intersect_plane(ray, plane_normal, gizmo_origin)?
			cursor_projected := (intersection - gizmo_origin).dot(projection_dir)
			start_projected := (state.drag_start_world - gizmo_origin).dot(projection_dir)
			scale_factor := if axis == .view {
				ops.exp((cursor_projected - start_projected) * settings.scale_sensitivity)
			} else if ops.abs(start_projected) > gizmo_epsilon {
				1 + (cursor_projected / start_projected - 1) * settings.scale_sensitivity
			} else {
				f32(1)
			}
			mut new_scale := start.scale
			match axis {
				.x { new_scale.x = max_f32(new_scale.x * scale_factor, min_scale) }
				.y { new_scale.y = max_f32(new_scale.y * scale_factor, min_scale) }
				.z { new_scale.z = max_f32(new_scale.z * scale_factor, min_scale) }
				.view {
					new_scale = new_scale.mul_scalar(scale_factor).max(math.vec3_splat(min_scale))
				}
			}
			out.scale = if inc := settings.snap_scale {
				mut snapped := start.scale
				match axis {
					.x { snapped.x = max_f32(snap_value(new_scale.x, inc), inc) }
					.y { snapped.y = max_f32(snap_value(new_scale.y, inc), inc) }
					.z { snapped.z = max_f32(snap_value(new_scale.z, inc), inc) }
					.view { snapped = math.vec3_splat(max_f32(snap_value(new_scale.x, inc), inc)) }
				}
				snapped
			} else {
				new_scale
			}
		}
	}
	return out
}

fn max_f32(a f32, b f32) f32 {
	return if a > b { a } else { b }
}

// TransformGizmoHover updates `TransformGizmoState.hovered_axis` from the
// primary window's cursor (Bevy's `transform_gizmo_hover`).
pub struct TransformGizmoHover {
mut:
	world    ecs.WorldAccess
	warnings CameraWarnings
}

fn (mut s TransformGizmoHover) run() ! {
	mut w := s.world.get_mut()
	win_e := primary_window(w) or { return }
	mut st := unsafe { &TransformGizmoState(w.get_resource[TransformGizmoState]() or { return }) }
	settings := unsafe {
		&TransformGizmoSettings(w.get_resource[TransformGizmoSettings]() or {
			return
		})
	}
	st.hovered_axis = none
	if st.active {
		return
	}
	focus := focused_entity(w) or { return }
	global_tf := w.get[transform.GlobalTransform](focus) or { return }
	cam := resolve_world_camera(w, []ecs.ComponentId{}, mut s.warnings) or { return }
	win := w.get[window.Window](win_e) or { return }
	cursor_pos := win.cursor_position() or { return }
	st.hovered_axis = hovered_axis(settings, &cam.camera, &cam.transform, global_tf, cursor_pos)
}

// TransformGizmoDrag starts, continues and ends drags with the left mouse
// button (Bevy's `transform_gizmo_drag`), confining the cursor meanwhile
// when `confine_cursor` is set.
pub struct TransformGizmoDrag {
mut:
	world ecs.WorldAccess
	// saved_grab_mode is the window's grab mode before the drag (Bevy's
	// `Local<CursorGrabMode>`).
	saved_grab_mode window.CursorGrabMode
	warnings        CameraWarnings
}

fn (mut s TransformGizmoDrag) run() ! {
	mut w := s.world.get_mut()
	cam := resolve_world_camera(w, []ecs.ComponentId{}, mut s.warnings) or { return }
	win_e := primary_window(w) or { return }
	win := w.get[window.Window](win_e) or { return }
	cursor_pos := win.cursor_position() or { return }
	mouse := unsafe {
		&input.ButtonInput[input.MouseButton](w.get_resource[input.ButtonInput[input.MouseButton]]() or {
			return
		})
	}
	settings := unsafe {
		&TransformGizmoSettings(w.get_resource[TransformGizmoSettings]() or {
			return
		})
	}
	mut st := unsafe { &TransformGizmoState(w.get_resource[TransformGizmoState]() or { return }) }
	cam_forward := cam.transform.forward()
	// Start drag.
	if mouse.just_pressed(.left) && !st.active {
		axis := st.hovered_axis or { return }
		entity := focused_entity(w) or { return }
		global_tf := w.get[transform.GlobalTransform](entity) or { return }
		tf := w.get[transform.Transform](entity) or { return }
		rotation := gizmo_rotation(global_tf, effective_space(settings))
		axis_dir := axis_direction(axis, rotation, &cam.transform)
		gizmo_pos := global_tf.translation()
		ray := cam.camera.viewport_to_world(&cam.transform, cursor_pos) or { return }
		drag_start_world := drag_start_point(settings.mode, axis, ray, axis_dir, cam_forward,
			gizmo_pos) or { return }
		st.active = true
		st.axis = axis
		st.start_transform = *tf
		st.entity = entity
		st.drag_start_world = drag_start_world
		st.gizmo_origin = gizmo_pos
		if settings.confine_cursor {
			mut opts := w.get_mut[window.CursorOptions](win_e) or { return }
			s.saved_grab_mode = opts.get_mut().grab_mode
			opts.get_mut().grab_mode = .confined
		}
		return
	}
	// Continue drag.
	if st.active && mouse.pressed(.left) {
		entity := st.entity or { return }
		axis := st.axis or { return }
		if _ := w.get[TransformGizmoFocus](entity) {
		} else {
			return
		}
		global_tf := w.get[transform.GlobalTransform](entity) or { return }
		current := *(w.get[transform.Transform](entity) or { return })
		rotation := gizmo_rotation(global_tf, effective_space(settings))
		axis_dir := axis_direction(axis, rotation, &cam.transform)
		ray := cam.camera.viewport_to_world(&cam.transform, cursor_pos) or { return }
		next := drag_transform(settings, st, axis, ray, axis_dir, cam_forward, current) or {
			return
		}
		mut m := w.get_mut[transform.Transform](entity) or { return }
		mut tf := m.get_mut()
		tf.translation = next.translation
		tf.rotation = next.rotation
		tf.scale = next.scale
		return
	}
	// End drag; `!pressed` rather than `just_released` for robustness
	// (Alt-Tab, ...).
	if st.active && !mouse.pressed(.left) {
		st.active = false
		st.axis = none
		st.entity = none
		if settings.confine_cursor {
			mut opts := w.get_mut[window.CursorOptions](win_e) or { return }
			opts.get_mut().grab_mode = s.saved_grab_mode
		}
	}
}

// axis_direction returns the world-space direction of an axis.
pub fn axis_direction(axis TransformGizmoAxis, rotation math.Quat, cam_tf &transform.GlobalTransform) math.Vec3 {
	return match axis {
		.x { rotation.mul_vec3(math.vec3_x) }
		.y { rotation.mul_vec3(math.vec3_y) }
		.z { rotation.mul_vec3(math.vec3_z) }
		.view { cam_tf.forward() }
	}
}

// translation_plane_normal returns the constraint plane normal for axis
// translation and scale: the plane contains the drag axis and faces the
// camera as much as possible (as in `bevy_transform_gizmo`).
pub fn translation_plane_normal(ray shape.Ray3d, axis math.Vec3) math.Vec3 {
	vertical := ray.direction.Vec3.cross(axis)
	if vertical.length_squared() < gizmo_epsilon {
		// The ray is nearly parallel to the axis: any perpendicular will do.
		return axis.any_orthonormal_vector()
	}
	return axis.cross(vertical.normalize()).normalize()
}

// intersect_plane intersects a ray with a plane given by its normal and a
// point on it; none when they are parallel.
pub fn intersect_plane(ray shape.Ray3d, plane_normal math.Vec3, plane_origin math.Vec3) ?math.Vec3 {
	denominator := ray.direction.Vec3.dot(plane_normal)
	if ops.abs(denominator) > gizmo_epsilon {
		intersect_dist := plane_normal.dot(plane_origin - ray.origin) / denominator
		return ray.direction.Vec3.mul_scalar(intersect_dist) + ray.origin
	}
	return none
}

// point_to_segment_dist returns the distance from a point to a 2D segment.
pub fn point_to_segment_dist(point math.Vec2, a math.Vec2, b math.Vec2) f32 {
	ab := b - a
	ap := point - a
	mut t := ap.dot(ab) / ab.length_squared()
	// Bevy's `clamp` keeps NaN for a degenerate segment.
	if t < 0 {
		t = 0
	} else if t > 1 {
		t = 1
	}
	closest := a + ab.mul_scalar(t)
	return (point - closest).length()
}

const ring_samples = 64

// point_to_ring_screen_dist returns the minimum screen-space distance from
// the cursor to a 3D ring projected on screen.
pub fn point_to_ring_screen_dist(cursor math.Vec2, cam &camera.Camera, cam_tf &transform.GlobalTransform, center math.Vec3, normal math.Vec3, radius f32) f32 {
	// Quick reject: the cursor is far from the ring in screen space.
	if center_screen := cam.world_to_viewport(cam_tf, center) {
		if edge_screen := cam.world_to_viewport(cam_tf, center + cam_tf.right().mul_scalar(radius)) {
			screen_radius := (edge_screen - center_screen).length()
			cursor_dist := (cursor - center_screen).length()
			if ops.abs(cursor_dist - screen_radius) > screen_radius * 0.5 {
				return gizmo_float_max
			}
		}
	}
	rot := math.quat_from_rotation_arc(math.vec3_z, normal)
	mut nearest := gizmo_float_max
	mut prev_screen := ?math.Vec2(none)
	for i in 0 .. ring_samples + 1 {
		angle := f32(i % ring_samples) * tau / f32(ring_samples)
		local := math.Vec3{ops.cos(angle) * radius, ops.sin(angle) * radius, 0}
		world := center + rot.mul_vec3(local)
		screen := cam.world_to_viewport(cam_tf, world) or {
			prev_screen = none
			continue
		}
		if prev := prev_screen {
			dist := point_to_segment_dist(cursor, prev, screen)
			if dist < nearest {
				nearest = dist
			}
		}
		prev_screen = screen
	}
	return nearest
}

// effective_space returns the gizmo's space: scale always uses local space.
pub fn effective_space(settings &TransformGizmoSettings) TransformGizmoSpace {
	if settings.mode == .scale {
		return .local
	}
	return settings.space
}

// gizmo_rotation returns the gizmo's rotation in `space`.
pub fn gizmo_rotation(global_tf &transform.GlobalTransform, space TransformGizmoSpace) math.Quat {
	return match space {
		.world {
			math.quat_identity
		}
		.local {
			_, rotation, _ := global_tf.to_scale_rotation_translation()
			rotation
		}
	}
}

// snap_value rounds `value` to a multiple of `increment`.
pub fn snap_value(value f32, increment f32) f32 {
	return ops.round(value / increment) * increment
}
