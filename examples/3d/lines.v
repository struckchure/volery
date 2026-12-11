// lines: a custom material that draws basic lines in 3D (Bevy's 3d/lines).
// A line-list mesh (every pair of points is a line) in green and a
// line-strip mesh (a line between consecutive points) in blue, through the
// shader assets/shaders/line_material.glsl. The strip's indices hold a
// primitive restart, so it leaves out the line between its second and
// third points.
// Bounded run: it captures the lines and checks each line's colour where
// its midpoint projects, and that the restart left a gap.
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.assets.shaders.gen
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.transform
import volery.pkg.window

const capture = 'build/lines.png'
const capture_frame = 20
const list_at = math.Vec3{-1.5, 0, 0}
const strip_at = math.Vec3{0.5, 0, 0}

// The lines are drawn from these points; the checks use them too.
const list_lines = [[math.Vec3{}, math.Vec3{1, 1, 0}], [math.Vec3{1, 1, 0}, math.Vec3{1, 0, 0}]]
const strip_points = [math.Vec3{}, math.Vec3{1, 1, 0}, math.Vec3{2, 0, 0}, math.Vec3{2, 1, 0},
	math.Vec3{3, 1, 0}]

// Probe holds where the checked points project: each list line's and
// strip line's midpoint, and the midpoint of the gap.
struct Probe {
mut:
	green []math.Vec2
	blue  []math.Vec2
	gap   math.Vec2
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title: 'lines'
			}
		})
		.add_plugins(input.InputPlugin{})
		.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
	a.add_plugins(render.ShaderVariantsPlugin{
		table: gen.table()
	})
		.add_plugins(ci_testing.CiTestingPlugin{})
		.add_plugins(sdl.SdlPlugin{})
		.add_plugins(pbr.MaterialPlugin[LineMaterial]{})
		.insert_resource(Probe{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('lines exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('lines: ${err}')
		exit(1)
	}
	println('LINES_PASS: green line list, blue line strip with a primitive-restart gap')
}

// LineMaterial is the data passed to the shader.
@[volery.pbr.Material(fragment: 'shaders/line_material.glsl')]
struct LineMaterial {
	color color.LinearRgba @[material.Uniform: 0]
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[LineMaterial]]
}

fn (mut s Setup) run() ! {
	// Spawn a list of lines with start and end points for each lines
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(line_list(list_lines))})
		.insert(pbr.MeshMaterial3d[LineMaterial]{s.materials.get_mut().add(LineMaterial{
			color: color.LinearRgba{0, 1, 0, 1}
		})})
		.insert(transform.from_translation(list_at))

	// Spawn a line strip that goes from point to point
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(line_strip(strip_points, mesh.indices_u16([
		u16(0),
		1,
		0xffff, // primitive restart
		2,
		3,
		4,
	])))})
		.insert(pbr.MeshMaterial3d[LineMaterial]{s.materials.get_mut().add(LineMaterial{
			color: color.LinearRgba{0, 0, 1, 1}
		})})
		.insert(transform.from_translation(strip_at))

	// camera
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(-2, 2.5, 5).looking_at(math.Vec3{}, math.vec3_y))
}

// line_list makes a mesh of lines with a start and end position (Bevy's
// `From<LineList> for Mesh`).
fn line_list(lines [][]math.Vec3) mesh.Mesh {
	mut vertices := [][3]f32{}
	for l in lines {
		for p in l {
			vertices << [p.x, p.y, p.z]!
		}
	}
	// This tells the GPU that the positions are a list of lines where
	// every pair is a start and end point
	return mesh.Mesh.new(.line_list, image.RenderAssetUsages{ main_world: false })
		.with_inserted_attribute(
		// Add the vertices positions as an attribute
		mesh.attribute_position, mesh.float32x3(vertices))
}

// line_strip makes a mesh with a line between each consecutive point
// (Bevy's `From<LineStrip> for Mesh`).
fn line_strip(points []math.Vec3, indices mesh.Indices) mesh.Mesh {
	// This tells the GPU that the positions are a list of points where a
	// line will be drawn between each consecutive point
	return mesh.Mesh.new(.line_strip, image.RenderAssetUsages{ main_world: false })
		.with_inserted_attribute(
		// Add the point positions as an attribute
		mesh.attribute_position, mesh.float32x3(points.map([it.x, it.y, it.z]!)))
		.with_inserted_indices(indices)
}

struct CameraItem {
	cam &camera.Camera
	gt  &transform.GlobalTransform
}

struct Capture {
	frames ecs.Res[app.FrameCount]
mut:
	commands ecs.Commands
	cameras  ecs.Query[CameraItem]
	probe    ecs.ResMut[Probe]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	n := int(s.frames.get().count)
	if n == capture_frame {
		c := s.cameras.single()!
		mut p := s.probe.get_mut()
		mid := fn (a math.Vec3, b math.Vec3) math.Vec3 {
			return (a + b).mul_scalar(0.5)
		}
		for l in list_lines {
			p.green << c.cam.world_to_viewport(c.gt, list_at + mid(l[0], l[1]))!
		}
		for k in [0, 2, 3] {
			p.blue << c.cam.world_to_viewport(c.gt, strip_at + mid(strip_points[k], strip_points[k + 1]))!
		}
		p.gap = c.cam.world_to_viewport(c.gt, strip_at + mid(strip_points[1], strip_points[2]))!
		s.commands.spawn(render.Screenshot{ path: capture })
	}
	if n >= capture_frame + 6 {
		s.exit.write(app.AppExit.success())
	}
}

// near reports whether a pixel `want` accepts lies within 3 logical
// pixels of a window position.
fn near(img &image.Image, at math.Vec2, sf f32, want fn ([4]u8) bool) bool {
	for dy := f32(-3); dy <= 3; dy += 0.5 {
		for dx := f32(-3); dx <= 3; dx += 0.5 {
			if want(img.pixel_rgba8(u32((at.x + dx) * sf), u32((at.y + dy) * sf))) {
				return true
			}
		}
	}
	return false
}

fn is_green(p [4]u8) bool {
	return p[1] > 120 && p[0] < 90 && p[2] < 90
}

fn is_blue(p [4]u8) bool {
	return p[2] > 120 && p[0] < 90 && p[1] < 90
}

fn check(p &Probe) ! {
	img := image.decode(os.read_bytes(capture)!, .png, false)!
	sf := f32(img.width) / 1280
	for i, at in p.green {
		if !near(img, at, sf, is_green) {
			return error('no green at line ${i} of the list (${at})')
		}
	}
	for i, at in p.blue {
		if !near(img, at, sf, is_blue) {
			return error('no blue at line ${i} of the strip (${at})')
		}
	}
	if near(img, p.gap, sf, is_blue) {
		return error('blue at ${p.gap}: the primitive restart did not break the strip')
	}
}
