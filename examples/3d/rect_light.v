// rect_light (Bevy's `examples/3d/rect_light.rs`): a sphere on a metallic
// floor lit by two rectangular area lights, a red one above the sphere and
// a tall blue one facing it from behind, with their light gizmos. Arrow
// Up/Down change the floor's roughness and G toggles the gizmos, as in
// Bevy. Bounded run: it captures one frame and checks that each light
// colours its own part of the scene (the sphere's top and the floor's
// glossy reflection of each light) and that nothing lights the blue light's
// back. Simplified from Bevy: no help text and no free camera.
import math as stdmath
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.environment_render
import volery.pkg.gizmos
import volery.pkg.gizmos_render
import volery.pkg.image
import volery.pkg.input
import volery.pkg.light
import volery.pkg.light_gizmos
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.transform
import volery.pkg.window

const capture = 'build/rect_light.png'

struct FloorMaterial {
mut:
	handle ?asset.Handle[pbr.StandardMaterial]
}

struct Probe {
mut:
	clip_from_world math.Mat4
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'rect_light'
				resolution: window.WindowResolution.new(640, 480)
			}
		})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
	a.add_plugins(environment_render.EnvironmentPlugin{})
		.add_plugins(pbr.PbrPlugin{})
		.add_plugins(gizmos_render.GizmoRenderPlugin{})
		.add_plugins(light_gizmos.LightGizmoPlugin{})
		.add_plugins(sdl.SdlPlugin{})
		.insert_resource(FloorMaterial{})
		.insert_resource(Probe{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(AdjustRoughness{}))
		.add_systems(app.update, ecs.system(ToggleGizmos{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('rect_light exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('rect_light: ${err}')
		exit(1)
	}
	println('RECT_LIGHT_PASS: red and blue rect lights land where they face')
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	floor     ecs.ResMut[FloorMaterial]
}

// Setup is Bevy's `setup`: a sphere on a reflective floor, lit by two
// rectangular area lights.
fn (mut s Setup) run() ! {
	floor_material := s.materials.get_mut().add(pbr.StandardMaterial{
		base_color:           color.color_white
		metallic:             1
		perceptual_roughness: 0.6
	})
	s.floor.get_mut().handle = floor_material
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{10, 10}
	}, mesh.PlaneMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{floor_material})
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.sphere(shape.Sphere{ radius: 1 },
		mesh.SphereMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.color_white
		})})
		.insert(transform.from_xyz(0, 1, 0))
	// Lights
	s.commands.spawn(light.RectLight{
		color:     color.srgb(1, 0.3, 0.2)
		intensity: 100000
		width:     2
		height:    1
		range:     20
	})
		.insert(light_gizmos.LightGizmo{})
		.insert(transform.from_xyz(1, 3, 1).looking_at(math.vec3_y, math.vec3_y))
	s.commands.spawn(light.RectLight{
		color:     color.srgb(0.5, 0.7, 1)
		intensity: 800000
		width:     1.5
		height:    4
		range:     20
	})
		.insert(light_gizmos.LightGizmo{})
		.insert(transform.Transform{
			translation: math.Vec3{-2, 1.5, -3}
			rotation:    math.quat_from_rotation_y(f32(stdmath.pi))
		})
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(-8, 5, 8).looking_at(math.vec3_y, math.vec3_y))
}

// AdjustRoughness is Bevy's `adjust_roughness`.
struct AdjustRoughness {
	keys  ecs.Res[input.ButtonInput[input.KeyCode]]
	floor ecs.Res[FloorMaterial]
mut:
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
}

fn (mut s AdjustRoughness) run() ! {
	keys := s.keys.get()
	delta := if keys.pressed(.arrow_up) {
		f32(0.005)
	} else if keys.pressed(.arrow_down) {
		f32(-0.005)
	} else {
		return
	}
	h := s.floor.get().handle or { return }
	mut m := s.materials.get_mut().get_mut(h.id) or { return }
	r := m.perceptual_roughness + delta
	m.perceptual_roughness = if r < 0 {
		0
	} else if r > 1 {
		1
	} else {
		r
	}
	println('roughness: ${m.perceptual_roughness:.2f}')
}

// ToggleGizmos is Bevy's `toggle_gizmos`.
struct ToggleGizmos {
	keys ecs.Res[input.ButtonInput[input.KeyCode]]
mut:
	configs ecs.ResMut[gizmos.GizmoConfigStore]
}

fn (mut s ToggleGizmos) run() ! {
	if !s.keys.get().just_pressed(.key_g) {
		return
	}
	mut store := s.configs.get_mut()
	style := store.get('light')
	store.set('light', gizmos.GizmoConfig{ ...style, enabled: !style.enabled })
}

struct Capture {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	probe    ecs.ResMut[Probe]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	match s.frames.get().count {
		10 {
			ctx := render.context()
			v := ctx.views[0]
			s.probe.get_mut().clip_from_world = v.clip_from_view.mul_mat4(v.world_from_view.inverse())
			s.commands.spawn(render.Screenshot{ path: capture })
		}
		16 {
			s.exit.write(app.AppExit.success())
		}
		else {}
	}
}

fn pixel(img &image.Image, m math.Mat4, p math.Vec3) [4]u8 {
	ndc := m.project_point3(p)
	x := (ndc.x * 0.5 + 0.5) * f32(img.width)
	y := (0.5 - ndc.y * 0.5) * f32(img.height)
	return img.pixel_rgba8(u32(x), u32(y))
}

fn check(p &Probe) ! {
	img := image.decode(os.read_bytes(capture)!, .png, false)!
	m := p.clip_from_world
	// The sphere's top, under the red light.
	top := pixel(&img, m, math.Vec3{0.2, 1.98, 0.2})
	if int(top[0]) < 60 || int(top[0]) < int(top[2]) + 30 {
		return error('the sphere top ${top} is not lit red')
	}
	// The floor's glossy reflections of each light, seen from the camera:
	// the mirror points on the floor of the lights' centres.
	red := pixel(&img, m, math.Vec3{-2.4, 0, 3.6})
	if int(red[0]) < 30 || int(red[0]) < int(red[2]) + 15 {
		return error('the floor under the red light ${red} is not red')
	}
	blue := pixel(&img, m, math.Vec3{-3.4, 0, -0.5})
	if int(blue[2]) < 30 || int(blue[2]) < int(blue[0]) + 15 {
		return error('the floor in front of the blue light ${blue} is not blue')
	}
	// Behind the blue light (it faces +z): no blue.
	behind := pixel(&img, m, math.Vec3{-2, 0, -7})
	if int(behind[2]) > int(blue[2]) / 3 {
		return error('the floor behind the blue light ${behind} is lit (${blue} in front)')
	}
}
