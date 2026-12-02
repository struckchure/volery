// 3d_scene: a cube on a circular base, lit by a point light that casts
// shadows, seen through a perspective camera with Bevy's default look
// (Bevy's 3d/3d_scene). Bounded run: it projects points of the scene with
// the camera's own matrices and checks the pixels there: the cube's blue,
// the white base where it is lit, and the base darker where the cube
// shadows it.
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
import volery.pkg.image
import volery.pkg.input
import volery.pkg.light
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.transform
import volery.pkg.window

const capture = 'build/3d_scene.png'

struct Probe {
mut:
	clip_from_world math.Mat4
	captured        bool
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:        '3d_scene'
				resolution:   window.WindowResolution.new(640, 480)
				present_mode: if os.getenv('VOLERY_PROBE_NO_VSYNC') == '1' {
					.immediate
				} else {
					.auto_vsync
				}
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
		.add_plugins(sdl.SdlPlugin{})
		.insert_resource(Probe{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('3d_scene exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('3d_scene: ${err}')
		exit(1)
	}
	println('3D_SCENE_PASS: cube, lit base and shadow')
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
}

fn (mut s Setup) run() ! {
	// circular base
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.circle(shape.Circle{ radius: 4 },
		mesh.CircleMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.color_white
		})})
		.insert(transform.from_rotation(math.quat_from_rotation_x(-f32(stdmath.pi / 2))))
	// cube
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.srgb_u8(124, 144, 255)
		})})
		.insert(transform.from_xyz(0, 0.5, 0))
	// light
	s.commands.spawn(light.PointLight{ shadow_maps_enabled: true })
		.insert(transform.from_xyz(4, 8, 4))
	// camera
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(-2.5, 4.5, 9).looking_at(math.Vec3{}, math.vec3_y))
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
	n := s.frames.get().count
	if n == 10 {
		ctx := render.context()
		if ctx.views.len != 1 {
			return error('expected one view, got ${ctx.views.len}')
		}
		v := ctx.views[0]
		mut p := s.probe.get_mut()
		p.clip_from_world = v.clip_from_view.mul_mat4(v.world_from_view.inverse())
		p.captured = true
		s.commands.spawn(render.Screenshot{ path: capture })
	}
	if n >= 16 {
		s.exit.write(app.AppExit.success())
	}
}

// pixel returns the capture's pixel where world point `p` projects.
fn pixel(img &image.Image, m math.Mat4, p math.Vec3) [4]u8 {
	ndc := m.project_point3(p)
	x := (ndc.x * 0.5 + 0.5) * f32(img.width)
	y := (0.5 - ndc.y * 0.5) * f32(img.height)
	return img.pixel_rgba8(u32(x), u32(y))
}

fn luma(p [4]u8) int {
	return (int(p[0]) * 3 + int(p[1]) * 6 + int(p[2])) / 10
}

fn check(p &Probe) ! {
	if !p.captured {
		return error('no capture')
	}
	img := image.decode(os.read_bytes(capture)!, .png, false)!
	// The cube's lit top, its front face, the base in light and in shadow
	// (the light is at (4, 8, 4): the shadow falls towards -x, -z).
	top := pixel(&img, p.clip_from_world, math.Vec3{0, 1, 0})
	front := pixel(&img, p.clip_from_world, math.Vec3{0, 0.5, 0.5})
	lit := pixel(&img, p.clip_from_world, math.Vec3{2, 0, 2})
	shadow := pixel(&img, p.clip_from_world, math.Vec3{-1.1, 0, -0.6})
	for name, px in {
		'cube top':   top
		'cube front': front
	} {
		if int(px[2]) < int(px[0]) + 30 || luma(px) < 40 {
			return error('${name} is ${px}, want a lit blue')
		}
	}
	if luma(lit) < 120 || stdmath.abs(int(lit[0]) - int(lit[2])) > 30 {
		return error('lit base is ${lit}, want bright white')
	}
	if luma(shadow) * 2 > luma(lit) {
		return error('shadowed base ${shadow} is not darker than the lit base ${lit}')
	}
}
