// Phase 6 T2: two actual Material2d key/specialization variants. Every checker
// cell is checked numerically from its mesh UV, alongside the plain variant.
// VOLERY_PROBE_NO_VSYNC=1 explicitly opts into immediate presentation.
import os
import volery
import volery.app
import volery.asset
import volery.camera
import volery.color
import volery.dev_tools.ci_testing
import volery.dev_tools.mesh2d_probe
import volery.ecs
import volery.image
import volery.input
import volery.material
import volery.math
import volery.mesh
import volery.pbr
import volery.render
import volery.sdl
import volery.shader
import volery.shape
import volery.sprite_render
import volery.transform
import volery.window

const capture_path = 'build/mesh2d-probe/mesh2d.png'

// Both annotation fields are explicit for the pinned V attribute contract;
// fragment is empty because registration selects an existing engine module.
@[volery.sprite_render.Material2d(fragment: '', alpha: .opaque)]
struct PatternMaterial {
	tint      math.Vec4 @[material.Uniform: 0]
	checkered bool      @[material.Key]
}

fn (m PatternMaterial) specialize(mut specialization pbr.MaterialSpecialization) {
	if m.checkered {
		specialization.shader_defs << shader.def('CHECKERED')
	}
}

fn main() {
	run_probe() or {
		eprintln(err)
		exit(1)
	}
}

fn run_probe() ! {
	mesh2d_probe.fresh_path(capture_path)!
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:        'Material2d keyed UV specialization'
				resolution:   window.WindowResolution.new(640, 360)
				present_mode: if os.getenv('VOLERY_PROBE_NO_VSYNC') == '1' {
					.immediate
				} else {
					.auto_vsync
				}
			}
		})
		.add_plugins(input.InputPlugin{})
	// Keep generic plugin chains short on the pinned compiler.
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
	a.add_plugins(sprite_render.Material2dPlugin[PatternMaterial]{
		shader_module: 'sprite_render::custom_material2d'
	})
		.add_plugins(sdl.SdlPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
		.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Capture{}))
	status := a.run()
	if status.is_error() {
		return error('native Material2d probe exited with an application error')
	}
	capture := mesh2d_probe.read_capture(capture_path)!
	mesh2d_probe.check_custom(&capture)!
	println('MESH2D_CUSTOM_PASS: distinct keys/pipelines, plain and CHECKERED, every UV cell and exterior RGB')
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[PatternMaterial]]
}

fn (mut s Setup) run() ! {
	quad := s.meshes.get_mut().add(mesh.rectangle(shape.Rectangle{ half_size: math.Vec2{1, 0.8} }))
	t := mesh2d_probe.custom_tint
	plain := PatternMaterial{ tint: math.Vec4{t[0], t[1], t[2], 1}, checkered: false }
	pattern := PatternMaterial{ tint: math.Vec4{t[0], t[1], t[2], 1}, checkered: true }
	assert material.material_key(&plain) != material.material_key(&pattern)
	for column, value in [plain, pattern] {
		mat := s.materials.get_mut().add(value)
		center := mesh2d_probe.custom_center(column)
		s.commands.spawn(mesh.Mesh2d{quad})
			.insert(sprite_render.CustomMeshMaterial2d[PatternMaterial]{mat})
			.insert(transform.Transform{ translation: math.Vec3{center.x, center.y, 0} })
	}
	cam := s.commands.spawn(camera.Camera2d{})
	cam.insert(camera.Projection.from_orthographic(camera.OrthographicProjection{
		near:         -1000
		scaling_mode: camera.ScalingMode{ kind: .fixed, a: 8, b: 4.5 }
	}))
	cam.insert(camera.Camera{ clear_color: camera.clear_custom(color.linear_rgb(0, 0, 0)) })
	cam.insert(render.Tonemapping.none)
	cam.insert(render.DebandDither.disabled)
	cam.insert(render.Msaa.off)
}

struct Capture {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	frame := s.frames.get().count
	if frame == 10 {
		mesh2d_probe.assert_phases(2, 0, 0)
		assert_prepared_variants()
		s.commands.spawn(render.Screenshot{ path: capture_path })
	}
	if frame >= 16 {
		s.exit.write(app.AppExit.success())
	}
}

fn assert_prepared_variants() {
	state := pbr.mesh_material_state()
	assert state.pipelines.len == 2, 'specialization must create two canonical pipelines'
	mut plain_count := 0
	mut checker_count := 0
	mut keys := []u64{}
	for _, instance in state.instances_2d {
		props := pbr.material_properties(instance.material_type)
		assert props.name.ends_with('PatternMaterial')
		prepared := props.get_prepared(instance.material_key) or {
			panic('custom Material2d was not prepared')
		}
		assert prepared.uniforms.len == 1
		assert prepared.uniforms[0].binding == shader.ub_material_first
		assert prepared.uniforms[0].bytes.len == 16
		keys << prepared.key
		if prepared.shader_defs.any(it.name == 'CHECKERED' && it.value == 1) {
			checker_count++
		} else {
			plain_count++
		}
	}
	assert plain_count == 1 && checker_count == 1
	assert keys.len == 2 && keys[0] != keys[1]
}
