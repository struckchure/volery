// two_passes: two 3D passes to the same window from different viewpoints
// (Bevy's 3d/two_passes). A second camera with `order: 1` and no clear
// draws the same cube and plane again, from the other side, on top of the
// first camera's picture.
// Bounded run: it checks that there are two views and that the capture
// holds the cube and the plane where each camera projects them.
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

const capture = 'build/two_passes.png'

struct Probe {
mut:
	// clip-from-world of the first and the second camera
	clip_from_world []math.Mat4
	captured        bool
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'two_passes'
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
		.add_plugins(sdl.SdlPlugin{})
		.insert_resource(Probe{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('two_passes exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('two_passes: ${err}')
		exit(1)
	}
	println('TWO_PASSES_PASS: both cameras drew the scene into one picture')
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
}

fn (mut s Setup) run() ! {
	// Plane
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{2.5, 2.5}
	}, mesh.PlaneMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.srgb(0.3, 0.5, 0.3)
		})})
	// Cube
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.srgb(0.8, 0.7, 0.6)
		})})
		.insert(transform.from_xyz(0, 0.5, 0))
	// Light
	s.commands.spawn(light.PointLight{ shadow_maps_enabled: true })
		.insert(transform.from_xyz(4, 8, 4))
	// Camera
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(-2, 2.5, 5).looking_at(math.Vec3{}, math.vec3_y))
	// camera
	s.commands.spawn(camera.Camera3d{})
		.insert(camera.Camera{
			// renders after / on top of the main camera
			order:       1
			clear_color: camera.ClearColorConfig{
				kind: .none
			}
		})
		.insert(transform.from_xyz(10, 10, -5).looking_at(math.Vec3{}, math.vec3_y))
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
		if ctx.views.len != 2 {
			return error('expected two views, got ${ctx.views.len}')
		}
		mut p := s.probe.get_mut()
		for v in ctx.views {
			p.clip_from_world << v.clip_from_view.mul_mat4(v.world_from_view.inverse())
		}
		p.captured = true
		s.commands.spawn(render.Screenshot{ path: capture })
	}
	if n >= 16 {
		s.exit.write(app.AppExit.success())
	}
}

// screen returns the capture's pixel coordinates of world point `p`.
fn screen(img &image.Image, m math.Mat4, p math.Vec3) math.Vec2 {
	ndc := m.project_point3(p)
	return math.Vec2{(ndc.x * 0.5 + 0.5) * f32(img.width), (0.5 - ndc.y * 0.5) * f32(img.height)}
}

fn pixel(img &image.Image, at math.Vec2) [4]u8 {
	return img.pixel_rgba8(u32(at.x), u32(at.y))
}

// inside says whether `p` is inside the convex quad `q` (corners in order).
fn inside(p math.Vec2, q []math.Vec2) bool {
	mut sign := 0
	for i in 0 .. q.len {
		a := q[i]
		b := q[(i + 1) % q.len]
		cross := (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x)
		side := if cross > 0 { 1 } else { -1 }
		if sign != 0 && side != sign {
			return false
		}
		sign = side
	}
	return true
}

fn is_beige(p [4]u8) bool {
	return int(p[0]) > int(p[2]) + 15 && int(p[0]) > 70 && p[1] > p[2]
}

fn is_green(p [4]u8) bool {
	return int(p[1]) > int(p[0]) + 12 && int(p[1]) > int(p[2]) + 12
}

fn check(p &Probe) ! {
	if !p.captured {
		return error('no capture')
	}
	img := image.decode(os.read_bytes(capture)!, .png, false)!
	first := p.clip_from_world[0]
	second := p.clip_from_world[1]
	// The first camera's cube is still there: the second camera did not clear.
	top := math.Vec3{0, 1, 0}
	kept := pixel(&img, screen(&img, first, top))
	if !is_beige(kept) {
		return error('cube top as the first camera sees it is ${kept}, want beige')
	}
	// The second camera drew the cube too, somewhere else.
	again := pixel(&img, screen(&img, second, top))
	if !is_beige(again) || screen(&img, first, top).distance(screen(&img, second, top)) < 50 {
		return error('cube top as the second camera sees it is ${again}, want beige')
	}
	// The second pass is on top: a corner of its plane covers the front face
	// of the first camera's cube.
	corner := screen(&img, second, math.Vec3{-2, 0, 2})
	mut face := []math.Vec2{}
	for c in [math.Vec3{-0.5, 0, 0.5}, math.Vec3{0.5, 0, 0.5}, math.Vec3{0.5, 1, 0.5},
		math.Vec3{-0.5, 1, 0.5}] {
		face << screen(&img, first, c)
	}
	if !inside(corner, face) {
		return error("the second camera's plane corner ${corner} is not over the first camera's cube face ${face}")
	}
	over := pixel(&img, corner)
	if !is_green(over) {
		return error("where the second plane covers the first cube is ${over}, want the plane's green")
	}
}
