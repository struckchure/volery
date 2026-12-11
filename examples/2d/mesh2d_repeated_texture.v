// mesh2d_repeated_texture: a texture repeated over a 2D mesh with a repeat
// sampler and `ColorMaterial.uv_transform` (Bevy's 2d/mesh2d_repeated_texture).
// Three 200x200 rectangles: in the middle the image once ("Control"), on the
// left scaled 2x3 with a repeat sampler ("Repeat On"), on the right scaled
// 2x3 with the default clamping sampler ("Repeat Off"), which shows the image
// once in the top-left corner and its edge colour elsewhere.
// Bevy's fantasy UI border image is not in this repository; a generated
// 64x64 panel (an orange border around a dark blue centre) stands in. Bevy
// loads it twice, once with `ImageLoaderSettings` for the repeat sampler; here
// the two copies are generated, the second with that sampler set. The labels
// are left out (Text2d makes this example's build much larger); the window
// title names the three.
// Bounded run: it captures a frame and checks each rectangle's pattern.
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.sprite_render
import volery.pkg.transform
import volery.pkg.window

const capture = 'build/mesh2d_repeated_texture.png'
const win_w = 1280
const win_h = 720
const rectangle_offset = f32(250)
const rectangle_side = f32(200)
const panel = 64
const border = 6
const border_color = [u8(240), 130, 20, 255]!
const centre_color = [u8(20), 40, 110, 255]!

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'mesh2d_repeated_texture: Repeat On | Control | Repeat Off'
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
	a.add_plugins(sprite_render.ColorMaterialPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('mesh2d_repeated_texture exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check() or {
		eprintln('mesh2d_repeated_texture: ${err}')
		exit(1)
	}
	println('MESH2D_REPEATED_TEXTURE_PASS: once in the middle, 2x3 repeats on the left, clamped edges on the right')
}

// panel_image is the stand-in for Bevy's border image.
fn panel_image() image.Image {
	mut img := image.Image.new_fill(panel, panel, centre_color[..], .rgba8_unorm_srgb)
	for y in 0 .. panel {
		for x in 0 .. panel {
			if x < border || y < border || x >= panel - border || y >= panel - border {
				i := (y * panel + x) * 4
				for c in 0 .. 4 {
					img.data[i + c] = border_color[c]
				}
			}
		}
	}
	return img
}

struct Setup {
mut:
	commands  ecs.Commands
	images    ecs.ResMut[asset.Assets[image.Image]]
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[sprite_render.ColorMaterial]]
}

fn (mut s Setup) rectangle(m sprite_render.ColorMaterial, x f32) {
	s.commands.spawn(mesh.Mesh2d{s.meshes.get_mut().add(mesh.rectangle(shape.rectangle(rectangle_side,
		rectangle_side)))})
		.insert(sprite_render.MeshMaterial2d{s.materials.get_mut().add(m)})
		.insert(transform.Transform{
			translation: math.Vec3{x, 0, 0}
		})
}

fn (mut s Setup) run() ! {
	// Bevy loads one image twice; the second copy has a repeat sampler.
	image_with_default_sampler := s.images.get_mut().add(panel_image())
	mut repeated := panel_image()
	repeated.sampler = image.ImageSampler{
		is_default: false
		descriptor: image.ImageSamplerDescriptor{
			// rewriting mode to repeat image,
			address_mode_u: .repeat
			address_mode_v: .repeat
		}
	}
	image_with_repeated_sampler := s.images.get_mut().add(repeated)

	// central rectangle with not repeated texture
	s.rectangle(sprite_render.ColorMaterial{
		texture: image_with_default_sampler
	}, 0)

	// left rectangle with repeated texture
	s.rectangle(sprite_render.ColorMaterial{
		texture:      image_with_repeated_sampler
		// uv_transform used here for proportions only, but it is full Affine2
		// that's why you can use rotation and shift also
		uv_transform: math.affine2_from_scale(math.Vec2{2, 3})
	}, -rectangle_offset)

	// right rectangle with scaled texture, but with default sampler.
	s.rectangle(sprite_render.ColorMaterial{
		// there is no sampler set, that's why
		// by default you see only one small image in a row/column
		// and other space is filled by image edge
		texture:      image_with_default_sampler
		uv_transform: math.affine2_from_scale(math.Vec2{2, 3})
	}, rectangle_offset)

	// camera; tonemapping off so the capture holds the image's own colours.
	s.commands.spawn(camera.Camera2d{}).insert(render.Tonemapping.none)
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
	n := s.frames.get().count
	if n == 30 {
		s.commands.spawn(render.Screenshot{ path: capture })
	}
	if n >= 36 {
		s.exit.write(app.AppExit.success())
	}
}

// sample returns the captured pixel at a world position (Camera2d at the
// origin; the capture may be larger than the window on a high-density display).
fn sample(img &image.Image, x f32, y f32) [4]u8 {
	px := u32(f32(img.width) / 2 + x * f32(img.width) / win_w)
	py := u32(f32(img.height) / 2 - y * f32(img.height) / win_h)
	return img.pixel_rgba8(px, py)
}

fn near(a [4]u8, b [4]u8) bool {
	for c in 0 .. 3 {
		d := if a[c] > b[c] { int(a[c] - b[c]) } else { int(b[c] - a[c]) }
		if d > 24 {
			return false
		}
	}
	return true
}

// at returns the world position of the UV (u, v) on a rectangle centred at
// x, after the rectangle's uv_transform scales its 0..1 UVs by (su, sv).
fn at(x f32, u f32, v f32, su f32, sv f32) (f32, f32) {
	return x - rectangle_side / 2 + u / su * rectangle_side, rectangle_side / 2 - v / sv * rectangle_side
}

fn expect(shot &image.Image, what string, x f32, y f32, want [4]u8) ! {
	got := sample(shot, x, y)
	if !near(got, want) {
		return error('${what} at (${x}, ${y}) is ${got}, want ${want}')
	}
}

fn check() ! {
	shot := image.decode(os.read_bytes(capture)!, .png, false)!
	bc := border_color
	cc := centre_color
	// Control: the panel once, border at the edges.
	mut x, mut y := at(0, 0.5, 0.5, 1, 1)
	expect(shot, 'the control centre', x, y, cc)!
	x, y = at(0, 0.5, 0.03, 1, 1)
	expect(shot, 'the control border', x, y, bc)!
	// Repeat On: the panel 2 x 3 times; every copy has a centre, and the
	// seams between copies are border.
	for cu in 0 .. 2 {
		for cv in 0 .. 3 {
			x, y = at(-rectangle_offset, f32(cu) + 0.5, f32(cv) + 0.5, 2, 3)
			expect(shot, 'repeat on, copy (${cu}, ${cv})', x, y, cc)!
		}
	}
	x, y = at(-rectangle_offset, 1.0, 1.5, 2, 3)
	expect(shot, 'repeat on, the seam between copies', x, y, bc)!
	// Repeat Off: the panel once in the top-left; elsewhere the clamped edge,
	// which is border.
	x, y = at(rectangle_offset, 0.5, 0.5, 2, 3)
	expect(shot, 'repeat off, the one copy', x, y, cc)!
	for p in [[f32(1.5), 0.5], [f32(0.5), 1.5], [f32(1.5), 2.5]] {
		x, y = at(rectangle_offset, p[0], p[1], 2, 3)
		expect(shot, 'repeat off, clamped at uv ${p}', x, y, bc)!
	}
}
