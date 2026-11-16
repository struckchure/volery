// Ported from frozen Phase 6–7 source (azm30nebw2pf), integration slice I2.
module camera_controller

import math as stdmath
import volery.pkg.app
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.math
import volery.pkg.time
import volery.pkg.transform
import volery.pkg.window

pub enum ControllerKind {
	free
	pan
	pan_orbit
}

// Explicit input ownership. Camera must render to this window or its primary
// default; no camera/controller is selected by a query.
pub struct ControllerTarget {
pub:
	camera ecs.Entity
	window ecs.Entity
	kind   ControllerKind
}

pub struct ActiveCameraController {
pub mut:
	target ?ControllerTarget
}

pub struct CameraControllerSystems {}

// Requires InputPlugin and TimePlugin; creates no windows, clocks or renderers.
pub struct CameraControllerPlugin {}

// build installs explicit target/cursor state and the Update-stage controller system.
pub fn (p CameraControllerPlugin) build(mut a app.App) {
	a.init_resource[ActiveCameraController]()
	a.init_resource[ControllerCursor]()
	a.add_systems(app.update, ecs.system(UpdateCameraController{}).in_set(ecs.system_set[CameraControllerSystems]()))
}

struct ControllerCursor {
mut:
	previous ?ControllerTarget
	window   ?ecs.Entity
	saved    window.CursorOptions
	toggled  bool
}

struct UpdateCameraController {
mut:
	world ecs.WorldAccess
}

fn (mut s UpdateCameraController) run() ! {
	mut w := s.world.get_mut()
	mut cursor := *w.resource[ControllerCursor]()
	// Always release prior ownership, including deselection/despawn/disable,
	// invalid projection, focus loss and errors.
	if e := cursor.window {
		if w.contains(e) {
			w.insert(e, cursor.saved)!
		}
		cursor.window = none
	}
	target := w.resource[ActiveCameraController]().target
	if target != cursor.previous {
		cursor.toggled = false
	}
	cursor.previous = target
	defer {
		w.insert_resource(cursor)
	}
	t := target or { return }
	win := w.get[window.Window](t.window) or { return }
	if !win.focused || w.get[window.ClosingWindow](t.window) != none {
		cursor.toggled = false
		return
	}
	cam := w.get[camera.Camera](t.camera) or { return }
	if !cam.is_active {
		cursor.toggled = false
		return
	}
	render_target := w.get[camera.RenderTarget](t.camera) or { return }
	if render_target.kind != .window {
		return
	}
	if e := render_target.window {
		if e != t.window {
			return
		}
	} else if w.get[window.PrimaryWindow](t.window) == none {
		return
	}
	mut size := win.size()
	if viewport := cam.viewport {
		size = math.Vec2{f32(viewport.physical_size.x), f32(viewport.physical_size.y)}.div_scalar(win.scale_factor())
	}
	if !size.is_finite() || size.x <= 0 || size.y <= 0 {
		return
	}
	mut projection := *(w.get[camera.Projection](t.camera) or { return })
	if projection.kind == .custom {
		return
	}
	projection.update(size.x, size.y)
	mut pose := *(w.get[transform.Transform](t.camera) or { return })
	keys := w.resource[input.ButtonInput[input.KeyCode]]()
	buttons := w.resource[input.ButtonInput[input.MouseButton]]()
	motion := w.resource[input.AccumulatedMouseMotion]()
	scroll := w.resource[input.AccumulatedMouseScroll]()
	dt := w.resource[time.Time[time.Real]]().delta_secs_f64()
	mut capture := false
	match t.kind {
		.free {
			mut c := *(w.get[FreeCamera](t.camera) or { return })
			if !c.enabled {
				cursor.toggled = false
				return
			}
			if keys.just_pressed(.key_m) {
				cursor.toggled = !cursor.toggled
			}
			if keys.just_pressed(.escape) {
				cursor.toggled = false
			}
			capture = (cursor.toggled || buttons.pressed(.right)) && !keys.pressed(.escape)
			mut frame := free_camera_input(keys, buttons, motion, scroll)
			frame = FreeCameraInput{
				...frame
				look: if capture { motion.delta } else { math.Vec2{} }
			}
			c.update(mut pose, dt, frame)!
			w.insert(t.camera, c)!
		}
		.pan {
			mut c := *(w.get[PanCamera](t.camera) or { return })
			if !c.enabled || projection.kind != .orthographic {
				return
			}
			units := projection.orthographic.area.height() / size.y
			delta := if buttons.pressed(.middle) { motion.delta } else { math.Vec2{} }
			c.update(mut pose, dt, PanCameraInput{
				pan:  math.Vec2{-delta.x * units, delta.y * units}
				zoom: f64(scroll.delta.y)
			})!
			projection.orthographic.scale = f32(c.zoom)
			projection.update(size.x, size.y)
			w.insert(t.camera, c)!
		}
		.pan_orbit {
			mut c := *(w.get[PanOrbitCamera](t.camera) or { return })
			if !c.enabled {
				return
			}
			old_radius := c.radius
			units := if projection.kind == .perspective {
				2 * c.radius * stdmath.tan(f64(projection.perspective.fov) / 2) / f64(size.y)
			} else {
				f64(projection.orthographic.area.height() / size.y)
			}
			panning := buttons.pressed(.middle) || (buttons.pressed(.right)
				&& (keys.pressed(.shift_left) || keys.pressed(.shift_right)))
			orbiting := buttons.pressed(.right) && !panning
			c.update(dt, PanOrbitInput{
				orbit:           if orbiting {
					math.DVec2{-f64(motion.delta.x) * 0.005, f64(motion.delta.y) * 0.005}
				} else {
					math.DVec2{}
				}
				pan:             if panning {
					math.DVec2{-f64(motion.delta.x), f64(motion.delta.y)}
				} else {
					math.DVec2{}
				}
				zoom:            f64(scroll.delta.y)
				units_per_pixel: units
			})!
			if dt > 0 {
				reverse := keys.pressed(.control_left) || keys.pressed(.control_right)
				if keys.just_pressed(.numpad1) {
					c.snap_axis(.front, reverse)!
				} else if keys.just_pressed(.numpad3) {
					c.snap_axis(.right, reverse)!
				} else if keys.just_pressed(.numpad7) {
					c.snap_axis(.top, reverse)!
				}
				if projection.kind == .orthographic && old_radius > 0 {
					projection.orthographic.scale *= f32(c.radius / old_radius)
				}
				if keys.just_pressed(.numpad5) {
					projection.update(size.x, size.y)
					c.toggle_projection(mut projection, f64(size.y))!
				}
				c.apply_to_transform(mut pose)!
			}
			projection.update(size.x, size.y)
			w.insert(t.camera, c)!
		}
	}
	w.insert(t.camera, pose)!
	w.insert(t.camera, projection)!
	if capture {
		cursor.saved = *(w.get[window.CursorOptions](t.window) or { return })
		cursor.window = t.window
		w.insert(t.window, window.CursorOptions{
			...cursor.saved
			visible:   false
			grab_mode: .locked
		})!
	}
}
