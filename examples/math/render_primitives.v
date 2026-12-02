// render_primitives: the 2D math primitives as meshes with ColorMaterial
// (after Bevy's math/render_primitives, 2D mode): circle, ellipse,
// rectangle, rhombus, triangle, regular polygon, annulus, capsule, circular
// sector and circular segment, each in its own colour. The 3D primitives
// are in 3d/3d_shapes. Bounded run: it checks every shape filled its
// centre (the annulus its ring) with its own colour.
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

const capture = 'build/render_primitives.png'

const names = ['circle', 'ellipse', 'rectangle', 'rhombus', 'triangle', 'hexagon', 'annulus', 'capsule',
	'circular sector', 'circular segment']

// probe_offset is where to sample each shape, relative to its centre (the
// annulus has a hole; a segment's area lies towards its arc).
const probe_offsets = [[f32(0), 0], [f32(0), 0], [f32(0), 0], [f32(0), 0], [f32(0), -10], [f32(0),
	0], [f32(0), 40], [f32(0), 0], [f32(0), 20], [f32(0), 35]]

fn tint(i int) [3]u8 {
	hue := f32(i) / f32(names.len)
	c := color.hsl(hue * 360, 0.9, 0.55).to_srgba()
	return [u8(c.red * 255 + 0.5), u8(c.green * 255 + 0.5), u8(c.blue * 255 + 0.5)]!
}

fn center(i int) math.Vec2 {
	return math.Vec2{-240 + f32(i % 5) * 120, if i < 5 { f32(80) } else { -80 }}
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:        'render_primitives'
				resolution:   window.WindowResolution.new(640, 360)
				present_mode: if os.getenv('VOLERY_PROBE_NO_VSYNC') == '1' {
					.immediate
				} else {
					.auto_vsync
				}
			}
		})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
	a.add_plugins(sprite_render.ColorMaterialPlugin{})
		.add_plugins(sdl.SdlPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('render_primitives exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check() or {
		eprintln('render_primitives: ${err}')
		exit(1)
	}
	println('RENDER_PRIMITIVES_PASS: ${names.len} 2D primitives')
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[sprite_render.ColorMaterial]]
}

fn (mut s Setup) run() ! {
	shapes := [
		mesh.circle(shape.Circle{ radius: 50 }, mesh.CircleMeshOptions{}),
		mesh.ellipse(shape.Ellipse{ half_size: math.Vec2{50, 30} }, mesh.CircleMeshOptions{}),
		mesh.rectangle(shape.Rectangle{ half_size: math.Vec2{45, 35} }),
		mesh.rhombus(shape.Rhombus{ half_diagonals: math.Vec2{45, 50} }),
		mesh.triangle2d(shape.Triangle2d{
			vertices: [math.Vec2{0, 50}, math.Vec2{-50, -40}, math.Vec2{50, -40}]!
		}),
		mesh.regular_polygon(shape.RegularPolygon{
			circumcircle: shape.Circle{50}
			sides:        6
		}),
		mesh.annulus(shape.Annulus{
			inner_circle: shape.Circle{25}
			outer_circle: shape.Circle{50}
		}, mesh.CircleMeshOptions{}),
		mesh.capsule2d(shape.Capsule2d{ radius: 25, half_length: 25 }, mesh.Capsule2dMeshOptions{}),
		mesh.circular_sector(shape.CircularSector{
			arc: shape.Arc2d{
				radius:     50
				half_angle: 1
			}
		}, mesh.CircularMeshOptions{}),
		mesh.circular_segment(shape.CircularSegment{
			arc: shape.Arc2d{
				radius:     50
				half_angle: 1.6
			}
		}, mesh.CircularMeshOptions{}),
	]
	for i, m in shapes {
		c := tint(i)
		pos := center(i)
		s.commands.spawn(mesh.Mesh2d{s.meshes.get_mut().add(m)})
			.insert(sprite_render.MeshMaterial2d{s.materials.get_mut().add(sprite_render.ColorMaterial{
				color: color.srgb_u8(c[0], c[1], c[2])
			})})
			.insert(transform.Transform{ translation: math.Vec3{pos.x, pos.y, 0} })
	}
	s.commands.spawn(camera.Camera2d{})
		.insert(camera.Camera{ clear_color: camera.clear_custom(color.srgb(0.05, 0.05, 0.05)) })
		.insert(render.Tonemapping.none)
		.insert(render.DebandDither.disabled)
}

struct Capture {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	n := s.frames.get().count
	if n == 8 {
		s.commands.spawn(render.Screenshot{ path: capture })
	}
	if n >= 12 {
		s.exit.write(app.AppExit.success())
	}
}

fn check() ! {
	img := image.decode(os.read_bytes(capture)!, .png, false)!
	sx := f32(img.width) / 640
	sy := f32(img.height) / 360
	for i, name in names {
		pos := center(i)
		o := probe_offsets[i]
		px := img.pixel_rgba8(u32((pos.x + o[0] + 320) * sx), u32((180 - pos.y - o[1]) * sy))
		want := tint(i)
		for c in 0 .. 3 {
			if stdmath.abs(int(px[c]) - int(want[c])) > 4 {
				return error('${name}: pixel ${px}, want ${want}')
			}
		}
	}
	// The annulus' hole shows the background.
	hole := center(6)
	bg := img.pixel_rgba8(u32((hole.x + 320) * sx), u32((180 - hole.y) * sy))
	if int(bg[0]) + int(bg[1]) + int(bg[2]) > 60 {
		return error('annulus: the hole is filled (${bg})')
	}
}
