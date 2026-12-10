// spherical_area_lights: how a point light's radius changes its lighting
// (Bevy's 3d/spherical_area_lights): six blue lights of growing radius, from
// a point to a sphere 0.33 across, in a row over a glossy dark floor, each
// drawn as an unlit sphere of its own size. Bounded run: it finds each
// light's reflection in the floor and checks that the reflection is there
// and that it gets wider as the radius grows.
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

const capture = 'build/spherical_area_lights.png'
const count = 6
const camera_at = math.Vec3{0.2, 1.5, 2.5}

struct Probe {
mut:
	clip_from_world math.Mat4
	captured        bool
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.insert_resource(light.GlobalAmbientLight{ brightness: 60 })
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'spherical_area_lights'
				resolution: window.WindowResolution.new(960, 540)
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
		eprintln('spherical_area_lights exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	widths := check(a.world().resource[Probe]()) or {
		eprintln('spherical_area_lights: ${err}')
		exit(1)
	}
	println('SPHERICAL_AREA_LIGHTS_PASS: reflection widths in pixels by radius: ${widths}')
}

// light_x and light_radius give light `i` its place in the row and its size.
fn light_x(i int) f32 {
	return -2 + f32(i) / count * 4
}

fn light_radius(i int) f32 {
	return f32(i) / count * 0.4
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
}

fn (mut s Setup) run() ! {
	// camera
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_translation(camera_at).looking_at(math.Vec3{}, math.vec3_y))
	// plane
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{50, 50}
	}, mesh.PlaneMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color:           color.srgb(0.2, 0.2, 0.2)
			perceptual_roughness: 0.08
		})})
	ball := s.meshes.get_mut().add(mesh.sphere(shape.Sphere{ radius: 1 }, mesh.SphereMeshOptions{
		sectors: 120
		stacks:  64
	}))
	for i in 0 .. count {
		radius := light_radius(i)
		// sphere light
		sphere := s.commands.spawn(mesh.Mesh3d{ball})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
				base_color: color.srgb(0.5, 0.5, 1)
				unlit:      true
			})})
			.insert(transform.from_xyz(light_x(i), 0.3, 0).with_scale(math.Vec3{radius, radius, radius})).id()
		s.commands.spawn(light.PointLight{
			radius: radius
			color:  color.srgb(0.2, 0.2, 1)
		})
			.insert(
			// Volery's lights do not require a `Transform` as Bevy's do: without
			// one the light stays at the origin instead of following its parent.
			transform.Transform{})
			.insert(ecs.ChildOf{sphere})
	}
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

// spot returns the capture's pixel coordinates of world point `p`.
fn spot(img &image.Image, m math.Mat4, p math.Vec3) (int, int) {
	ndc := m.project_point3(p)
	return int((ndc.x * 0.5 + 0.5) * f32(img.width)), int((0.5 - ndc.y * 0.5) * f32(img.height))
}

fn check(p &Probe) ![]int {
	if !p.captured {
		return error('no capture')
	}
	img := image.decode(os.read_bytes(capture)!, .png, false)!
	m := p.clip_from_world
	mut widths := []int{}
	for i in 0 .. count {
		// The floor mirrors the light: its reflection is seen where the line
		// from the camera to the light's mirror image crosses the floor.
		mirror := math.Vec3{light_x(i), -0.3, 0}
		t := camera_at.y / (camera_at.y - mirror.y)
		x, y := spot(&img, m, camera_at.lerp(mirror, t))
		centre := int(img.pixel_rgba8(u32(x), u32(y))[0])
		// All the lights are pure blue, so the floor's red channel stays low
		// except where a reflection saturates it. The floor near the camera
		// is the reference.
		floor := int(img.pixel_rgba8(u32(x), img.height - 10)[0])
		if centre < floor + 50 {
			return error("light ${i}: the floor at its reflection (${x}, ${y}) has red ${centre}, no brighter than the floor's ${floor}")
		}
		// The reflection's width: the run of bright pixels through its centre.
		// Each reflection is a flat bright disc with a sharp rim.
		edge := centre - 20
		mut left := x
		for left > 0 && int(img.pixel_rgba8(u32(left - 1), u32(y))[0]) > edge {
			left--
		}
		mut right := x
		for right < int(img.width) - 1 && int(img.pixel_rgba8(u32(right + 1), u32(y))[0]) > edge {
			right++
		}
		widths << right - left + 1
	}
	for i in 1 .. count {
		if widths[i] < widths[i - 1] + 20 {
			return error('reflection widths ${widths} do not grow with the radius at light ${i}')
		}
	}
	// The unlit spheres show the lights' own sizes: none for radius 0, and
	// the largest covers its centre and a point 0.3 to the side.
	big := math.Vec3{light_x(count - 1), 0.3, 0}
	for at in [big, big + math.Vec3{0.3, 0, 0}] {
		sx, sy := spot(&img, m, at)
		px := img.pixel_rgba8(u32(sx), u32(sy))
		if int(px[2]) < int(px[0]) + 40 || stdmath.abs(int(px[0]) - int(px[1])) > 12 {
			return error('largest sphere at ${at} is ${px}, want its flat light blue')
		}
	}
	return widths
}
