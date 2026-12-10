// parenting: parent and child entities, and how a parent's transform reaches
// its descendants (Bevy's 3d/parenting): a cube that turns about its x axis
// with a second cube as its child, which is carried round with it.
// Bounded run: it checks that the parent has turned, that the child's
// `GlobalTransform` is the parent's transform applied to the child's own,
// and that both cubes are drawn where that puts them.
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
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.window

const capture = 'build/parenting.png'

struct Probe {
mut:
	parent          ecs.Entity
	child           ecs.Entity
	clip_from_world math.Mat4
	// where the child's centre is when the frame is captured
	child_at math.Vec3
	captured bool
}

// Rotator marks the entities that turn.
struct Rotator {}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'parenting'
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
		.add_systems(app.update, ecs.system(RotatorSystem{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('parenting exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	angle := check(a.world()) or {
		eprintln('parenting: ${err}')
		exit(1)
	}
	println('PARENTING_PASS: the parent turned ${angle:.2f} rad and carried its child')
}

struct RotatorItem {
	_ ecs.With[Rotator]
mut:
	tf &transform.Transform
}

// RotatorSystem turns the parent, which turns the child with it (Bevy's
// `rotator_system`).
struct RotatorSystem {
	clock ecs.Res[vtime.Time[vtime.Empty]]
mut:
	q ecs.Query[RotatorItem]
}

fn (mut s RotatorSystem) run() ! {
	for mut item in s.q.iter_mut() {
		item.tf.rotate_x(3 * s.clock.get().delta_secs())
	}
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	probe     ecs.ResMut[Probe]
}

// run sets up a "parent" cube and a "child" cube.
fn (mut s Setup) run() ! {
	cube := s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{
		half_size: math.Vec3{1, 1, 1}
	}))
	cube_material := s.materials.get_mut().add(pbr.StandardMaterial{
		base_color: color.srgb(0.8, 0.7, 0.6)
	})
	// parent cube
	parent := s.commands.spawn(mesh.Mesh3d{cube})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{cube_material})
		.insert(transform.from_xyz(0, 0, 1))
		.insert(Rotator{}).id()
	// child cube
	child := s.commands.spawn(mesh.Mesh3d{cube})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{cube_material})
		.insert(transform.from_xyz(0, 0, 3))
		.insert(ecs.ChildOf{parent}).id()
	// light
	s.commands.spawn(light.PointLight{})
		.insert(transform.from_xyz(4, 5, -4))
	// camera
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(5, 10, 10).looking_at(math.Vec3{}, math.vec3_y))
	mut p := s.probe.get_mut()
	p.parent = parent
	p.child = child
}

struct Capture {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	probe    ecs.ResMut[Probe]
	rotators ecs.Query[RotatorItem]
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
		for item in s.rotators.iter_mut() {
			p.child_at = item.tf.transform_point(math.Vec3{0, 0, 3})
		}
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

// check returns the angle the parent has turned.
fn check(w &ecs.World) !f32 {
	p := w.resource[Probe]()
	if !p.captured {
		return error('no capture')
	}
	parent := w.get[transform.Transform](p.parent) or { return error('the parent has no Transform') }
	local := w.get[transform.Transform](p.child) or { return error('the child has no Transform') }
	global := w.get[transform.GlobalTransform](p.child) or {
		return error('the child has no GlobalTransform')
	}
	_, angle := parent.rotation.to_axis_angle()
	if angle < 0.1 {
		return error('the parent turned only ${angle} rad')
	}
	// The child's own transform never changes; its place in the world is the
	// parent's transform applied to it.
	if local.translation.distance(math.Vec3{0, 0, 3}) > 1e-6 {
		return error("the child's local translation changed to ${local.translation}")
	}
	want := parent.transform_point(local.translation)
	got := global.translation()
	if got.distance(want) > 1e-3 {
		return error('child GlobalTransform is at ${got}, want ${want}')
	}
	if got.distance(math.Vec3{0, 0, 4}) < 0.2 {
		return error('the child is still at its starting place ${got}')
	}
	if !global.rotation().abs_diff_eq(parent.rotation, 1e-3)
		&& !global.rotation().abs_diff_eq(parent.rotation.neg(), 1e-3) {
		return error("child world rotation ${global.rotation()} is not the parent's ${parent.rotation}")
	}
	img := image.decode(os.read_bytes(capture)!, .png, false)!
	for name, at in {
		'parent cube': math.Vec3{0, 0, 1}
		'child cube':  p.child_at
	} {
		px := pixel(&img, p.clip_from_world, at)
		if int(px[0]) < int(px[2]) + 8 {
			return error("${name} at ${at} is ${px}, want the cubes' warm beige")
		}
	}
	return angle
}
