// lighting: the three punctual light kinds on one floor (after Bevy's
// 3d/lighting): a red point light, a green spot light aimed at the floor
// and a dim white directional light with shadows, with a few objects that
// cast shadows. Bounded run: it checks where each light lands by its
// colour: red under the point light, green inside the spot cone but not
// outside it, and the directional light's shadow behind the box.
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

const capture = 'build/lighting.png'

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
				title:        'lighting'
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
		.insert_resource(light.GlobalAmbientLight{ brightness: 20 })
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('lighting exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('lighting: ${err}')
		exit(1)
	}
	println('LIGHTING_PASS: point, spot and directional lights')
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
}

fn (mut s Setup) run() ! {
	white := s.materials.get_mut().add(pbr.StandardMaterial{
		base_color:           color.srgb(0.8, 0.8, 0.8)
		perceptual_roughness: 1
	})
	// floor
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{
			x: 6
			y: 6
		}
	}, mesh.PlaneMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{white})
	// a box and a sphere
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{white})
		.insert(transform.from_xyz(0, 0.5, 0))
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.sphere(shape.Sphere{ radius: 0.5 },
		mesh.SphereMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{white})
		.insert(transform.from_xyz(-2.5, 0.5, 1))
	// red point light, low over the floor on the left
	s.commands.spawn(light.PointLight{
		color:     color.srgb(1, 0, 0)
		intensity: 100000
		range:     6
	})
		.insert(transform.from_xyz(-3, 1, -2))
	// green spot light, straight down on the right
	s.commands.spawn(light.SpotLight{
		color:       color.srgb(0, 1, 0)
		intensity:   400000
		range:       10
		inner_angle: 0.3
		outer_angle: 0.4
	})
		.insert(transform.from_xyz(3, 4, -1).looking_at(math.Vec3{3, 0, -1}, math.vec3_z))
	// dim white sun from the front left, casting shadows behind the box
	s.commands.spawn(light.DirectionalLight{
		illuminance:         2000
		shadow_maps_enabled: true
	})
		.insert(transform.from_xyz(-2, 4, 4).looking_at(math.Vec3{}, math.vec3_y))
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(0, 6, 9).looking_at(math.Vec3{0, 0, -0.5}, math.vec3_y))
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
		v := render.context().views[0]
		mut p := s.probe.get_mut()
		p.clip_from_world = v.clip_from_view.mul_mat4(v.world_from_view.inverse())
		p.captured = true
		s.commands.spawn(render.Screenshot{ path: capture })
	}
	if n >= 16 {
		s.exit.write(app.AppExit.success())
	}
}

fn pixel(img &image.Image, m math.Mat4, p math.Vec3) [4]u8 {
	ndc := m.project_point3(p)
	return img.pixel_rgba8(u32((ndc.x * 0.5 + 0.5) * f32(img.width)), u32((0.5 - ndc.y * 0.5) * f32(img.height)))
}

fn luma(p [4]u8) int {
	return (int(p[0]) * 3 + int(p[1]) * 6 + int(p[2])) / 10
}

fn check(p &Probe) ! {
	if !p.captured {
		return error('no capture')
	}
	img := image.decode(os.read_bytes(capture)!, .png, false)!
	m := p.clip_from_world
	red := pixel(&img, m, math.Vec3{-3, 0, -2})
	if int(red[0]) < int(red[1]) + 40 || int(red[0]) < int(red[2]) + 40 {
		return error('floor under the point light is ${red}, want red')
	}
	green := pixel(&img, m, math.Vec3{3, 0, -1})
	if int(green[1]) < int(green[0]) + 40 || int(green[1]) < int(green[2]) + 40 {
		return error('floor inside the spot cone is ${green}, want green')
	}
	// 2.5 m from the spot's axis: beyond a 0.4 rad cone from 4 m up.
	outside := pixel(&img, m, math.Vec3{3, 0, 1.6})
	if int(outside[1]) > int(outside[0]) + 20 {
		return error('floor outside the spot cone is ${outside}, want no green')
	}
	// The sun shines from (-2, 4, 4): the box's shadow falls towards +x, -z.
	lit := pixel(&img, m, math.Vec3{1.2, 0, 2.2})
	shadow := pixel(&img, m, math.Vec3{0.9, 0, -0.9})
	if luma(shadow) + 15 > luma(lit) {
		return error('floor behind the box ${shadow} is not darker than in the sun ${lit}')
	}
	_ = stdmath.pi
}
