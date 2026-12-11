// vertex_colors: per-vertex colours on a mesh (Bevy's 3d/vertex_colors): a
// cube whose vertices are coloured by their positions, so each face is a
// gradient, under a white material (vertex colours multiply the base
// colour). Bounded run: it checks the tint of the three faces the camera
// sees and the gradient across the front face.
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
import volery.pkg.transform
import volery.pkg.window

const capture = 'build/vertex_colors.png'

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
				title:      'vertex_colors'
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
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('vertex_colors exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('vertex_colors: ${err}')
		exit(1)
	}
	println('VERTEX_COLORS_PASS: each face has its tint and the front face its gradient')
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
}

fn (mut s Setup) run() ! {
	// plane
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{2.5, 2.5}
	}, mesh.PlaneMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.srgb(0.3, 0.5, 0.3)
		})})
	// cube
	// Assign vertex colors based on vertex positions
	mut colorful_cube := mesh.cuboid(shape.Cuboid{})
	if values := colorful_cube.attribute(mesh.attribute_position) {
		if positions := values.as_float3() {
			colors := positions.map([(1 - it[0]) / 2, (1 - it[1]) / 2, (1 - it[2]) / 2, 1]!)
			colorful_cube.insert_attribute(mesh.attribute_color, mesh.float32x4(colors))
		}
	}
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(colorful_cube)})
		.insert(
		// White is the default colour. Vertex colours are multiplied by the
		// base colour, so white is what you likely want with them.
		pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.srgb(1, 1, 1)
		})})
		.insert(transform.from_xyz(0, 0.5, 0))
	// Light
	s.commands.spawn(light.PointLight{ shadow_maps_enabled: true })
		.insert(transform.from_xyz(4, 5, 4).looking_at(math.Vec3{}, math.vec3_y))
	// Camera
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(-2, 2.5, 5).looking_at(math.Vec3{}, math.vec3_y))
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

// pixel returns the capture's pixel where world point `p` projects.
fn pixel(img &image.Image, m math.Mat4, p math.Vec3) [4]u8 {
	ndc := m.project_point3(p)
	x := (ndc.x * 0.5 + 0.5) * f32(img.width)
	y := (0.5 - ndc.y * 0.5) * f32(img.height)
	return img.pixel_rgba8(u32(x), u32(y))
}

fn check(p &Probe) ! {
	if !p.captured {
		return error('no capture')
	}
	img := image.decode(os.read_bytes(capture)!, .png, false)!
	m := p.clip_from_world
	// A vertex at cube position (x, y, z) has colour ((1 - x) / 2,
	// (1 - y) / 2, (1 - z) / 2): 0.25 on the +axis side, 0.75 on the other.
	// The top face (+y) is low in green, the front face (+z) low in blue.
	top := pixel(&img, m, math.Vec3{0, 1, 0})
	if int(top[1]) > int(top[0]) - 15 || int(top[1]) > int(top[2]) - 15 {
		return error('top face is ${top}, want less green than red and blue')
	}
	front := pixel(&img, m, math.Vec3{0, 0.5, 0.5})
	if int(front[2]) > int(front[0]) - 15 || int(front[2]) > int(front[1]) - 15 {
		return error('front face is ${front}, want less blue than red and green')
	}
	// The left face (-x) is high in red. The light does not reach it.
	left := pixel(&img, m, math.Vec3{-0.5, 0.5, 0})
	if int(left[0]) < int(left[1]) + 5 || int(left[0]) < int(left[2]) + 5 {
		return error('left face is ${left}, want more red than green and blue')
	}
	// Across the front face red falls from left to right and green from
	// bottom to top.
	front_left := pixel(&img, m, math.Vec3{-0.4, 0.5, 0.5})
	front_right := pixel(&img, m, math.Vec3{0.4, 0.5, 0.5})
	if int(front_left[0]) < int(front_right[0]) + 15 {
		return error('front face red is ${front_left[0]} on the left and ${front_right[0]} on the right, want a falling gradient')
	}
	front_top := pixel(&img, m, math.Vec3{0, 0.9, 0.5})
	front_bottom := pixel(&img, m, math.Vec3{0, 0.1, 0.5})
	if int(front_bottom[1]) < int(front_top[1]) + 15 {
		return error('front face green is ${front_bottom[1]} at the bottom and ${front_top[1]} at the top, want a falling gradient')
	}
}
