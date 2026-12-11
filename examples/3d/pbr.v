// pbr: physically based rendering parameters (Bevy's 3d/pbr). A grid of
// spheres of one colour: perceptual roughness grows from left to right,
// metallic from bottom to top; an unlit sphere sits below the grid. A
// directional light and an environment map light them, seen through an
// orthographic camera. Bevy loads the Pisa environment maps, which are not
// in this repository: a generated environment (a bright blue sky, a dark
// brown ground, grey sides) stands in, so there is no loading label. The
// axis labels are printed instead of drawn.
// Bounded run: it captures the grid and checks that every sphere drew,
// that the unlit sphere has the base colour, that smooth spheres show a
// sharp highlight towards the light and rough ones do not, and that
// metallic spheres tint the highlight with their colour where plastic
// ones keep it white.
import math as stdmath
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

const win_w = 1280
const win_h = 720
const capture = 'build/pbr.png'
const capture_frame = 20
const radius = f32(0.45)
// One world unit is 100 logical pixels (scale 0.01, window-size scaling),
// with the camera at x = y = 0 in the window's centre.
const px_per_unit = f32(100)

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'pbr'
				resolution: window.WindowResolution.new(win_w, win_h)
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
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('pbr exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check() or {
		eprintln('pbr: ${err}')
		exit(1)
	}
	println('PBR_PASS: every sphere drew; roughness spreads the highlight, metallic tints it, unlit keeps the base colour')
}

// environment_map is a small generated cube map standing in for Bevy's
// Pisa maps: faces +X, -X, +Y (sky), -Y (ground), +Z, -Z.
fn environment_map() environment.EnvironmentMap {
	faces := [math.Vec3{0.25, 0.3, 0.4}, math.Vec3{0.25, 0.3, 0.4}, math.Vec3{0.5, 0.65, 0.9},
		math.Vec3{0.12, 0.09, 0.06}, math.Vec3{0.25, 0.3, 0.4}, math.Vec3{0.3, 0.3, 0.3}]
	mut data := []f32{cap: 4 * 4 * 24}
	for c in faces {
		for _ in 0 .. 16 {
			data << [c.x, c.y, c.z, f32(1)]
		}
	}
	level := environment.CubeLevel{
		size: 4
		data: data
	}
	return environment.EnvironmentMap{
		diffuse:  [level]
		specular: [level]
	}
}

fn base_color() color.Color {
	return color.Color(color.srgba_hex('#ffd891') or { panic(err) })
}

struct Setup {
mut:
	commands     ecs.Commands
	meshes       ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials    ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	environments ecs.ResMut[asset.Assets[environment.EnvironmentMap]]
}

// run sets up a simple 3D scene.
fn (mut s Setup) run() ! {
	mut materials := s.materials.get_mut()
	sphere_mesh := s.meshes.get_mut().add(mesh.sphere(shape.sphere(radius), mesh.SphereMeshOptions{}))
	// add entities to the world
	for y in -2 .. 3 {
		for x in -5 .. 6 {
			x01 := f32(x + 5) / 10
			y01 := f32(y + 2) / 4
			// sphere
			s.commands.spawn(mesh.Mesh3d{sphere_mesh})
				.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
					base_color:           base_color()
					// vary key PBR parameters on a grid of spheres to show the effect
					metallic:             y01
					perceptual_roughness: x01
				})})
				.insert(transform.from_xyz(x, f32(y) + 0.5, 0))
		}
	}
	// unlit sphere
	s.commands.spawn(mesh.Mesh3d{sphere_mesh})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color: base_color()
			unlit:      true
		})})
		.insert(transform.from_xyz(-5, -2.5, 0))

	s.commands.spawn(light.DirectionalLight{ illuminance: 1500 })
		.insert(transform.from_xyz(50, 50, 50).looking_at(math.Vec3{}, math.vec3_y))

	// labels (Bevy draws these as UI text)
	println('Perceptual Roughness: left to right')
	println('Metallic: bottom to top')

	// camera
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(0, 0, 8).looking_at(math.Vec3{}, math.vec3_y))
		.insert(camera.Projection.from_orthographic(camera.OrthographicProjection{
			...camera.OrthographicProjection.default_3d()
			scale:        0.01
			scaling_mode: camera.ScalingMode{
				kind: .window_size
			}
		}))
		.insert(environment.EnvironmentMapLight{
			environment_map: s.environments.get_mut().add(environment_map())
			intensity:       900
		})
}

struct Capture {
	frames ecs.Res[app.FrameCount]
mut:
	commands ecs.Commands
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	n := int(s.frames.get().count)
	if n == capture_frame {
		s.commands.spawn(render.Screenshot{ path: capture })
	}
	if n >= capture_frame + 6 {
		s.exit.write(app.AppExit.success())
	}
}

// at returns the captured pixel at a world position on the z = 0 plane,
// offset by (dx, dy) in units of the sphere's radius.
fn at(img &image.Image, x f32, y f32, dx f32, dy f32) [4]u8 {
	sf := f32(img.width) / win_w
	wx := x + dx * radius
	wy := y + dy * radius
	return img.pixel_rgba8(u32((f32(win_w) / 2 + wx * px_per_unit) * sf), u32((f32(win_h) / 2 - wy * px_per_unit) * sf))
}

fn luma(p [4]u8) f32 {
	return 0.2126 * f32(p[0]) + 0.7152 * f32(p[1]) + 0.0722 * f32(p[2])
}

// brightest is the brightest unclipped pixel within a fifth of the radius
// of an offset: the highlight's colour where it has not saturated.
fn brightest(img &image.Image, x f32, y f32, dx f32, dy f32) [4]u8 {
	mut best := [4]u8{}
	for oy := f32(-0.2); oy <= 0.2; oy += 0.02 {
		for ox := f32(-0.2); ox <= 0.2; ox += 0.02 {
			p := at(img, x, y, dx + ox, dy + oy)
			if p[0] < 240 && p[1] < 240 && p[2] < 240 && luma(p) > luma(best) {
				best = p
			}
		}
	}
	return best
}

// peak is the brightest luma within a fifth of the radius of an offset.
fn peak(img &image.Image, x f32, y f32, dx f32, dy f32) f32 {
	mut best := f32(0)
	for oy := f32(-0.2); oy <= 0.2; oy += 0.02 {
		for ox := f32(-0.2); ox <= 0.2; ox += 0.02 {
			l := luma(at(img, x, y, dx + ox, dy + oy))
			if l > best {
				best = l
			}
		}
	}
	return best
}

fn check() ! {
	img := image.decode(os.read_bytes(capture)!, .png, false)!
	bg := at(img, 0, 3.4, 0, 0)
	// Every sphere drew over the background.
	for y in -2 .. 3 {
		for x in -5 .. 6 {
			c := at(img, x, f32(y) + 0.5, 0, 0)
			if stdmath.abs(int(c[0]) - int(bg[0])) + stdmath.abs(int(c[1]) - int(bg[1])) +
				stdmath.abs(int(c[2]) - int(bg[2])) < 12 {
				return error('no sphere at (${x}, ${y}): ${c} like the background ${bg}')
			}
		}
	}
	// The unlit sphere is its base colour, warm and bright.
	u := at(img, -5, -2.5, 0, 0)
	if !(u[0] > 200 && u[0] > u[2] + 60) {
		return error('the unlit sphere is ${u}, want the warm base colour')
	}
	// The highlight of a smooth sphere is sharp where the half vector
	// between the light (1, 1, 1) and the view (0, 0, 1) meets it; a rough
	// sphere's is spread out, so its peak there is lower.
	h := math.Vec3{1, 1, 1}.normalize() + math.Vec3{0, 0, 1}
	hn := h.normalize()
	for y in [-2, 0] {
		smooth := peak(img, -5, f32(y) + 0.5, hn.x, hn.y)
		rough := peak(img, 5, f32(y) + 0.5, hn.x, hn.y)
		if smooth < rough + 20 {
			return error('row ${y}: the smooth highlight peaks at ${smooth}, the rough one at ${rough}: want a sharper smooth highlight')
		}
	}
	// A plastic sphere's highlight is the light's own white; a metal one
	// tints it with the base colour, so its blue falls well below its red.
	for x in [-4, -3] {
		plastic := brightest(img, x, -1.5, hn.x, hn.y)
		metal := brightest(img, x, 2.5, hn.x, hn.y)
		if f32(plastic[2]) < 0.9 * f32(plastic[0]) || f32(metal[2]) > 0.82 * f32(metal[0]) {
			return error('column ${x}: plastic highlight ${plastic}, metal highlight ${metal}: want white against gold')
		}
	}
}
