// mesh_shader_intro (Bevy's examples/shader_advanced/mesh_shader_intro.rs):
// mesh shaders replace the vertex stage with compute-like workgroups that
// output primitives. A task shader launches `time`³ mesh workgroups; each
// outputs a hard-coded cube at its workgroup position, coloured by it, with
// primitives culled by a time-based sine wave. The draw runs in the 3D main
// pass after the opaque scene (a cuboid lit by a shadowed point light).
//
// Mesh shaders are not in sokol, so this goes through the native-API escape
// hatch (Phase 14 T14e): GLSL with GL_EXT_mesh_shader, compiled to MSL, in a
// Metal mesh pipeline drawn through sokol's open encoder. Metal (Apple GPUs
// with Metal 3) only; elsewhere the example logs that and shows the scene.
// Divergence: Bevy lets the workgroup count pass the GPU limit and every
// cube vanishes; Metal rejects such grids, so the task shader launches none
// past 1024 (10³), which looks the same.
//
// Bounded run (not interactive): time steps 1/60 s per frame; at frame 150
// (time ≈ 2.5 s, 2³ cubes) it captures the window and checks that the cube
// at (1, 0, 0) is red and the one at (0, 1, 0) green.
import os
import time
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
import volery.pkg.log as vlog
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.window

const capture = 'build/mesh_shader_intro.png'
const logger = vlog.target('mesh_shader_intro')

const task_src = $embed_file('../../assets/shaders/mesh_shader_intro/task.glsl')
const mesh_src = $embed_file('../../assets/shaders/mesh_shader_intro/mesh.glsl')
const fragment_src = $embed_file('../../assets/shaders/mesh_shader_intro/fragment.glsl')

struct Probe {
mut:
	clip_from_world math.Mat4
	captured        bool
	mesh_shaders    bool // the device had mesh shaders (read while it is up)
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'mesh_shader_intro'
				resolution: window.WindowResolution.new(800, 600)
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
		.add_plugins(MeshShaderDemoPlugin{})
		.insert_resource(Probe{})
	if !sdl.interactive() {
		a.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{time.second / 60}))
	}
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('mesh_shader_intro exited with an application error')
		exit(1)
	}
	if sdl.interactive() || !a.world().resource[Probe]().mesh_shaders {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('mesh_shader_intro: ${err}')
		exit(1)
	}
	println('MESH_SHADER_INTRO_PASS: red and green mesh-shader cubes')
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
}

fn (mut s Setup) run() ! {
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.cuboid(shape.cuboid(0.5, 0.5,
		0.5)))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.srgb_u8(124, 144, 255)
		})})
		.insert(transform.from_xyz(0, 0.5, 0))
	s.commands.spawn(light.PointLight{ shadow_maps_enabled: true })
		.insert(transform.from_xyz(4, 8, 4))
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(-9, 1, -9).looking_at(math.vec3(9, 4, 9), math.vec3_y))
		.insert(render.Msaa.off)
}

// --- The mesh-shader plugin (Bevy's MeshShaderDemoPlugin) -----------------

struct MeshShaderDemoPlugin {}

// MeshShaderState holds the compiled stages and one pipeline per view
// format (Bevy queues one pipeline for the core 3D formats).
struct MeshShaderState {
mut:
	failed    bool
	task      render.NativeLibrary
	mesh      render.NativeLibrary
	fragment  render.NativeLibrary
	pipelines map[string]render.NativeMeshPipeline
}

fn (p MeshShaderDemoPlugin) build(mut a app.App) {
	state := &MeshShaderState{}
	mut ctx := render.context()
	ctx.add_view_hook(fn [state] (view &render.ExtractedView, mut ctx render.RenderContext) {
		mut st := unsafe { state }
		draw_mesh_shader_cubes(mut st, view, ctx)
	})
}

fn (mut st MeshShaderState) init() ! {
	st.task = render.NativeLibrary.compile(task_src.to_string(), .task, 'task.glsl')!
	st.mesh = render.NativeLibrary.compile(mesh_src.to_string(), .mesh, 'mesh.glsl')!
	st.fragment = render.NativeLibrary.compile(fragment_src.to_string(), .fragment, 'fragment.glsl')!
}

fn (mut st MeshShaderState) pipeline(f render.ViewTargetFormat) !render.NativeMeshPipeline {
	key := '${f.color} ${f.depth} ${f.sample_count}'
	if p := st.pipelines[key] {
		return p
	}
	if st.pipelines.len == 0 {
		st.init()!
	}
	p := render.NativeMeshPipeline.new(render.NativeMeshPipelineDescriptor{
		task:     &st.task
		mesh:     &st.mesh
		fragment: &st.fragment
		color:    f.color
		depth:    f.depth
		samples:  f.sample_count
	})!
	st.pipelines[key] = p
	return p
}

// draw_mesh_shader_cubes runs in the view's main pass, after the opaque
// scene (Bevy's `draw_mesh_shader_cubes` after `main_opaque_pass_3d`).
fn draw_mesh_shader_cubes(mut st MeshShaderState, view &render.ExtractedView, ctx &render.RenderContext) {
	if st.failed {
		return
	}
	if !render.native_supports(.mesh_shader) {
		logger.warn('this device has no mesh shaders (Metal 3 on Apple GPUs); drawing the scene only')
		st.failed = true
		return
	}
	p := st.pipeline(view.format) or {
		logger.error('mesh shader pipeline: ${err.msg()}')
		st.failed = true
		return
	}
	// Params (std140): clip_from_world, then time in x.
	clip_from_world := view.clip_from_view.mul_mat4(view.world_from_view.inverse())
	mut params := []u8{len: 80}
	unsafe { vmemcpy(params.data, &clip_from_world, 64) }
	t := ctx.globals.time
	unsafe { vmemcpy(&u8(params.data) + 64, &t, 4) }
	render.native_draw_mesh_tasks(&p, params, [1, 1, 1]!, 1, 1)
}

// --- Bounded check ----------------------------------------------------------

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
	if n == 150 {
		ctx := render.context()
		if ctx.views.len != 1 {
			return error('expected one view, got ${ctx.views.len}')
		}
		v := ctx.views[0]
		mut p := s.probe.get_mut()
		p.clip_from_world = v.clip_from_view.mul_mat4(v.world_from_view.inverse())
		p.captured = true
		p.mesh_shaders = render.native_supports(.mesh_shader)
		s.commands.spawn(render.Screenshot{ path: capture })
	}
	if n >= 156 {
		s.exit.write(app.AppExit.success())
	}
}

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
	// With 2³ workgroups, the cube at grid (1, 0, 0) is coloured (0.5, 0, 0)
	// and the one at (0, 1, 0) (0, 0.5, 0); check the face towards the camera
	// (camera at -9, 1, -9).
	red := pixel(&img, p.clip_from_world, math.vec3(1, 0, -0.1))
	green := pixel(&img, p.clip_from_world, math.vec3(0, 1, -0.1))
	if int(red[0]) < 60 || int(red[0]) < 2 * int(red[1]) || int(red[0]) < 2 * int(red[2]) {
		return error('cube at (1, 0, 0) is ${red}, want red')
	}
	if int(green[1]) < 60 || int(green[1]) < 2 * int(green[0]) || int(green[1]) < 2 * int(green[2]) {
		return error('cube at (0, 1, 0) is ${green}, want green')
	}
}
