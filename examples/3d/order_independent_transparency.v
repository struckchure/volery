// order_independent_transparency (Bevy's
// `examples/3d/order_independent_transparency.rs`): simple scenes where
// sorted alpha blending breaks and order-independent transparency (OIT)
// fixes it. Bounded run: it captures Bevy's "three balls" (blend,
// premultiplied and add), "stacked quads" (with and without OIT) and
// "opaque occlusion test" scenes, then a Volery check scene: two unlit
// half-transparent quads crossing at the origin, so each is in front on one
// side, between an opaque strip in front and an opaque plate behind. Sorted
// blending puts one quad over the other everywhere; with OIT every pixel
// must match the colour blended in depth order, the strip must hide them and
// the plate must show through them.
//
// Simplified from Bevy: no UI, drag rotation or keys; Bevy's auto-instancing
// and custom-material scenes are left out (they need its slice_square
// texture and custom OIT shaders).
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.environment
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

const capture_dir = 'build/order_independent_transparency'

// A scene and whether the camera has OIT.
struct Shot {
	name  string
	scene int
	oit   bool
	msaa  bool
}

const shots = [
	Shot{'spheres', 0, true, false},
	Shot{'quads', 1, true, false},
	Shot{'quads_sorted', 1, false, false},
	Shot{'occlusion', 2, true, false},
	Shot{'check', 3, true, false},
	Shot{'check_sorted', 3, false, false},
	// OIT needs MSAA off: with MSAA the camera logs one error and draws
	// sorted transparency.
	Shot{'check_msaa', 3, true, true},
]!

// frames_per_shot leaves time for new pipelines to compile.
const frames_per_shot = 12

// SceneItem marks the entities of the shown scene.
struct SceneItem {}

struct SceneEntity {
	id     ecs.Entity
	marker ecs.With[SceneItem]
}

struct Probe {
mut:
	camera          ecs.Entity
	clip_from_world math.Mat4
	shown           int = -1
	// oit is whether the device draws OIT (off on GL 4.1, as on WebGL2).
	oit bool
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for s in shots {
		os.rm(capture_path(s.name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'order_independent_transparency'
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
		.add_systems(app.update, ecs.system(Cycle{}))
	if a.run().is_error() {
		eprintln('order_independent_transparency exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('order_independent_transparency: ${err}')
		exit(1)
	}
	println('ORDER_INDEPENDENT_TRANSPARENCY_PASS: transparent scenes render; with OIT they blend in depth order per pixel')
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

struct Setup {
mut:
	commands ecs.Commands
	probe    ecs.ResMut[Probe]
}

fn (mut s Setup) run() ! {
	// MSAA doesn't work with OIT (as in Bevy); the depth prepass helps OIT
	// reject fragments behind opaque ones early.
	cam := s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(0, 0, 10).looking_at(math.Vec3{}, math.vec3_y))
		.insert(render.Msaa.off)
		.insert(pbr.OrderIndependentTransparencySettings{})
		.insert(environment.DepthPrepass{})
		.id()
	s.probe.get_mut().camera = cam
	s.commands.spawn(light.PointLight{
		shadow_maps_enabled: false
	})
		.insert(transform.from_xyz(4, 8, 4))
}

// Cycle shows each shot's scene, captures it, and exits after the last.
struct Cycle {
mut:
	commands  ecs.Commands
	frames    ecs.Res[app.FrameCount]
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	probe     ecs.ResMut[Probe]
	items     ecs.Query[SceneEntity]
	exit      ecs.MessageWriter[app.AppExit]
}

fn (mut s Cycle) run() ! {
	if sdl.interactive() {
		p := s.probe.get()
		if p.shown < 0 {
			s.show(shots[0], p.camera, p.shown)!
			s.probe.get_mut().shown = shots[0].scene
		}
		return
	}
	frame := int(s.frames.get().count)
	i := frame / frames_per_shot
	if i >= shots.len {
		s.exit.write(app.AppExit.success())
		return
	}
	match frame % frames_per_shot {
		1 {
			p := s.probe.get()
			s.show(shots[i], p.camera, p.shown)!
			s.probe.get_mut().shown = shots[i].scene
		}
		frames_per_shot - 2 {
			ctx := render.context()
			v := ctx.views[0]
			s.probe.get_mut().clip_from_world = v.clip_from_view.mul_mat4(v.world_from_view.inverse())
			s.probe.get_mut().oit = ctx.capabilities.has(.fragment_storage_write)
			s.commands.spawn(render.Screenshot{ path: capture_path(shots[i].name) })
		}
		else {}
	}
}

// show replaces the scene and sets the camera for `shot`.
fn (mut s Cycle) show(shot Shot, camera_entity ecs.Entity, shown int) ! {
	mut cam := s.commands.entity(camera_entity)
	if shot.oit {
		cam.insert(pbr.OrderIndependentTransparencySettings{})
	} else {
		cam.remove[pbr.OrderIndependentTransparencySettings]()
	}
	cam.insert(if shot.msaa { render.Msaa.sample4 } else { render.Msaa.off })
	// The check scene compares exact colours: unlit, no tonemapping, black.
	if shot.scene == 3 {
		cam.insert(render.Tonemapping.none)
		cam.insert(camera.Camera{
			clear_color: camera.clear_custom(color.linear_rgb(0, 0, 0))
		})
	} else {
		cam.insert(render.Tonemapping.default())
		cam.insert(camera.Camera{})
	}
	if shown == shot.scene {
		return
	}
	mut old := []ecs.Entity{}
	for item in s.items.iter() {
		old << item.id
	}
	for e in old {
		s.commands.entity(e).despawn()
	}
	match shot.scene {
		0 { s.spawn_spheres() }
		1 { s.spawn_quads() }
		2 { s.spawn_occlusion_test() }
		else { s.spawn_check() }
	}
}

fn (mut s Cycle) spawn_item(m asset.Handle[mesh.Mesh], material pbr.StandardMaterial, tf transform.Transform) {
	handle := s.materials.get_mut().add(material)
	s.commands.spawn(mesh.Mesh3d{m})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{handle})
		.insert(tf)
		.insert(SceneItem{})
}

// spawn_spheres is Bevy's "three balls": overlapping spheres in the three
// alpha modes OIT draws.
fn (mut s Cycle) spawn_spheres() {
	sphere := s.meshes.get_mut().add(mesh.sphere(shape.Sphere{ radius: 2 }, mesh.SphereMeshOptions{
		sectors: 48
		stacks:  32
	}))
	alpha := f32(0.25)
	s.spawn_item(sphere, pbr.StandardMaterial{
		base_color: color.srgba(1, 0, 0, alpha)
		alpha_mode: .blend
	}, transform.from_xyz(-1, 0.75, 0))
	s.spawn_item(sphere, pbr.StandardMaterial{
		base_color: color.srgba(0, 0.5, 0, alpha)
		alpha_mode: .premultiplied
	}, transform.from_xyz(0, -0.75, 0))
	s.spawn_item(sphere, pbr.StandardMaterial{
		base_color: color.srgba(0, 0, 1, alpha)
		alpha_mode: .add
	}, transform.from_xyz(1, 0.75, 0))
}

// spawn_quads is Bevy's "stacked quads": double-sided quads in a rotated
// stack, which object sorting gets wrong.
fn (mut s Cycle) spawn_quads() {
	quad := s.meshes.get_mut().add(mesh.rectangle(shape.Rectangle{
		half_size: math.Vec2{1.5, 1.5}
	}))
	quads := [
		[f32(1), -0.1, 0, 1, 0, 0, 0.5],
		[f32(0.5), 0.2, -0.5, 0, 0, 1, 0.8],
		[f32(0), 0.4, -1, 0, 1, 0, 0.5],
		[f32(-0.5), 0.6, -1.1, 1, 1, 0, 0.3],
		[f32(-0.8), 0.8, -1.2, 0, 0, 1, 0.2],
	]
	rotation := transform.Transform{
		rotation: math.quat_from_rotation_y(0.5)
	}
	for q in quads {
		// Bevy's GREEN is lime with green 1.0 (`with_green(1.0)`).
		s.spawn_item(quad, pbr.StandardMaterial{
			base_color: color.srgba(q[3], q[4], q[5], q[6])
			alpha_mode: .blend
			cull_mode:  .none
		}, rotation.mul_transform(transform.from_xyz(q[0], q[1], q[2])))
	}
}

// spawn_occlusion_test is Bevy's "opaque occlusion test": transparent
// spheres in front of, through and behind opaque cubes.
fn (mut s Cycle) spawn_occlusion_test() {
	sphere := s.meshes.get_mut().add(mesh.sphere(shape.Sphere{ radius: 1 }, mesh.SphereMeshOptions{
		sectors: 48
		stacks:  32
	}))
	cube := s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{}))
	opaque := pbr.StandardMaterial{
		base_color: color.srgb(0.8, 0.7, 0.6)
	}
	red := pbr.StandardMaterial{
		base_color: color.srgba(1, 0, 0, 0.5)
		alpha_mode: .blend
	}
	// Front, intersecting and back, at Bevy's positions (its intersecting
	// cube keeps the front x).
	s.spawn_item(cube, opaque, transform.from_xyz(-2.5, 0, 2))
	s.spawn_item(sphere, red, transform.from_xyz(-2.5, 0, 0))
	s.spawn_item(cube, opaque, transform.from_xyz(-2.5, 0, 1))
	s.spawn_item(sphere, red, transform.from_xyz(0, 0, 0))
	s.spawn_item(cube, opaque, transform.from_xyz(2.5, 0, -2))
	s.spawn_item(sphere, red, transform.from_xyz(2.5, 0, 0))
}

// check_angle is the crossing quads' rotation about Y (radians).
const check_angle = f32(0.35)

// spawn_check is Volery's check scene: quad A (red) and quad B (blue), half
// transparent and unlit, rotated by ±check_angle about Y so they cross on
// x = 0 (B is in front where x > 0, A where x < 0); an opaque green strip
// in front over y in [0.5, 1] and an opaque grey plate behind over
// y in [-1, -0.5].
fn (mut s Cycle) spawn_check() {
	quad := s.meshes.get_mut().add(mesh.rectangle(shape.Rectangle{
		half_size: math.Vec2{2, 1.2}
	}))
	strip := s.meshes.get_mut().add(mesh.rectangle(shape.Rectangle{
		half_size: math.Vec2{3, 0.25}
	}))
	s.spawn_item(quad, pbr.StandardMaterial{
		base_color: color.linear_rgba(1, 0, 0, 0.5)
		alpha_mode: .blend
		unlit:      true
	}, transform.Transform{
		rotation: math.quat_from_rotation_y(check_angle)
	})
	s.spawn_item(quad, pbr.StandardMaterial{
		base_color: color.linear_rgba(0, 0, 1, 0.5)
		alpha_mode: .blend
		unlit:      true
	}, transform.Transform{
		rotation: math.quat_from_rotation_y(-check_angle)
	})
	s.spawn_item(strip, pbr.StandardMaterial{
		base_color: color.linear_rgb(0, 1, 0)
		unlit:      true
	}, transform.from_xyz(0, 0.75, 1.5))
	s.spawn_item(strip, pbr.StandardMaterial{
		base_color: color.linear_rgb(0.5, 0.5, 0.5)
		unlit:      true
	}, transform.from_xyz(0, -0.75, -1.5))
}

// over blends straight-alpha `front` (rgb, alpha) over a linear colour.
fn over(front [4]f64, back [3]f64) [3]f64 {
	return [front[0] * front[3] + (1 - front[3]) * back[0],
		front[1] * front[3] + (1 - front[3]) * back[1], front[2] * front[3] + (1 - front[3]) * back[2]]!
}

fn srgb8(linear [3]f64) [3]f64 {
	mut out := [3]f64{}
	for c in 0 .. 3 {
		out[c] = f64(color.srgba_gamma_function_inverse(f32(linear[c]))) * 255
	}
	return out
}

fn pixel_at(img &image.Image, m math.Mat4, p math.Vec3) [4]u8 {
	ndc := m.project_point3(p)
	x := u32((ndc.x * 0.5 + 0.5) * f32(img.width))
	y := u32((0.5 - ndc.y * 0.5) * f32(img.height))
	return img.pixel_rgba8(x, y)
}

fn distance(px [4]u8, want [3]f64) f64 {
	mut d := 0.0
	for c in 0 .. 3 {
		e := f64(px[c]) - want[c]
		if e > d || -e > d {
			d = if e < 0 { -e } else { e }
		}
	}
	return d
}

fn load(name string) !image.Image {
	return image.decode(os.read_bytes(capture_path(name))!, .png, false)!
}

fn differing_pixels(a &image.Image, b &image.Image) int {
	mut n := 0
	for i := 0; i + 3 < a.data.len && i + 3 < b.data.len; i += 4 {
		if a.data[i] != b.data[i] || a.data[i + 1] != b.data[i + 1] || a.data[i + 2] != b.data[i + 2] {
			n++
		}
	}
	return n
}

fn check(p &Probe) ! {
	red := [1.0, 0, 0, 0.5]!
	blue := [0.0, 0, 1, 0.5]!
	black := [0.0, 0, 0]!
	grey := [0.5, 0.5, 0.5]!
	// Where x < 0 quad A (red) is in front, where x > 0 quad B (blue).
	cases := [
		['left', '-0.9', '0', 'A'],
		['right', '0.9', '0', 'B'],
		['left over the plate', '-0.9', '-0.75', 'A'],
		['right over the plate', '0.9', '-0.75', 'B'],
	]
	oit := load('check')!
	sorted := load('check_sorted')!
	msaa := load('check_msaa')!
	if !p.oit {
		// Without fragment storage writes the camera draws sorted
		// transparency, as without the settings.
		n := differing_pixels(&oit, &sorted)
		if n != 0 {
			return error('OIT is off on this device, but the check scene changes with the settings (${n} pixels)')
		}
		println('check: OIT off on this device (no fragment storage writes); the scene draws sorted, as without the settings')
		return
	}
	mut sorted_wrong := 0
	mut report := []string{}
	for c in cases {
		x, y := c[1].f32(), c[2].f32()
		back := if y < 0 { grey } else { black }
		want := if c[3] == 'A' {
			srgb8(over(red, over(blue, back)))
		} else {
			srgb8(over(blue, over(red, back)))
		}
		got := pixel_at(&oit, p.clip_from_world, math.Vec3{x, y, 0})
		if distance(got, want) > 4 {
			return error('OIT ${c[0]}: got ${got[..3]}, want ${want} (depth-ordered blend)')
		}
		s := pixel_at(&sorted, p.clip_from_world, math.Vec3{x, y, 0})
		if distance(s, want) > 4 {
			sorted_wrong++
		}
		m := pixel_at(&msaa, p.clip_from_world, math.Vec3{x, y, 0})
		if distance(m, [f64(s[0]), s[1], s[2]]!) > 4 {
			return error('with MSAA the camera should draw without OIT: ${c[0]} ${m[..3]}, sorted ${s[..3]}')
		}
		report << '${c[0]} ${got[0]}/${got[1]}/${got[2]}'
	}
	// Sorted blending draws one whole quad over the other, so one side is
	// wrong; OIT got both right.
	if sorted_wrong == 0 {
		return error('sorted blending matched the depth order on both sides: the check scene does not test OIT')
	}
	// The opaque strip in front hides both quads.
	for x in [f32(-0.9), 0.9] {
		got := pixel_at(&oit, p.clip_from_world, math.Vec3{x, 0.75, 1.5})
		if distance(got, [0.0, 255, 0]!) > 1 {
			return error('OIT fragments behind the opaque strip show: ${got[..3]}')
		}
	}
	// The scenes render, and OIT changes the stacked quads.
	spheres := load('spheres')!
	quads := load('quads')!
	quads_sorted := load('quads_sorted')!
	occlusion := load('occlusion')!
	blank := differing_pixels(&spheres, &occlusion)
	quads_diff := differing_pixels(&quads, &quads_sorted)
	if quads_diff == 0 || blank == 0 {
		return error('scenes look alike: quads OIT/sorted ${quads_diff} pixels differ, spheres/occlusion ${blank}')
	}
	println('check: ${report.join(', ')}; sorted blending wrong at ${sorted_wrong} of ${cases.len} points; stacked quads: ${quads_diff} pixels differ with OIT')
}
