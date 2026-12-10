// orthographic: a 3D orthographic view, as for isometric games or CAD
// (Bevy's 3d/orthographic): four cubes on a green plane seen from a corner
// through an orthographic camera that always shows 6 world units of height.
// Bounded run: it checks with the view's own matrices that 6 units fill the
// window's height and that distance does not shrink a cube, then checks the
// pixels of the plane and of the nearest and farthest cube.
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

const capture = 'build/orthographic.png'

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
				title:      'orthographic'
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
		eprintln('orthographic exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('orthographic: ${err}')
		exit(1)
	}
	println('ORTHOGRAPHIC_PASS: 6 units fill the height, cubes keep their size with distance')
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
		.insert(camera.Projection.from_orthographic(camera.OrthographicProjection{
			// 6 world units over the window's height.
			scaling_mode: camera.ScalingMode{
				kind: .fixed_vertical
				a:    6
			}
		}))
		.insert(transform.from_xyz(5, 5, 5).looking_at(math.Vec3{}, math.vec3_y))
	// plane
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{2.5, 2.5}
	}, mesh.PlaneMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.srgb(0.3, 0.5, 0.3)
		})})
	// cubes
	for at in [[f32(1.5), 1.5], [f32(1.5), -1.5], [f32(-1.5), 1.5], [f32(-1.5), -1.5]] {
		s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{}))})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
				base_color: color.srgb(0.8, 0.7, 0.6)
			})})
			.insert(transform.from_xyz(at[0], 0.5, at[1]))
	}
	// light
	s.commands.spawn(light.PointLight{})
		.insert(transform.from_xyz(3, 8, 5))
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

fn check(p &Probe) ! {
	if !p.captured {
		return error('no capture')
	}
	m := p.clip_from_world
	// The camera looks from (5, 5, 5) at the origin, so its up axis is
	// (-1, 2, -1) normalised. Three units along it from the centre is the
	// top edge of a view 6 units high.
	up := math.Vec3{-1, 2, -1}.normalize()
	top_edge := m.project_point3(up.mul_scalar(3))
	if stdmath.abs(top_edge.y - 1) > 0.01 || stdmath.abs(top_edge.x) > 0.01 {
		return error('3 units up from the centre lands at ndc ${top_edge}, want the top edge (0, 1)')
	}
	// A cube's height on screen is the same next to the camera and far away.
	near_h := m.project_point3(math.Vec3{1.5, 1, 1.5}).y - m.project_point3(math.Vec3{1.5, 0, 1.5}).y
	far_h := m.project_point3(math.Vec3{-1.5, 1, -1.5}).y - m.project_point3(math.Vec3{-1.5, 0, -1.5}).y
	if near_h <= 0 || stdmath.abs(near_h - far_h) > 0.001 {
		return error('cube heights differ with distance: near ${near_h}, far ${far_h}')
	}
	img := image.decode(os.read_bytes(capture)!, .png, false)!
	// Not the origin: the nearest cube's corner (1, 1, 1) is on the camera's
	// line to it.
	plane := pixel(&img, m, math.Vec3{-0.5, 0, -0.5})
	if int(plane[1]) < int(plane[0]) + 15 || int(plane[1]) < int(plane[2]) + 15 {
		return error('plane is ${plane}, want green')
	}
	for name, at in {
		'nearest cube':  math.Vec3{1.5, 1, 1.5}
		'farthest cube': math.Vec3{-1.5, 1, -1.5}
	} {
		px := pixel(&img, m, at)
		if int(px[0]) < int(px[2]) + 15 || int(px[0]) < 60 || int(px[1]) < int(px[2]) {
			return error("${name} top is ${px}, want the cubes' warm beige")
		}
	}
	// Outside the plane the clear colour shows: nothing green or beige.
	outside := pixel(&img, m, math.Vec3{-4, 0, 4})
	if int(outside[1]) > int(outside[0]) + 15 || int(outside[0]) > 90 {
		return error('beside the plane is ${outside}, want the clear colour')
	}
}
