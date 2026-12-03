// shader_prepass (Bevy's `examples/shader/shader_prepass.rs`): a camera with
// depth, normal and motion-vector prepasses, and a large quad whose material
// (assets/shaders/show_prepass.glsl) shows one prepass output through
// `pbr::prepass::utils`. Bevy switches the output with Space; this port steps
// through depth, normals and motion vectors on its own and checks each:
// the near cube is brighter than the far floor in depth, the floor's normal
// is up (green), and the spinning cube moves while the floor does not.
// Simplified from Bevy: the blended cube uses StandardMaterial, and there is
// no help text.
import math as stdmath
import os
import volery
import volery.assets.shaders.gen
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

const capture_dir = 'build/shader_prepass'

// CustomMaterial is Bevy's: a colour times a texture (custom_material.glsl).
@[volery.pbr.Material(fragment: 'shaders/custom_material.glsl', alpha: .opaque)]
struct CustomMaterial {
	color         color.LinearRgba           @[material.Uniform: 0]
	color_texture ?asset.Handle[image.Image] @[material.Texture: 1; material.Sampler: 2]
}

// PrepassOutputMaterial shows a prepass output; it is not itself in the
// prepass or in shadows (Bevy's `enable_prepass` / `enable_shadows` false).
@[volery.pbr.Material(fragment: 'shaders/show_prepass.glsl', alpha: .blend)]
struct PrepassOutputMaterial {
mut:
	show_depth          int @[material.Uniform: 0]
	show_normals        int @[material.Uniform: 0]
	show_motion_vectors int @[material.Uniform: 0]
	padding             int @[material.Uniform: 0]
}

fn (m PrepassOutputMaterial) enable_prepass() bool {
	return false
}

fn (m PrepassOutputMaterial) enable_shadows() bool {
	return false
}

struct Rotates {}

struct Probe {
mut:
	output          ?asset.Handle[PrepassOutputMaterial]
	clip_from_world math.Mat4
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in ['depth', 'normals', 'motion'] {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'shader_prepass'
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
		.add_plugins(pbr.MaterialPlugin[CustomMaterial]{})
		.add_plugins(pbr.MaterialPlugin[PrepassOutputMaterial]{})
		.insert_resource(Probe{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Rotate{}))
		.add_systems(app.update, ecs.system(Cycle{}))
	if a.run().is_error() {
		eprintln('shader_prepass exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('shader_prepass: ${err}')
		exit(1)
	}
	println('SHADER_PREPASS_PASS: depth, normals and motion vectors shown')
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

struct Setup {
mut:
	commands         ecs.Commands
	meshes           ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials        ecs.ResMut[asset.Assets[CustomMaterial]]
	std_materials    ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	output_materials ecs.ResMut[asset.Assets[PrepassOutputMaterial]]
	probe            ecs.ResMut[Probe]
	server           ecs.Res[asset.AssetServer]
}

fn (mut s Setup) run() ! {
	// camera
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(-2, 3, 5).looking_at(math.Vec3{}, math.vec3_y))
		.insert(render.Msaa.off)
		.insert(environment.DepthPrepass{})
		.insert(environment.NormalPrepass{})
		.insert(environment.MotionVectorPrepass{})
	// plane
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{2.5, 2.5}
	}, mesh.PlaneMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.std_materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.srgb(0.3, 0.5, 0.3)
		})})
	// A quad that shows the outputs of the prepass. To make it easy, it is
	// just a large quad in front of the camera.
	output := s.output_materials.get_mut().add(PrepassOutputMaterial{})
	s.probe.get_mut().output = output
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.rectangle(shape.Rectangle{
		half_size: math.Vec2{10, 10}
	}))})
		.insert(pbr.MeshMaterial3d[PrepassOutputMaterial]{output})
		.insert(transform.from_xyz(-0.75, 1.25, 3).looking_at(math.Vec3{2, -2.5, -5},
			math.vec3_y))
		.insert(light.NotShadowCaster{})
	icon := s.server.get().load[image.Image]('textures/volery_test.png')
	// Opaque cube
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{}))})
		.insert(pbr.MeshMaterial3d[CustomMaterial]{s.materials.get_mut().add(CustomMaterial{
			color:         color.LinearRgba{1, 1, 1, 1}
			color_texture: icon
		})})
		.insert(transform.from_xyz(-1, 0.5, 0))
		.insert(Rotates{})
	// Cube with alpha mask
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.std_materials.get_mut().add(pbr.StandardMaterial{
			alpha_mode:         .mask
			alpha_cutoff:       1.0
			base_color_texture: pbr.MaterialTexture{
				handle: icon
			}
		})})
		.insert(transform.from_xyz(0, 0.5, 0))
	// Cube with alpha blending (Bevy: a CustomMaterial; it is not in the
	// prepass either way)
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.std_materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.linear_rgba(1, 1, 1, 0.5)
			alpha_mode: .blend
		})})
		.insert(transform.from_xyz(1, 0.5, 0))
	// light
	s.commands.spawn(light.PointLight{ shadow_maps_enabled: true })
		.insert(transform.from_xyz(4, 8, 4))
}

struct RotateItem {
	_ ecs.With[Rotates]
mut:
	tf &transform.Transform
}

// Rotate spins the opaque cube about z (Bevy's `rotate`).
struct Rotate {
	clock ecs.Res[vtime.Time[vtime.Empty]]
mut:
	q ecs.Query[RotateItem]
}

fn (mut s Rotate) run() ! {
	t := s.clock.get().elapsed_secs()
	rot := (f32(stdmath.sin(t)) * 0.5 + 0.5) * f32(stdmath.pi) * 2
	for mut item in s.q.iter_mut() {
		item.tf.rotation = math.quat_from_rotation_z(rot)
	}
}

// Cycle shows depth, then normals, then motion vectors, capturing each (in
// place of Bevy's Space key).
struct Cycle {
mut:
	commands  ecs.Commands
	frames    ecs.Res[app.FrameCount]
	probe     ecs.ResMut[Probe]
	materials ecs.ResMut[asset.Assets[PrepassOutputMaterial]]
	exit      ecs.MessageWriter[app.AppExit]
}

fn (mut s Cycle) run() ! {
	if sdl.interactive() {
		return
	}
	n := s.frames.get().count
	h := s.probe.get().output or { return }
	mut m := s.materials.get_mut().get_mut(h.id) or { return }
	match n {
		8 {
			m.show_depth = 1
		}
		14 {
			ctx := render.context()
			v := ctx.views[0]
			s.probe.get_mut().clip_from_world = v.clip_from_view.mul_mat4(v.world_from_view.inverse())
			s.commands.spawn(render.Screenshot{ path: capture_path('depth') })
		}
		16 {
			m.show_depth = 0
			m.show_normals = 1
		}
		22 {
			s.commands.spawn(render.Screenshot{ path: capture_path('normals') })
		}
		24 {
			m.show_normals = 0
			m.show_motion_vectors = 1
		}
		30 {
			s.commands.spawn(render.Screenshot{ path: capture_path('motion') })
		}
		36 {
			s.exit.write(app.AppExit.success())
		}
		else {}
	}
}

fn pixel(img &image.Image, m math.Mat4, p math.Vec3) [4]u8 {
	ndc := m.project_point3(p)
	x := (ndc.x * 0.5 + 0.5) * f32(img.width)
	y := (0.5 - ndc.y * 0.5) * f32(img.height)
	return img.pixel_rgba8(u32(x), u32(y))
}

fn check(p &Probe) ! {
	m := p.clip_from_world
	// A floor point in front of the cubes and the spinning cube's front centre.
	floor := math.Vec3{1.5, 0, 2}
	cube := math.Vec3{-1, 0.5, 0.5}
	depth := image.decode(os.read_bytes(capture_path('depth'))!, .png, false)!
	d_cube := pixel(&depth, m, cube)
	d_sky := depth.pixel_rgba8(depth.width / 2, 4)
	if d_cube[0] != d_cube[1] || d_cube[1] != d_cube[2] {
		return error('depth: the cube ${d_cube} is not grey')
	}
	// Reverse-Z: geometry is nearer than the cleared background (depth 0).
	if d_cube[0] <= d_sky[0] {
		return error('depth: the cube ${d_cube} is not brighter than the background ${d_sky}')
	}
	normals := image.decode(os.read_bytes(capture_path('normals'))!, .png, false)!
	n_floor := pixel(&normals, m, floor)
	if int(n_floor[1]) < 120 || int(n_floor[1]) < int(n_floor[0]) + 60
		|| int(n_floor[1]) < int(n_floor[2]) + 60 {
		return error('normals: the floor ${n_floor} is not up (green)')
	}
	motion := image.decode(os.read_bytes(capture_path('motion'))!, .png, false)!
	m_floor := pixel(&motion, m, floor)
	if m_floor[0] > 8 || m_floor[1] > 8 {
		return error('motion: the still floor ${m_floor} moves')
	}
	// Only the spinning cube moves: some pixels, not most of the image.
	mut moving := 0
	for y in 0 .. motion.height {
		for x in 0 .. motion.width {
			px := motion.pixel_rgba8(x, y)
			if px[0] > 40 || px[1] > 40 {
				moving++
			}
		}
	}
	total := int(motion.width * motion.height)
	if moving < total / 100 || moving > total / 4 {
		return error('motion: ${moving} of ${total} pixels move, want only the spinning cube')
	}
}
