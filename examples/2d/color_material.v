// color_material: 2D meshes with plain-colour `ColorMaterial`s (no texture);
// the captured colours and alpha are checked against computed values.
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.sprite_render
import volery.pkg.window

const capture_dir = 'build/color-material'

struct Probe {
mut:
	material ?asset.Handle[sprite_render.ColorMaterial]
}

fn main() {
	if os.getenv('VOLERY_INTERACTIVE') == '1' {
		panic('color_material is a bounded acceptance probe; unset VOLERY_INTERACTIVE')
	}
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in ['opaque', 'blend'] {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:        'I3 ColorMaterial Mesh2d acceptance'
				resolution:   window.WindowResolution.new(320, 240)
				// Optional GL diagnostic only; default remains vsynced.
				present_mode: if os.getenv('VOLERY_PROBE_NO_VSYNC') == '1' {
					.immediate
				} else {
					.auto_vsync
				}
			}
		})
		.add_plugins(input.InputPlugin{})
		.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
		.add_plugins(sprite_render.ColorMaterialPlugin{})
	a.insert_resource(Probe{})
	// ScriptedInput disables native surfaces. Bound the normal native
	// runner with AppExit instead, so captures exercise the real pass.
	a.add_plugins(sdl.SdlPlugin{})
		.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(CapturePhases{}))
		.run()
	check_capture('opaque', [f32(0.2), 0.6, 0.9]!)
	check_capture('blend', [f32(0.05), 0.15, 0.225]!)
	println('COLOR_MATERIAL_I3_PASS: Mesh2d opaque -> blend, CPU RGB reference')
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[sprite_render.ColorMaterial]]
	probe     ecs.ResMut[Probe]
}

fn (mut s Setup) run() ! {
	quad := s.meshes.get_mut().add(mesh.rectangle(shape.Rectangle{}))
	mat := s.materials.get_mut().add(sprite_render.ColorMaterial{
		color:      color.linear_rgba(0.2, 0.6, 0.9, 0.25)
		alpha_mode: .opaque
	})
	s.probe.get_mut().material = mat
	s.commands.spawn(mesh.Mesh2d{quad}).insert(sprite_render.MeshMaterial2d{mat})
	cam := s.commands.spawn(camera.Camera2d{})
	cam.insert(camera.Projection.from_orthographic(camera.OrthographicProjection{
		near:         -1000
		scaling_mode: camera.ScalingMode{
			kind: .fixed
			a:    4
			b:    3
		}
	}))
	cam.insert(camera.Camera{ clear_color: camera.clear_custom(color.linear_rgb(0, 0, 0)) })
	cam.insert(render.Tonemapping.none)
	if os.getenv('VOLERY_PROBE_MSAA') == '4' {
		cam.insert(render.Msaa.sample4)
	} else {
		cam.insert(render.Msaa.off)
	}
	if os.getenv('VOLERY_PROBE_HDR') == '1' {
		cam.insert(render.Hdr{})
	}
}

struct CapturePhases {
mut:
	commands  ecs.Commands
	exit      ecs.MessageWriter[app.AppExit]
	frames    ecs.Res[app.FrameCount]
	probe     ecs.Res[Probe]
	materials ecs.ResMut[asset.Assets[sprite_render.ColorMaterial]]
}

fn (mut s CapturePhases) run() ! {
	frame := s.frames.get().count
	if frame >= 20 {
		s.exit.write(app.AppExit.success())
		return
	}
	if frame == 10 {
		h := s.probe.get().material or { return error('probe material missing') }
		mut m := s.materials.get_mut().get_mut(h.id) or { return error('probe asset missing') }
		m.alpha_mode = .blend
	}
	name := match frame {
		6 { 'opaque' }
		14 { 'blend' }
		else { return }
	}
	check_phases(name)
	s.commands.spawn(render.Screenshot{ path: capture_path(name) })
}

// Inspect the preceding completed frame after several stable frames. This
// proves the 2D phase selection and removal from the retained opaque bin.
fn check_phases(name string) {
	ctx := render.context()
	assert ctx.views.len == 1
	assert ctx.views[0].core == .core_2d
	key := render.ViewKey(ctx.views[0].entity.to_bits())
	state := pbr.mesh_material_state()
	assert state.instances.len == 0
	assert state.instances_2d.len == 1
	phases := render.render_phases()
	opaque := phases.binned_phase(state.opaque_2d_id).get(key) or { panic('no opaque 2D phase') }
	mask := phases.binned_phase(state.mask_2d_id).get(key) or { panic('no mask 2D phase') }
	transparent := phases.sorted_phase(state.transparent_2d_id).get(key) or {
		panic('no transparent 2D phase')
	}
	assert opaque.entity_count() == if name == 'opaque' { 1 } else { 0 }
	assert mask.entity_count() == 0
	assert transparent.len() == if name == 'blend' { 1 } else { 0 }
	assert phases.binned_phase(state.opaque_id).get(key) == none
	assert phases.sorted_phase(state.transparent_id).get(key) == none
}

fn check_capture(name string, expected_linear [3]f32) {
	bytes := os.read_bytes(capture_path(name)) or { panic('missing ${name} capture: ${err}') }
	img := image.decode(bytes, .png, false) or { panic(err) }
	assert img.width >= 32 && img.height >= 32
	expected := color.linear_rgb(expected_linear[0], expected_linear[1], expected_linear[2]).to_srgba()
	rgb := [int(expected.red * 255 + 0.5), int(expected.green * 255 + 0.5),
		int(expected.blue * 255 + 0.5)]
	for background in [false, true] {
		x := if background { int(img.width) / 10 } else { int(img.width) / 2 }
		y := int(img.height) / 2
		for dy in -2 .. 3 {
			for dx in -2 .. 3 {
				offset := ((y + dy) * int(img.width) + x + dx) * 4
				for channel in 0 .. 3 {
					want := if background { 0 } else { rgb[channel] }
					actual := int(img.data[offset + channel])
					delta := actual - want
					assert delta >= -4 && delta <= 4, '${name} background=${background}: channel ${channel} got ${actual}, expected ${want} ±4'
				}
			}
		}
	}
}
