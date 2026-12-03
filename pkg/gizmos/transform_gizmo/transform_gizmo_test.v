module transform_gizmo

import math as stdmath
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.math
import volery.pkg.shape
import volery.pkg.transform
import volery.pkg.window

// Bevy's transform_gizmo.rs has no tests; these cover its math: hit tests,
// constraint planes and the drag of each mode, then the two systems.

const eps = f32(1e-4)

fn close(a f32, b f32) bool {
	return stdmath.abs(a - b) < eps
}

fn close3(a math.Vec3, b math.Vec3) bool {
	return close(a.x, b.x) && close(a.y, b.y) && close(a.z, b.z)
}

// make_camera is an 800x600 perspective camera at `eye` looking at the origin.
fn make_camera(eye math.Vec3) (camera.Camera, transform.GlobalTransform) {
	mut c := camera.Camera{}
	c.computed.clip_from_view = math.mat4_perspective_infinite_reverse_rh(f32(stdmath.pi / 4),
		f32(800.0 / 600.0), 0.1)
	c.computed.target_info = camera.RenderTargetInfo{
		physical_size: math.UVec2{800, 600}
		scale_factor:  1
	}
	tf := transform.Transform{
		translation: eye
	}.looking_at(math.Vec3{}, math.vec3_y)
	return c, transform.GlobalTransform.from(tf)
}

fn ray_to(from math.Vec3, to math.Vec3) shape.Ray3d {
	return shape.Ray3d{
		origin:    from
		direction: math.dir3(to - from) or { panic(err) }
	}
}

fn test_point_to_segment_dist() {
	a := math.Vec2{0, 0}
	b := math.Vec2{10, 0}
	assert close(point_to_segment_dist(math.Vec2{5, 3}, a, b), 3)
	assert close(point_to_segment_dist(math.Vec2{-4, 3}, a, b), 5)
	assert close(point_to_segment_dist(math.Vec2{13, 4}, a, b), 5)
}

fn test_intersect_plane() {
	ray := ray_to(math.Vec3{0, 5, 0}, math.Vec3{1, 0, 0})
	p := intersect_plane(ray, math.vec3_y, math.Vec3{}) or { panic('no hit') }
	assert close3(p, math.Vec3{1, 0, 0})
	parallel := ray_to(math.Vec3{0, 5, 0}, math.Vec3{1, 5, 0})
	assert intersect_plane(parallel, math.vec3_y, math.Vec3{}) == none
}

fn test_translation_plane_normal_contains_axis_and_faces_camera() {
	ray := ray_to(math.Vec3{0, 0, 10}, math.Vec3{1, 0, 0})
	n := translation_plane_normal(ray, math.vec3_x)
	assert close(n.dot(math.vec3_x), 0)
	assert close(stdmath.abs(n.z), 1)
	// A ray along the axis falls back to some perpendicular.
	along := ray_to(math.Vec3{-5, 0, 0}, math.Vec3{5, 0, 0})
	m := translation_plane_normal(along, math.vec3_x)
	assert close(m.dot(math.vec3_x), 0) && close(m.length(), 1)
}

fn test_snap_value() {
	assert snap_value(1.4, 1) == 1
	assert snap_value(1.5, 1) == 2
	assert close(snap_value(0.74, 0.25), 0.75)
	assert snap_value(-1.6, 0.5) == -1.5
}

fn test_effective_space_and_rotation() {
	mut s := TransformGizmoSettings{}
	assert effective_space(&s) == .world
	s.space = .local
	assert effective_space(&s) == .local
	s.space = .world
	s.mode = .scale
	assert effective_space(&s) == .local
	r := math.quat_from_rotation_y(0.7)
	g := transform.GlobalTransform.from(transform.from_rotation(r))
	assert gizmo_rotation(&g, .world) == math.quat_identity
	lr := gizmo_rotation(&g, .local)
	assert close(stdmath.abs(lr.dot(r)), 1)
}

fn test_default_settings() {
	s := TransformGizmoSettings{}
	assert s.mode == .translate && s.space == .world
	assert s.axis_length == axis_length
	assert s.rotate_ring_radius == rotate_ring_radius
	assert s.axis_hit_distance == axis_hit_distance
	assert s.snap_translate == none && s.snap_rotate == none && s.snap_scale == none
	assert s.confine_cursor
	assert close(s.screen_scale_factor, 0.1)
	assert s.scale_sensitivity == 1
}

fn cam_at(e int) GizmoCamera {
	return GizmoCamera{
		entity: ecs.Entity.from_raw_u32(u32(e)) or { panic('bad entity') }
	}
}

fn test_resolve_gizmo_camera() {
	a := cam_at(1)
	b := cam_at(2)
	mut c, mut r := resolve_gizmo_camera([b], [a, b])
	assert r == .marked && (c or { panic('none') }).entity == b.entity
	c, r = resolve_gizmo_camera([b, a], [a, b])
	assert r == .several_marked && (c or { panic('none') }).entity == b.entity
	c, r = resolve_gizmo_camera([], [a])
	assert r == .only_camera && (c or { panic('none') }).entity == a.entity
	c, r = resolve_gizmo_camera([], [a, b])
	assert r == .several_unmarked && c == none
	c, r = resolve_gizmo_camera([], [])
	assert r == .no_camera && c == none
}

fn test_gizmo_scale() {
	mut s := TransformGizmoSettings{}
	assert close(gizmo_scale(&s, math.Vec3{0, 0, 10}, math.Vec3{}), 1)
	s.screen_scale_factor = 0
	assert gizmo_scale(&s, math.Vec3{0, 0, 10}, math.Vec3{}) == 1
}

fn test_hover_translate_axis_handles() {
	cam, cam_tf := make_camera(math.Vec3{6, 5, 8})
	focus := transform.GlobalTransform.from(transform.Transform{})
	s := TransformGizmoSettings{}
	scale := gizmo_scale(&s, cam_tf.translation(), math.Vec3{})
	for axis, dir in {
		TransformGizmoAxis.x: math.vec3_x
		.y:                   math.vec3_y
		.z:                   math.vec3_z
	} {
		p := cam.world_to_viewport(&cam_tf, dir.mul_scalar(0.7 * scale)) or { panic(err) }
		assert hovered_axis(&s, &cam, &cam_tf, &focus, p) or { panic('none for ${axis}') } == axis
	}
	// Far from every handle.
	assert hovered_axis(&s, &cam, &cam_tf, &focus, math.Vec2{10, 10}) == none
}

fn test_hover_local_space_follows_rotation() {
	cam, cam_tf := make_camera(math.Vec3{6, 5, 8})
	r := math.quat_from_rotation_y(f32(stdmath.pi / 2))
	focus := transform.GlobalTransform.from(transform.from_rotation(r))
	s := TransformGizmoSettings{
		space: .local
	}
	scale := gizmo_scale(&s, cam_tf.translation(), math.Vec3{})
	// Local X points along world -Z after a quarter turn about Y.
	p := cam.world_to_viewport(&cam_tf, math.Vec3{0, 0, -0.7 * scale}) or { panic(err) }
	assert hovered_axis(&s, &cam, &cam_tf, &focus, p) or { panic('none') } == .x
}

fn test_hover_scale_view_handle_at_center() {
	cam, cam_tf := make_camera(math.Vec3{6, 5, 8})
	focus := transform.GlobalTransform.from(transform.Transform{})
	s := TransformGizmoSettings{
		mode: .scale
	}
	center := cam.world_to_viewport(&cam_tf, math.Vec3{}) or { panic(err) }
	assert hovered_axis(&s, &cam, &cam_tf, &focus, center) or { panic('none') } == .view
}

fn test_hover_rotate_rings() {
	cam, cam_tf := make_camera(math.Vec3{6, 5, 8})
	focus := transform.GlobalTransform.from(transform.Transform{})
	s := TransformGizmoSettings{
		mode: .rotate
	}
	scale := gizmo_scale(&s, cam_tf.translation(), math.Vec3{})
	k := f32(stdmath.sqrt(0.5)) * scale
	// A point on the X ring (in the YZ plane).
	px := cam.world_to_viewport(&cam_tf, math.Vec3{0, k, k}) or { panic(err) }
	assert hovered_axis(&s, &cam, &cam_tf, &focus, px) or { panic('none') } == .x
	// A point on the Y ring (in the XZ plane).
	py := cam.world_to_viewport(&cam_tf, math.Vec3{k, 0, k}) or { panic(err) }
	assert hovered_axis(&s, &cam, &cam_tf, &focus, py) or { panic('none') } == .y
	// The centre is far from every ring.
	center := cam.world_to_viewport(&cam_tf, math.Vec3{}) or { panic(err) }
	assert hovered_axis(&s, &cam, &cam_tf, &focus, center) == none
}

// drag_state starts a drag like the drag system does.
fn drag_state(s &TransformGizmoSettings, axis TransformGizmoAxis, start transform.Transform, ray shape.Ray3d, cam_forward math.Vec3) TransformGizmoState {
	dir := axis_direction_world(axis, cam_forward)
	p := drag_start_point(s.mode, axis, ray, dir, cam_forward, start.translation) or {
		panic('no drag start')
	}
	return TransformGizmoState{
		active:           true
		axis:             axis
		start_transform:  start
		drag_start_world: p
		gizmo_origin:     start.translation
	}
}

fn axis_direction_world(axis TransformGizmoAxis, cam_forward math.Vec3) math.Vec3 {
	return match axis {
		.x { math.vec3_x }
		.y { math.vec3_y }
		.z { math.vec3_z }
		.view { cam_forward }
	}
}

const eye = math.Vec3{0, 0, 10}
const forward = math.Vec3{0, 0, -1}

fn drag(s &TransformGizmoSettings, axis TransformGizmoAxis, start transform.Transform, from math.Vec3, to math.Vec3) transform.Transform {
	st := drag_state(s, axis, start, ray_to(eye, from), forward)
	return drag_transform(s, &st, axis, ray_to(eye, to), axis_direction_world(axis, forward),
		forward, start) or { panic('drag missed') }
}

fn test_drag_translate_along_axis() {
	s := TransformGizmoSettings{}
	start := transform.from_xyz(0, 0, 0)
	out := drag(&s, .x, start, math.Vec3{0.5, 0, 0}, math.Vec3{2, 0, 0})
	assert close3(out.translation, math.Vec3{1.5, 0, 0})
	y := drag(&s, .y, start, math.Vec3{0, 0.5, 0}, math.Vec3{0, 1.25, 0})
	assert close3(y.translation, math.Vec3{0, 0.75, 0})
	// Motion off the axis is dropped; the constraint plane tilts towards the
	// cursor ray, so the result is close to the cursor's X.
	off := drag(&s, .x, start, math.Vec3{0.5, 0.3, 0}, math.Vec3{2, 1, 0})
	assert off.translation.y == 0 && off.translation.z == 0
	assert stdmath.abs(off.translation.x - 1.5) < 0.05
}

fn test_drag_translate_snaps_along_axis() {
	s := TransformGizmoSettings{
		snap_translate: 1
	}
	start := transform.from_xyz(0.25, 0, 0)
	out := drag(&s, .x, start, math.Vec3{0.5, 0, 0}, math.Vec3{1.9, 0, 0})
	// Delta 1.4 snaps to 1, added to the unsnapped start.
	assert close3(out.translation, math.Vec3{1.25, 0, 0})
}

fn test_drag_translate_view_plane() {
	mut s := TransformGizmoSettings{}
	start := transform.from_xyz(0, 0, 0)
	out := drag(&s, .view, start, math.Vec3{}, math.Vec3{1, 2, 0})
	assert close3(out.translation, math.Vec3{1, 2, 0})
	s.snap_translate = 0.5
	snapped := drag(&s, .view, start, math.Vec3{}, math.Vec3{1.2, 2.3, 0})
	assert close3(snapped.translation, math.Vec3{1, 2.5, 0})
}

fn test_drag_rotate_about_axis() {
	mut s := TransformGizmoSettings{
		mode: .rotate
	}
	start := transform.Transform{}
	out := drag(&s, .z, start, math.Vec3{1, 0, 0}, math.Vec3{0, 1, 0})
	// A quarter turn counter-clockwise about +Z: X goes to Y.
	assert close3(out.rotation.mul_vec3(math.vec3_x), math.vec3_y)
	assert out.translation == start.translation && out.scale == start.scale
	// Snapped to 0.5 rad steps: 0.6 rad becomes 0.5.
	s.snap_rotate = 0.5
	to := math.Vec3{f32(stdmath.cos(0.6)), f32(stdmath.sin(0.6)), 0}
	snapped := drag(&s, .z, start, math.Vec3{1, 0, 0}, to)
	want := math.quat_from_rotation_z(0.5)
	assert close(stdmath.abs(snapped.rotation.dot(want)), 1)
}

fn test_drag_rotate_view_axis_composes_with_start() {
	s := TransformGizmoSettings{
		mode: .rotate
	}
	start := transform.from_rotation(math.quat_from_rotation_x(0.3))
	out := drag(&s, .view, start, math.Vec3{1, 0, 0}, math.Vec3{-1, 0.0001, 0})
	// The view axis is the camera's forward (-Z): a half turn about it,
	// applied after the start rotation.
	want := math.quat_from_axis_angle(forward, -f32(stdmath.pi)).mul_quat(start.rotation)
	got := out.rotation
	assert close(f32(stdmath.abs(got.dot(want))), 1)
}

fn test_drag_scale_axis() {
	mut s := TransformGizmoSettings{
		mode: .scale
	}
	start := transform.Transform{}
	out := drag(&s, .x, start, math.Vec3{1, 0, 0}, math.Vec3{2, 0, 0})
	assert close3(out.scale, math.Vec3{2, 1, 1})
	s.scale_sensitivity = 0.5
	half := drag(&s, .x, start, math.Vec3{1, 0, 0}, math.Vec3{2, 0, 0})
	assert close3(half.scale, math.Vec3{1.5, 1, 1})
	// Crossing the centre clamps to the minimum scale.
	s.scale_sensitivity = 1
	flipped := drag(&s, .y, start, math.Vec3{0, 1, 0}, math.Vec3{0, -1, 0})
	assert close(flipped.scale.y, 0.01)
}

fn test_drag_scale_snaps() {
	s := TransformGizmoSettings{
		mode:       .scale
		snap_scale: 0.5
	}
	start := transform.Transform{}
	out := drag(&s, .x, start, math.Vec3{1, 0, 0}, math.Vec3{2.2, 0, 0})
	assert close3(out.scale, math.Vec3{2, 1, 1})
	// Snapping never goes below one increment.
	small := drag(&s, .x, start, math.Vec3{1, 0, 0}, math.Vec3{0.1, 0, 0})
	assert close(small.scale.x, 0.5)
}

fn test_drag_scale_view_is_uniform_exponential() {
	s := TransformGizmoSettings{
		mode: .scale
	}
	start := transform.Transform{}
	out := drag(&s, .view, start, math.Vec3{1, 0, 0}, math.Vec3{2, 0, 0})
	e := f32(stdmath.exp(1))
	assert close3(out.scale, math.Vec3{e, e, e})
	// A drag started at the centre has no direction to scale along.
	st := drag_state(&s, .view, start, ray_to(eye, math.Vec3{}), forward)
	assert drag_transform(&s, &st, .view, ray_to(eye, math.Vec3{1, 0, 0}), forward, forward,
		start) == none
}

// The systems on a world: hover the X handle, press, drag and release.

struct GizmoWorld {
mut:
	w     &ecs.World
	win   ecs.Entity
	focus ecs.Entity
	cam   camera.Camera
	cam_t transform.GlobalTransform
}

fn gizmo_world() GizmoWorld {
	mut w := ecs.World.new()
	w.insert_resource(TransformGizmoSettings{})
	w.insert_resource(TransformGizmoState{})
	w.insert_resource(input.ButtonInput[input.MouseButton]{})
	w.register_component[TransformGizmoFocus]()
	w.register_component[TransformGizmoCamera]()
	mut win := window.Window{}
	win.resolution.set(800, 600)
	win_e := w.spawn(win)
	w.insert(win_e, window.PrimaryWindow{}) or { panic(err) }
	w.insert(win_e, window.CursorOptions{}) or { panic(err) }
	cam, cam_t := make_camera(math.Vec3{6, 5, 8})
	cam_e := w.spawn(cam)
	w.insert(cam_e, cam_t) or { panic(err) }
	w.insert(cam_e, TransformGizmoCamera{}) or { panic(err) }
	focus := w.spawn(transform.Transform{})
	w.insert(focus, transform.GlobalTransform{}) or { panic(err) }
	w.insert(focus, TransformGizmoFocus{}) or { panic(err) }
	w.flush()
	return GizmoWorld{w, win_e, focus, cam, cam_t}
}

fn (mut g GizmoWorld) cursor(p math.Vec2) {
	mut m := g.w.get_mut[window.Window](g.win) or { panic('no window') }
	m.get_mut().set_cursor_position(p)
}

fn (g &GizmoWorld) state() TransformGizmoState {
	return *g.w.resource[TransformGizmoState]()
}

fn test_systems_hover_drag_and_release() {
	mut g := gizmo_world()
	mut hover := ecs.system(TransformGizmoHover{})
	mut drag_sys := ecs.system(TransformGizmoDrag{})
	scale := gizmo_scale(&TransformGizmoSettings{}, g.cam_t.translation(), math.Vec3{})
	on_x := g.cam.world_to_viewport(&g.cam_t, math.Vec3{0.7 * scale, 0, 0}) or { panic(err) }
	g.cursor(on_x)
	hover.system.run(mut g.w)!
	assert g.state().hovered_axis or { panic('not hovered') } == .x
	// Press: the drag starts and confines the cursor.
	mut mouse := g.w.resource_mut[input.ButtonInput[input.MouseButton]]()
	mouse.get_mut().press(.left)
	drag_sys.system.run(mut g.w)!
	assert g.state().active
	assert g.state().axis or { panic('no axis') } == .x
	opts := g.w.get[window.CursorOptions](g.win) or { panic('no options') }
	assert opts.grab_mode == .confined
	// While dragging nothing is hovered.
	hover.system.run(mut g.w)!
	assert g.state().hovered_axis == none
	// Move one unit along X while held.
	mouse = g.w.resource_mut[input.ButtonInput[input.MouseButton]]()
	mouse.get_mut().clear_just_pressed(.left)
	to := g.cam.world_to_viewport(&g.cam_t, math.Vec3{0.7 * scale + 1, 0, 0}) or { panic(err) }
	g.cursor(to)
	drag_sys.system.run(mut g.w)!
	tf := g.w.get[transform.Transform](g.focus) or { panic('no transform') }
	assert stdmath.abs(tf.translation.x - 1) < 1e-3
	assert close(tf.translation.y, 0) && close(tf.translation.z, 0)
	// Release: the drag ends and the grab mode comes back.
	mouse = g.w.resource_mut[input.ButtonInput[input.MouseButton]]()
	mouse.get_mut().release(.left)
	drag_sys.system.run(mut g.w)!
	assert !g.state().active
	assert g.state().entity == none
	opts2 := g.w.get[window.CursorOptions](g.win) or { panic('no options') }
	assert opts2.grab_mode == .@none
}
