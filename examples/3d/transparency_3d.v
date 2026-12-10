// transparency_3d: transparency in 3D and what each alpha mode does with it
// (Bevy's 3d/transparency_3d). Every material's alpha fades between 0 and 1:
// the two `mask` spheres pop in and out at their cutoffs (0.5 and 0.1), the
// `blend` cube fades smoothly, the `alpha_to_coverage` cube turns alpha into
// MSAA coverage, and the opaque plane and sphere ignore alpha. The spheres
// are UV spheres (Volery has no icosphere builder).
// Bounded run: the fade runs on a frame clock (0.1 s a frame) and three
// frames are captured, at alpha 0.92, 0.33 and 0.01; it checks which objects
// show in each.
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

// The bounded run's captures: the frame, and the alpha the fade has there.
const capture_frames = [10, 35, 45]
const frame_step = f32(0.1)

fn capture_path(i int) string {
	return 'build/transparency_3d_${i}.png'
}

// fade_alpha is the alpha every material has at time `t` (Bevy's
// `fade_transparency`).
fn fade_alpha(t f32) f32 {
	return stdmath.sinf(t) / 2 + 0.5
}

struct Probe {
mut:
	clip_from_world math.Mat4
	captured        int
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	for i in 0 .. capture_frames.len {
		os.rm(capture_path(i)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'transparency_3d'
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
		.add_systems(app.update, ecs.system(FadeTransparency{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('transparency_3d exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('transparency_3d: ${err}')
		exit(1)
	}
	println('TRANSPARENCY_3D_PASS: mask cutoffs, blend fade, alpha to coverage, opaque unchanged')
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
}

fn (mut s Setup) run() ! {
	mut meshes := s.meshes.get_mut()
	mut materials := s.materials.get_mut()
	// Opaque plane: `alpha_mode` is `opaque` by default.
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{3, 3}
	}, mesh.PlaneMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color: color.srgb(0.3, 0.5, 0.3)
		})})
	// Transparent sphere, `mask`. The colour's alpha channel controls
	// transparency; it starts at 0 and `FadeTransparency` changes it. The
	// cutoff splits it: below is fully transparent, above fully opaque.
	// Transparency has no effect on the object's shadow.
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.sphere(shape.Sphere{ radius: 0.5 },
		mesh.SphereMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color:   color.srgba(0.2, 0.7, 0.1, 0)
			alpha_mode:   .mask
			alpha_cutoff: 0.5
		})})
		.insert(transform.from_xyz(1, 0.5, -1.5))
	// Transparent unlit sphere, `mask` with a low cutoff.
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.sphere(shape.Sphere{ radius: 0.5 },
		mesh.SphereMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color:   color.srgba(0.2, 0.7, 0.1, 0)
			alpha_mode:   .mask
			alpha_cutoff: 0.1
			unlit:        true
		})})
		.insert(transform.from_xyz(-1, 0.5, -1.5))
	// Transparent cube, `blend`. (Bevy's conversion from a colour to a
	// material picks `Blend` when alpha is below 1; here it is set.)
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.cuboid(shape.Cuboid{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color: color.srgba(0.5, 0.5, 1, 0)
			alpha_mode: .blend
		})})
		.insert(transform.from_xyz(0, 0.5, 0))
	// Transparent cube, `alpha_to_coverage`.
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.cuboid(shape.Cuboid{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color: color.srgba(0.5, 1, 0.5, 0)
			alpha_mode: .alpha_to_coverage
		})})
		.insert(transform.from_xyz(-1.5, 0.5, 0))
	// Opaque sphere
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.sphere(shape.Sphere{ radius: 0.5 },
		mesh.SphereMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color: color.srgb(0.7, 0.2, 0.1)
		})})
		.insert(transform.from_xyz(0, 0.5, -1.5))
	// Light
	s.commands.spawn(light.PointLight{ shadow_maps_enabled: true })
		.insert(transform.from_xyz(4, 8, 4))
	// Camera
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(-2, 3, 5).looking_at(math.Vec3{}, math.vec3_y))
}

// FadeTransparency fades the alpha channel of all materials between 0 and 1
// over time (Bevy's `fade_transparency`). Each alpha mode responds in its
// own way:
// - `opaque` ignores the alpha channel: these materials stay opaque.
// - `mask` shows the object while alpha is above the cutoff and hides it
//   below.
// - `blend` fades the object in and out smoothly.
// - `alpha_to_coverage` makes alpha the share of MSAA samples covered. The
//   shader (Bevy's and Volery's) sharpens that around the cutoff, 0.5, to
//   anti-alias textured edges, so with one alpha for the whole cube it
//   shows above 0.5 and hides below.
struct FadeTransparency {
	clock  ecs.Res[vtime.Time[vtime.Empty]]
	frames ecs.Res[app.FrameCount]
mut:
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
}

fn (mut s FadeTransparency) run() ! {
	// A bounded run uses a frame clock, so its captures see a known alpha.
	t := if sdl.interactive() {
		s.clock.get().elapsed_secs()
	} else {
		f32(s.frames.get().count) * frame_step
	}
	alpha := fade_alpha(t)
	mut materials := s.materials.get_mut()
	for id in materials.ids() {
		if mut m := materials.get_mut(id) {
			m.base_color.set_alpha(alpha)
		}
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
	n := int(s.frames.get().count)
	i := capture_frames.index(n)
	if i >= 0 {
		ctx := render.context()
		if ctx.views.len != 1 {
			return error('expected one view, got ${ctx.views.len}')
		}
		v := ctx.views[0]
		mut p := s.probe.get_mut()
		p.clip_from_world = v.clip_from_view.mul_mat4(v.world_from_view.inverse())
		p.captured++
		s.commands.spawn(render.Screenshot{ path: capture_path(i) })
	}
	if n >= capture_frames.last() + 6 {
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

// apart is the largest channel difference between two pixels.
fn apart(a [4]u8, b [4]u8) int {
	mut d := 0
	for i in 0 .. 3 {
		d = stdmath.max(d, stdmath.abs(int(a[i]) - int(b[i])))
	}
	return d
}

fn check(p &Probe) ! {
	if p.captured != capture_frames.len {
		return error('${p.captured} of ${capture_frames.len} frames captured')
	}
	m := p.clip_from_world
	mut imgs := []image.Image{}
	for i in 0 .. capture_frames.len {
		imgs << image.decode(os.read_bytes(capture_path(i))!, .png, false)!
	}
	// Points on each object that the camera sees with nothing in front and
	// only the plane behind.
	points := {
		'plane':                  math.Vec3{2, 0, 1.5}
		'opaque sphere':          math.Vec3{-0.152, 0.904, -1.247}
		'mask 0.5 sphere':        math.Vec3{1.309, 0.655, -1.139}
		'unlit mask 0.1 sphere':  math.Vec3{-0.691, 0.655, -1.139}
		'blend cube':             math.Vec3{0, 0.5, 0.5}
		'alpha to coverage cube': math.Vec3{-1.5, 0.5, 0.5}
	}
	mut px := map[string][][4]u8{}
	for name, at in points {
		for img in imgs {
			px[name] << pixel(&img, m, at)
		}
	}
	names := ['alpha 0.92', 'alpha 0.33', 'alpha 0.01']
	// Opaque materials ignore alpha: the same in every capture.
	for name in ['plane', 'opaque sphere'] {
		v := px[name]
		if apart(v[0], v[1]) > 6 || apart(v[0], v[2]) > 6 {
			return error('${name} changes with alpha: ${v}')
		}
	}
	if int(px['plane'][0][1]) < int(px['plane'][0][0]) + 15 {
		return error('plane is ${px['plane'][0]}, want green')
	}
	if int(px['opaque sphere'][0][0]) < int(px['opaque sphere'][0][1]) + 30 {
		return error('opaque sphere is ${px['opaque sphere'][0]}, want red')
	}
	// Mask 0.5 and alpha to coverage: shown at 0.92, gone at 0.33 and 0.01.
	for name in ['mask 0.5 sphere', 'alpha to coverage cube'] {
		v := px[name]
		if int(v[0][1]) < int(v[0][0]) + 30 || apart(v[0], v[2]) < 25 {
			return error('${name} at ${names[0]} is ${v[0]} (without it ${v[2]}), want it shown, green')
		}
		if apart(v[1], v[2]) > 6 {
			return error('${name} at ${names[1]} is ${v[1]}, want it hidden as at ${names[2]}: ${v[2]}')
		}
	}
	// Mask 0.1, unlit: the same flat green at 0.92 and 0.33, gone at 0.01.
	u := px['unlit mask 0.1 sphere']
	if apart(u[0], u[1]) > 6 || int(u[0][1]) < int(u[0][0]) + 60 {
		return error('unlit mask 0.1 sphere is ${u[0]} and ${u[1]}, want the same green in both')
	}
	if apart(u[1], u[2]) < 40 {
		return error('unlit mask 0.1 sphere at ${names[2]} is ${u[2]}, want it hidden')
	}
	// Blend: fades with alpha.
	b := px['blend cube']
	if int(b[0][2]) < int(b[0][0]) + 30 {
		return error('blend cube at ${names[0]} is ${b[0]}, want blue')
	}
	if apart(b[1], b[2]) < 15 || apart(b[0], b[2]) < apart(b[1], b[2]) + 15 {
		return error('blend cube does not fade with alpha: ${b}')
	}
}
