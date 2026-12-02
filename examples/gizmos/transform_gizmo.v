// transform_gizmo (Bevy's `examples/gizmos/transform_gizmo.rs`): an
// interactive transform gizmo that translates, rotates and scales the
// selected object.
//
// - Click an object to select it (primary mouse button).
// - Drag a handle to translate, rotate or scale the selection.
//
// Bevy switches modes and spaces with feathers radio buttons and sets the
// scale sensitivity with a feathers slider; Volery has no feathers widgets
// yet, so the keys below do the same and a text label shows the state:
// 1 / 2 / 3 Translate / Rotate / Scale, Tab World / Local, - / = the scale
// sensitivity (0.1 to 2.0 in 0.1 steps, shown in Scale mode only, like
// Bevy's slider). The camera flies with WASD, E / Q, and the right mouse
// button to look (Bevy's `FreeCameraPlugin`).
import math as stdmath
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.camera_controller
import volery.pkg.color
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.environment_render
import volery.pkg.gizmos.transform_gizmo as tg
import volery.pkg.gizmos_render.transform_gizmo_render as tgr
import volery.pkg.image
import volery.pkg.input
import volery.pkg.light
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.picking
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.text
import volery.pkg.transform
import volery.pkg.ui
import volery.pkg.ui_render
import volery.pkg.window

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
	a.add_plugins(environment_render.EnvironmentPlugin{})
		.add_plugins(pbr.PbrPlugin{})
	a.add_plugins(text.TextPlugin{})
		.add_plugins(ui.UiPlugin{})
		.add_plugins(ui_render.UiRenderPlugin{})
	a.add_plugins(picking.DefaultPickingPlugins{})
		.add_plugins(picking.MeshPickingPlugin{})
		.add_plugins(camera_controller.CameraControllerPlugin{})
	a.add_plugins(tg.TransformGizmoPlugin{})
		.add_plugins(tgr.TransformGizmoRenderPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.group([ecs.system(ModeKeys{}), ecs.system(UpdateLabel{})]))
		.run()
}

// Setup spawns the label, the scene, the light and the camera.
struct Setup {
mut:
	world ecs.WorldAccess
}

fn (mut s Setup) run() ! {
	mut w := s.world.get_mut()
	mut meshes := asset.Assets[mesh.Mesh]{
		store: w.resource[asset.Assets[mesh.Mesh]]().store
	}
	mut materials := asset.Assets[pbr.StandardMaterial]{
		store: w.resource[asset.Assets[pbr.StandardMaterial]]().store
	}
	label := w.spawn(ui.Text{'Click an object to select it'})
	w.insert(label, ui.Node{
		position_type: .absolute
		top:           ui.px(12)
		left:          ui.px(12)
	})!
	w.insert(label, HelpLabel{})!

	// Ground plane (not pickable).
	ground := w.spawn(mesh.Mesh3d{meshes.add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{5, 5}
	}, mesh.PlaneMeshOptions{}))})
	w.insert(ground, pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
		base_color: color.srgb(0.3, 0.3, 0.3)
	})})!
	w.insert(ground, picking.pickable_ignore)!

	// Table: a parent body with child legs, showing local vs world space.
	// The table is selected by default.
	table := w.spawn(mesh.Mesh3d{meshes.add(mesh.cuboid(shape.cuboid(1.5, 0.15, 1.0)))})
	w.insert(table, pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
		base_color: color.srgb(0.8, 0.3, 0.3)
	})})!
	w.insert(table, transform.from_xyz(-2.0, 1.0, 0.0))!
	w.insert(table, tg.TransformGizmoFocus{})!
	w.observe(table, ecs.observer(OnClickSelect{}))
	leg := meshes.add(mesh.cuboid(shape.cuboid(0.1, 0.85, 0.1)))
	leg_material := materials.add(pbr.StandardMaterial{
		base_color: color.srgb(0.6, 0.2, 0.2)
	})
	for p in [math.Vec2{-0.6, 0.4}, math.Vec2{0.6, 0.4}, math.Vec2{-0.6, -0.4}, math.Vec2{0.6, -0.4}] {
		e := w.spawn(mesh.Mesh3d{leg})
		w.insert(e, pbr.MeshMaterial3d[pbr.StandardMaterial]{leg_material})!
		w.insert(e, transform.from_xyz(p.x, -0.5, p.y))!
		w.insert(e, picking.pickable_ignore)!
		w.insert(e, ecs.ChildOf{table})!
	}

	// Standalone cube.
	cube := w.spawn(mesh.Mesh3d{meshes.add(mesh.cuboid(shape.cuboid(1.0, 1.0, 1.0)))})
	w.insert(cube, pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
		base_color: color.srgb(0.3, 0.8, 0.3)
	})})!
	w.insert(cube, transform.from_xyz(2.0, 0.5, 0.0))!
	w.observe(cube, ecs.observer(OnClickSelect{}))

	// Light.
	sun := w.spawn(light.DirectionalLight{
		shadow_maps_enabled: true
	})
	w.insert(sun, transform.from_rotation(math.quat_from_euler(.xyz, -0.8, 0.4, 0.0)))!

	// Camera, flown by the free camera controller.
	eye := math.Vec3{0, 4, 8}
	cam := w.spawn(camera.Camera3d{})
	w.insert(cam, transform.from_translation(eye).looking_at(math.Vec3{}, math.vec3_y))!
	w.insert(cam, camera_controller.FreeCamera{
		yaw:   stdmath.atan2(f64(eye.x), f64(eye.z))
		pitch: -stdmath.atan2(f64(eye.y), stdmath.sqrt(f64(eye.x * eye.x + eye.z * eye.z)))
	})!
	w.insert(cam, tg.TransformGizmoCamera{})!
	win_id := w.component_id[window.PrimaryWindow]() or { return }
	for win in w.entities_with_id(win_id) {
		w.insert_resource(camera_controller.ActiveCameraController{
			target: camera_controller.ControllerTarget{
				camera: cam
				window: win
				kind:   .free
			}
		})
	}
	w.flush()
}

// HelpLabel marks the text showing the gizmo's mode, space and sensitivity.
struct HelpLabel {}

// OnClickSelect moves the gizmo focus to the clicked object (Bevy's
// `on_click_select`).
struct OnClickSelect {
mut:
	ev       ecs.On[picking.PointerClick]
	commands ecs.Commands
	existing ecs.Query[FocusItem]
}

struct FocusItem {
	e ecs.Entity
	_ ecs.With[tg.TransformGizmoFocus]
}

fn (mut o OnClickSelect) run() ! {
	click := o.ev.event()
	if click.button != .primary {
		return
	}
	// Remove the focus from every entity, then focus the clicked one.
	for item in o.existing.iter() {
		o.commands.entity(item.e).remove[tg.TransformGizmoFocus]()
	}
	o.commands.entity(o.ev.entity()).insert(tg.TransformGizmoFocus{})
}

// ModeKeys switches the mode, the space and the scale sensitivity (Bevy's
// radio buttons and slider: `update_radio_button` and `slider_update`).
struct ModeKeys {
	keys ecs.Res[input.ButtonInput[input.KeyCode]]
mut:
	settings ecs.ResMut[tg.TransformGizmoSettings]
}

fn (mut s ModeKeys) run() ! {
	keys := unsafe { &input.ButtonInput[input.KeyCode](s.keys.get()) }
	mut settings := s.settings.get_mut()
	if keys.just_pressed(.digit1) {
		settings.mode = .translate
	} else if keys.just_pressed(.digit2) {
		settings.mode = .rotate
	} else if keys.just_pressed(.digit3) {
		settings.mode = .scale
	}
	if keys.just_pressed(.tab) {
		settings.space = if settings.space == .world { .local } else { .world }
	}
	// The slider: 0.1 to 2.0, step 0.1, precision 2.
	mut step := 0
	if keys.just_pressed(.minus) {
		step = -1
	} else if keys.just_pressed(.equal) {
		step = 1
	}
	if step != 0 {
		v := f32(stdmath.round(f64(settings.scale_sensitivity) * 10) + step) / 10
		settings.scale_sensitivity = if v < 0.1 {
			f32(0.1)
		} else if v > 2.0 {
			f32(2.0)
		} else {
			v
		}
	}
}

struct LabelItem {
mut:
	t &ui.Text
	_ ecs.With[HelpLabel]
}

// UpdateLabel shows the state (Bevy's radio buttons, and
// `toggle_scale_slider`: the sensitivity only in Scale mode).
struct UpdateLabel {
	settings ecs.Res[tg.TransformGizmoSettings]
mut:
	label ecs.Single[LabelItem]
}

fn (mut s UpdateLabel) run() ! {
	settings := s.settings.get()
	mode := match settings.mode {
		.translate { '[Translate] Rotate Scale' }
		.rotate { 'Translate [Rotate] Scale' }
		.scale { 'Translate Rotate [Scale]' }
	}
	space := if settings.space == .world { '[World] Local' } else { 'World [Local]' }
	mut lines := ['Click an object to select it', '1/2/3: ${mode}', 'Tab: ${space}']
	if settings.mode == .scale {
		lines << '-/=: Sensitivity ${settings.scale_sensitivity:.2f}'
	}
	want := lines.join('\n')
	mut item := s.label.get()
	if item.t.text != want {
		item.t.text = want
	}
}
