// mesh2d_alpha_mode: how the alpha modes of `ColorMaterial` treat a
// texture's transparent parts, and how opaque, masked and blended 2D meshes
// overlap (Bevy's 2d/mesh2d_alpha_mode). Bevy's icon is not in this
// repository; a generated 256x256 image stands in: a white disc of radius 100
// on fully transparent black.
// On the left, three opaque quads: the transparent parts are black, the blue
// one is in front, the white one behind it and the green one at the back.
// On the right, a masked white quad (only the disc is drawn), a blended blue
// one in front of it and a blended green one at the back.
// Bounded run: it captures a frame and checks each of those points.
import math as stdmath
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.basic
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

const capture = 'build/mesh2d_alpha_mode.png'
const win_w = 1280
const win_h = 720
const icon_size = 256
const disc_radius = f32(100)

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'mesh2d_alpha_mode'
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
		eprintln('mesh2d_alpha_mode exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check() or {
		eprintln('mesh2d_alpha_mode: ${err}')
		exit(1)
	}
	println('MESH2D_ALPHA_MODE_PASS: opaque quads black outside the disc, mask cuts it out, blend mixes, in z order')
}

// icon is the stand-in for Bevy's icon: a white disc on transparent black.
fn icon() image.Image {
	mut img := image.Image.new_fill(icon_size, icon_size, [u8(0), 0, 0, 0], .rgba8_unorm_srgb)
	c := f32(icon_size) / 2
	for y in 0 .. icon_size {
		for x in 0 .. icon_size {
			d := f32(stdmath.sqrt(stdmath.pow(f32(x) + 0.5 - c, 2) + stdmath.pow(f32(y) + 0.5 - c, 2)))
			if d <= disc_radius {
				i := (y * icon_size + x) * 4
				img.data[i] = 255
				img.data[i + 1] = 255
				img.data[i + 2] = 255
				img.data[i + 3] = 255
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

fn (mut s Setup) quad(mesh_handle asset.Handle[mesh.Mesh], m sprite_render.ColorMaterial, x f32, z f32) {
	s.commands.spawn(mesh.Mesh2d{mesh_handle})
		.insert(sprite_render.MeshMaterial2d{s.materials.get_mut().add(m)})
		.insert(transform.Transform{
			translation: math.Vec3{x, 0, z}
		})
}

fn (mut s Setup) run() ! {
	// Tonemapping off so the capture holds the materials' own colours.
	s.commands.spawn(camera.Camera2d{}).insert(render.Tonemapping.none)

	texture_handle := s.images.get_mut().add(icon())
	mesh_handle := s.meshes.get_mut().add(mesh.rectangle(shape.rectangle_from_size(math.Vec2{256, 256})))

	// opaque
	// Each sprite should be square with the transparent parts being completely black
	// The blue sprite should be on top with the white and green one behind it
	s.quad(mesh_handle, sprite_render.ColorMaterial{
		color:      color.Color(basic.white)
		alpha_mode: .opaque
		texture:    texture_handle
	}, -400, 0)
	s.quad(mesh_handle, sprite_render.ColorMaterial{
		color:      color.Color(basic.blue)
		alpha_mode: .opaque
		texture:    texture_handle
	}, -300, 1)
	s.quad(mesh_handle, sprite_render.ColorMaterial{
		color:      color.Color(basic.green)
		alpha_mode: .opaque
		texture:    texture_handle
	}, -200, -1)

	// Test the interaction between opaque/mask and transparent meshes
	// The white sprite should be:
	// - only the icon is opaque but background is transparent
	// - on top of the green sprite
	// - behind the blue sprite
	s.quad(mesh_handle, sprite_render.ColorMaterial{
		color:        color.Color(basic.white)
		alpha_mode:   .mask
		alpha_cutoff: 0.5
		texture:      texture_handle
	}, 200, 0)
	s.quad(mesh_handle, sprite_render.ColorMaterial{
		color:      color.Color(basic.blue).with_alpha(0.7)
		alpha_mode: .blend
		texture:    texture_handle
	}, 300, 1)
	s.quad(mesh_handle, sprite_render.ColorMaterial{
		color:      color.Color(basic.green).with_alpha(0.7)
		alpha_mode: .blend
		texture:    texture_handle
	}, 400, -1)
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

fn near(a [4]u8, b [4]u8, tolerance int) bool {
	for c in 0 .. 3 {
		d := if a[c] > b[c] { int(a[c] - b[c]) } else { int(b[c] - a[c]) }
		if d > tolerance {
			return false
		}
	}
	return true
}

struct Point {
	x    f32
	y    f32
	what string
	ok   fn ([4]u8, [4]u8) bool @[required]
}

fn check() ! {
	shot := image.decode(os.read_bytes(capture)!, .png, false)!
	bg := sample(shot, 0, 330)
	black := [u8(0), 0, 0, 255]!
	points := [
		// Opaque: blue in front.
		Point{-300, 0, 'the blue disc', fn (p [4]u8, _ [4]u8) bool {
			return p[2] > 200 && p[0] < 30 && p[1] < 30
		}},
		Point{-350, 0, 'the blue disc over the white one', fn (p [4]u8, _ [4]u8) bool {
			return p[2] > 200 && p[0] < 30 && p[1] < 30
		}},
		// Opaque: outside the disc the quad is black, in front of the others.
		Point{-250, 115, 'the blue quad black outside its disc', fn [black] (p [4]u8, _ [4]u8) bool {
			return near(p, black, 12)
		}},
		Point{-480, 0, 'the white disc', fn (p [4]u8, _ [4]u8) bool {
			return p[0] > 230 && p[1] > 230 && p[2] > 230
		}},
		Point{-460, 115, 'the white quad black outside its disc', fn [black] (p [4]u8, _ [4]u8) bool {
			return near(p, black, 12)
		}},
		// Green at the back: only its far right shows, green.
		Point{-120, 0, 'the green disc', fn (p [4]u8, _ [4]u8) bool {
			return p[1] > 100 && p[0] < 30 && p[2] < 30
		}},
		// Mask: outside the disc the white quad is cut out.
		Point{120, 0, 'the masked white disc', fn (p [4]u8, _ [4]u8) bool {
			return p[0] > 230 && p[1] > 230 && p[2] > 230
		}},
		Point{100, 115, 'the background through the masked quad', fn (p [4]u8, bg [4]u8) bool {
			return near(p, bg, 6)
		}},
		// Blend: blue at 70% over the white disc, a pale blue.
		Point{230, 0, 'blue blended over the white disc', fn (p [4]u8, _ [4]u8) bool {
			return p[2] > 230 && p[0] > 60 && p[0] < 200 && p[0] == p[1]
		}},
		// Blue in front of green, both blended over the background.
		Point{350, 0, 'blue over green', fn (p [4]u8, _ [4]u8) bool {
			return p[2] > p[1] + 60 && p[1] > p[0] + 10
		}},
		Point{480, 0, 'green blended over the background', fn (p [4]u8, bg [4]u8) bool {
			return p[1] > p[0] + 40 && p[1] > p[2] + 40
		}},
		// The blended quads' transparent corners show the background.
		Point{300, 115, 'the background through the blended quads', fn (p [4]u8, bg [4]u8) bool {
			return near(p, bg, 6)
		}},
	]
	for pt in points {
		p := sample(shot, pt.x, pt.y)
		if !pt.ok(p, bg) {
			return error('${pt.what} at (${pt.x}, ${pt.y}) is ${p} (background ${bg})')
		}
	}
}
