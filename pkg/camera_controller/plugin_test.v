// Ported from frozen Phase 6–7 source (azm30nebw2pf), integration slice I2.
module camera_controller

import math as stdmath
import time as stime
import volery.pkg.app
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.math
import volery.pkg.time
import volery.pkg.transform
import volery.pkg.window

fn controller_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(input.InputPlugin{})
	a.add_plugins(CameraControllerPlugin{})
	mut clock := time.Time[time.Real]{}
	clock.advance_by(stime.second)
	a.insert_resource(clock)
	return a
}

fn select_camera(mut w ecs.World, cam ecs.Entity, win ecs.Entity, kind ControllerKind) {
	w.insert_resource(ActiveCameraController{
		target: ControllerTarget{cam, win, kind}
	})
}

fn test_app_routes_only_selected_camera_and_releases_cursor() {
	mut a := controller_app()
	mut w := a.world_mut()
	win := w.spawn(window.Window{})
	cam := w.spawn(camera.Camera3d{})
	other := w.spawn(camera.Camera3d{})
	w.insert(cam, FreeCamera{ friction: 0 })!
	w.insert(other, FreeCamera{ friction: 0 })!
	w.insert(cam, camera.render_target_window(win))!
	w.write_message(input.KeyboardInput{ key_code: .key_w, state: .pressed })
	w.write_message(input.MouseButtonInput{ button: .right, state: .pressed })
	w.write_message(input.MouseMotion{ delta: math.Vec2{20, 10} })
	a.update()
	assert w.get[transform.Transform](cam)?.translation == math.Vec3{}
	select_camera(mut w, cam, win, .free)
	w.write_message(input.MouseMotion{ delta: math.Vec2{20, 10} })
	a.update()
	assert w.get[transform.Transform](cam)?.translation.length() > 4.9
	assert w.get[FreeCamera](cam)?.yaw < 0
	assert w.get[transform.Transform](other)?.translation == math.Vec3{}
	assert w.get[window.CursorOptions](win)?.grab_mode == .locked
	assert !w.get[window.CursorOptions](win)?.visible
	before := *w.get[transform.Transform](cam)?
	w.insert(win, window.Window{ focused: false })!
	a.update()
	assert *w.get[transform.Transform](cam)? == before
	assert w.get[window.CursorOptions](win)?.visible
	assert w.get[window.CursorOptions](win)?.grab_mode == .@none
	w.insert(win, window.Window{})!
	a.update()
	assert w.get[window.CursorOptions](win)?.grab_mode == .locked
	w.insert_resource(ActiveCameraController{})
	a.update()
	assert w.get[window.CursorOptions](win)?.grab_mode == .@none
}

fn test_app_toggle_capture_escape_switch_and_disabled() {
	mut a := controller_app()
	mut w := a.world_mut()
	win := w.spawn(window.Window{})
	w.insert(win, window.CursorOptions{ visible: false, grab_mode: .confined })!
	cam := w.spawn(camera.Camera3d{})
	w.insert(cam, FreeCamera{})!
	w.insert(cam, camera.render_target_window(win))!
	select_camera(mut w, cam, win, .free)
	w.write_message(input.KeyboardInput{ key_code: .key_m, state: .pressed })
	a.update()
	assert w.get[window.CursorOptions](win)?.grab_mode == .locked
	a.update()
	assert w.get[window.CursorOptions](win)?.grab_mode == .locked
	w.write_message(input.KeyboardInput{ key_code: .escape, state: .pressed })
	a.update()
	assert w.get[window.CursorOptions](win)?.grab_mode == .confined
	assert !w.get[window.CursorOptions](win)?.visible
	w.write_message(input.MouseButtonInput{ button: .right, state: .pressed })
	w.insert(cam, FreeCamera{ enabled: false })!
	a.update()
	assert w.get[window.CursorOptions](win)?.grab_mode == .confined
}

fn test_app_orbit_pan_zoom_resize_and_projection_toggle() {
	mut a := controller_app()
	mut w := a.world_mut()
	win := w.spawn(window.Window{ resolution: window.WindowResolution.new(800, 400) })
	cam := w.spawn(camera.Camera3d{})
	w.insert(cam, PanOrbitCamera{})!
	w.insert(cam, camera.render_target_window(win))!
	select_camera(mut w, cam, win, .pan_orbit)
	w.write_message(input.MouseButtonInput{ button: .middle, state: .pressed })
	w.write_message(input.MouseMotion{ delta: math.Vec2{10, -20} })
	a.update()
	c := *w.get[PanOrbitCamera](cam)?
	assert c.focus.x < 0 && c.focus.y < 0
	assert c.yaw == 0
	assert w.get[camera.Projection](cam)?.perspective.aspect_ratio == 2
	w.write_message(input.KeyboardInput{ key_code: .numpad5, state: .pressed })
	a.update()
	assert w.get[camera.Projection](cam)?.kind == .orthographic
	scale := w.get[camera.Projection](cam)?.orthographic.scale
	w.write_message(input.MouseWheel{ unit: .line, y: 1 })
	a.update()
	assert w.get[camera.Projection](cam)?.orthographic.scale < scale
	w.insert(win, window.Window{ resolution: window.WindowResolution.new(0, 0) })!
	before := *w.get[transform.Transform](cam)?
	a.update()
	assert *w.get[transform.Transform](cam)? == before
}

fn test_app_rejects_mismatched_window_and_inactive_camera() {
	mut a := controller_app()
	mut w := a.world_mut()
	win := w.spawn(window.Window{})
	other := w.spawn(window.Window{})
	cam := w.spawn(camera.Camera3d{})
	w.insert(cam, FreeCamera{ friction: 0 })!
	w.insert(cam, camera.render_target_window(other))!
	select_camera(mut w, cam, win, .free)
	w.write_message(input.KeyboardInput{ key_code: .key_w, state: .pressed })
	a.update()
	assert w.get[transform.Transform](cam)?.translation == math.Vec3{}
	w.insert(cam, camera.render_target_window(win))!
	w.insert(cam, camera.Camera{ is_active: false })!
	a.update()
	assert w.get[transform.Transform](cam)?.translation == math.Vec3{}
}

fn test_app_pan_viewport_scale_and_restore_on_camera_removal() {
	mut a := controller_app()
	mut w := a.world_mut()
	win := w.spawn(window.Window{
		resolution: window.WindowResolution.new(800, 400).with_scale_factor_override(2)
	})
	cam := w.spawn(camera.Camera2d{})
	w.insert(cam, PanCamera{})!
	w.insert(cam, camera.Camera{
		viewport: camera.Viewport{ physical_size: math.UVec2{400, 200} }
	})!
	w.insert(cam, camera.render_target_window(win))!
	select_camera(mut w, cam, win, .pan)
	w.write_message(input.MouseButtonInput{ button: .middle, state: .pressed })
	w.write_message(input.MouseMotion{ delta: math.Vec2{10, -20} })
	a.update()
	assert w.get[transform.Transform](cam)?.translation == math.Vec3{-10, -20, 0}
	assert w.get[camera.Projection](cam)?.orthographic.area.height() == 100
	w.insert(cam, FreeCamera{})!
	select_camera(mut w, cam, win, .free)
	w.write_message(input.MouseButtonInput{ button: .right, state: .pressed })
	a.update()
	assert w.get[window.CursorOptions](win)?.grab_mode == .locked
	w.despawn(cam)
	a.update()
	assert w.get[window.CursorOptions](win)?.grab_mode == .@none
}

fn test_cad_snap_dolly_and_projection_extent() {
	mut c := PanOrbitCamera{}
	c.snap_axis(.right, true)!
	assert stdmath.abs(c.yaw + stdmath.pi / 2) < 1e-9
	c.snap_axis(.top, false)!
	assert c.pitch == pitch_limit
	mut p := camera.Projection{}
	old_extent := c.radius * stdmath.tan(f64(p.perspective.fov) / 2)
	c.dolly_zoom(mut p, stdmath.pi / 3)!
	assert stdmath.abs(c.radius * stdmath.tan(f64(p.perspective.fov) / 2) - old_extent) < 1e-6
	c.toggle_projection(mut p, 400)!
	p.update(800, 400)
	assert stdmath.abs(f64(p.orthographic.area.height()) / 2 - old_extent) < 1e-6
	c.toggle_projection(mut p, 400)!
	assert p.kind == .perspective
	before := c
	if _ := c.dolly_zoom(mut p, 0) {
		assert false
	}
	assert c == before
}
