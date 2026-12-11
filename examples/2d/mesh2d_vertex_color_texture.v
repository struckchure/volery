// mesh2d_vertex_color_texture: a 2D quad with vertex colours, drawn plain
// and with a texture, which the vertex colours then tint (Bevy's
// 2d/mesh2d_vertex_color_texture). Bevy's banner image is not in this
// repository, so the textured quad uses assets/textures/volery_test.png.
// Bounded run: it captures a frame and checks that the plain quad shows red,
// green, blue and white towards its corners, and that the textured quad is
// the texture multiplied by the plain quad's colour at each texture cell.
import math as stdmath
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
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

const capture = 'build/mesh2d_vertex_color_texture.png'
const texture = 'textures/volery_test.png'
const win_w = 1280
const win_h = 720
const quad = f32(128)
const left_x = f32(-96)
const right_x = f32(96)

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'mesh2d_vertex_color_texture'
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
		eprintln('mesh2d_vertex_color_texture exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check() or {
		eprintln('mesh2d_vertex_color_texture: ${err}')
		exit(1)
	}
	println('MESH2D_VERTEX_COLOR_TEXTURE_PASS: vertex colours on the plain quad, texture times vertex colour on the other')
}

struct Setup {
	server ecs.Res[asset.AssetServer]
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[sprite_render.ColorMaterial]]
}

fn (mut s Setup) run() ! {
	// Load the texture
	texture_handle := s.server.get().load[image.Image](texture)
	// Build a default quad mesh
	mut m := mesh.rectangle(shape.Rectangle{})
	// Build vertex colors for the quad. One entry per vertex (the corners of the quad)
	vertex_colors := [
		[f32(1), 0, 0, 1]!, // red
		[f32(0), 1, 0, 1]!, // green
		[f32(0), 0, 1, 1]!, // blue
		[f32(1), 1, 1, 1]!, // white
	]
	// Insert the vertex colors as an attribute
	m.insert_attribute(mesh.attribute_color, mesh.float32x4(vertex_colors))
	mesh_handle := s.meshes.get_mut().add(m)

	// Tonemapping off so the capture holds the material's own colours.
	s.commands.spawn(camera.Camera2d{}).insert(render.Tonemapping.none)

	// Spawn the quad with vertex colors
	s.commands.spawn(mesh.Mesh2d{mesh_handle})
		.insert(sprite_render.MeshMaterial2d{s.materials.get_mut().add(sprite_render.ColorMaterial{})})
		.insert(transform.Transform{
			translation: math.Vec3{left_x, 0, 0}
			scale:       math.Vec3{quad, quad, quad}
		})

	// Spawning the quad with vertex colors and a texture results in tinting
	s.commands.spawn(mesh.Mesh2d{mesh_handle})
		.insert(sprite_render.MeshMaterial2d{s.materials.get_mut().add(sprite_render.ColorMaterial{
			texture: texture_handle
		})})
		.insert(transform.Transform{
			translation: math.Vec3{right_x, 0, 0}
			scale:       math.Vec3{quad, quad, quad}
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

// at returns the world position of a point of a quad given as fractions
// from its top-left corner (the mesh's UV origin).
fn at(center_x f32, fx f32, fy f32) (f32, f32) {
	return center_x - quad / 2 + fx * quad, quad / 2 - fy * quad
}

fn linear(c u8) f32 {
	v := f32(c) / 255
	if v <= 0.04045 {
		return v / 12.92
	}
	return f32(stdmath.pow((v + 0.055) / 1.055, 2.4))
}

fn check() ! {
	shot := image.decode(os.read_bytes(capture)!, .png, false)!
	src := image.decode(os.read_bytes('assets/${texture}')!, .png, false)!
	// Corners, 10% in: the plain quad's strongest channel is the corner's colour.
	corners := [
		Corner{0.9, 0.1, 'red', 0},
		Corner{0.1, 0.1, 'green', 1},
		Corner{0.1, 0.9, 'blue', 2},
	]
	for c in corners {
		x, y := at(left_x, c.fx, c.fy)
		p := sample(shot, x, y)
		for k in 0 .. 3 {
			if k != c.channel && int(p[c.channel]) < int(p[k]) + 60 {
				return error('the plain quad near its ${c.name} corner is ${p}')
			}
		}
	}
	wx, wy := at(left_x, 0.9, 0.9)
	white := sample(shot, wx, wy)
	if white[0] < 150 || white[1] < 150 || white[2] < 150 {
		return error('the plain quad near its white corner is ${white}')
	}
	// Each texture cell centre (8 x 8 cells of 32 px): the textured quad is
	// the texture times the plain quad's colour, in linear light.
	for cy in 0 .. 8 {
		for cx in 0 .. 8 {
			fx := (f32(cx) + 0.5) / 8
			fy := (f32(cy) + 0.5) / 8
			lx, ly := at(left_x, fx, fy)
			rx, ry := at(right_x, fx, fy)
			tint := sample(shot, lx, ly)
			got := sample(shot, rx, ry)
			tex := src.pixel_rgba8(u32(fx * f32(src.width)), u32(fy * f32(src.height)))
			for k in 0 .. 3 {
				want := linear(tint[k]) * linear(tex[k])
				diff := f32(stdmath.abs(linear(got[k]) - want))
				if diff > 0.06 {
					return error('cell (${cx}, ${cy}) channel ${k}: ${got[k]} on the textured quad, want texture ${tex[k]} times tint ${tint[k]}')
				}
			}
		}
	}
	bg := sample(shot, -600, 340)
	for p in [[f32(-200), 0], [f32(0), 0], [f32(200), 0], [f32(96), 100]] {
		if bg != sample(shot, p[0], p[1]) {
			return error('something drew at ${p}, outside both quads')
		}
	}
}

struct Corner {
	fx      f32
	fy      f32
	name    string
	channel int
}
