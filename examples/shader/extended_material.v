// extended_material (Bevy's `examples/shader/extended_material.rs`): a red
// StandardMaterial sphere extended by a custom shader,
// assets/shaders/extended_material.glsl, that copies red into blue before
// lighting, quantizes the lit colour and doubles the result, under a rotating
// directional light. Bounded run: it checks the sphere's pixels, which the
// one-step quantization leaves black or magenta (blue equal to red, no green).
import os
import volery
import volery.assets.shaders.gen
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
import volery.pkg.material
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.window

const capture = 'build/extended_material.png'

// MyExtension is the extension's data: its uniform is Bevy's binding 100.
// The material type is written out in full: a type alias of this generic
// instance makes the pinned V emit two C names for one type.
@[volery.pbr.MaterialExtension(fragment: 'shaders/extended_material.glsl')]
struct MyExtension {
	quantize_steps u32 @[material.Uniform: 100]
}

// Rotate marks the light, turned about y every frame.
struct Rotate {}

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
				title:      'extended_material'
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
	a.add_plugins(render.ShaderVariantsPlugin{
		table: gen.table()
	})
		.add_plugins(pbr.ExtendedMaterialPlugin[MyExtension]{})
		.insert_resource(Probe{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(RotateThings{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('extended_material exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('extended_material: ${err}')
		exit(1)
	}
	println('EXTENDED_MATERIAL_PASS: red copied to blue, quantized, doubled')
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.ExtendedMaterial[pbr.StandardMaterial, MyExtension]]]
}

fn (mut s Setup) run() ! {
	// sphere
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.sphere(shape.Sphere{ radius: 1 },
		mesh.SphereMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.ExtendedMaterial[pbr.StandardMaterial, MyExtension]]{s.materials.get_mut().add(pbr.ExtendedMaterial[pbr.StandardMaterial, MyExtension]{
			base:      pbr.StandardMaterial{
				base_color: color.srgb_u8(255, 0, 0)
			}
			extension: MyExtension{
				quantize_steps: 1
			}
		})})
		.insert(transform.from_xyz(0, 0.5, 0))
	// light
	s.commands.spawn(light.DirectionalLight{})
		.insert(transform.from_xyz(1, 1, 1).looking_at(math.Vec3{}, math.vec3_y))
		.insert(Rotate{})
	// camera
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(-2, 2.5, 5).looking_at(math.Vec3{}, math.vec3_y))
}

struct RotateItem {
	_ ecs.With[Rotate]
mut:
	tf &transform.Transform
}

// RotateThings turns the light about y (Bevy's `rotate_things`).
struct RotateThings {
	clock ecs.Res[vtime.Time[vtime.Empty]]
mut:
	q ecs.Query[RotateItem]
}

fn (mut s RotateThings) run() ! {
	dt := s.clock.get().delta_secs()
	for mut item in s.q.iter_mut() {
		item.tf.rotate_y(dt)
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

fn pixel(img &image.Image, m math.Mat4, p math.Vec3) [4]u8 {
	ndc := m.project_point3(p)
	x := (ndc.x * 0.5 + 0.5) * f32(img.width)
	y := (0.5 - ndc.y * 0.5) * f32(img.height)
	return img.pixel_rgba8(u32(x), u32(y))
}

// check samples the sphere: every pixel is black or magenta (the extension
// copied red into blue and quantized to one step; tonemapping lifts green a
// little on the bright bands), and both appear.
fn check(p &Probe) ! {
	if !p.captured {
		return error('no capture')
	}
	img := image.decode(os.read_bytes(capture)!, .png, false)!
	mut lit := 0
	mut dark := 0
	for dir in [math.Vec3{0, 0, 1}, math.Vec3{0.5, 0.5, 0.7}, math.Vec3{-0.5, 0.5, 0.7},
		math.Vec3{0, 0.9, 0.4}, math.Vec3{0.6, -0.3, 0.7}, math.Vec3{-0.6, -0.3, 0.7}] {
		point := math.Vec3{0, 0.5, 0} + dir.normalize().mul_scalar(0.95)
		px := pixel(&img, p.clip_from_world, point)
		r, g, b := int(px[0]), int(px[1]), int(px[2])
		if r < 10 && g < 10 && b < 10 {
			dark++
		} else if (r - b) <= 12 && (b - r) <= 12 && g + 40 < r {
			lit++
		} else {
			return error('sphere pixel ${px} at ${point} is not black or magenta')
		}
	}
	if lit == 0 || dark == 0 {
		return error('want lit (magenta) and unlit (black) sphere pixels, got ${lit} and ${dark}')
	}
}
