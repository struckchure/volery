// Bounded I3 acceptance probe: one real mesh changes material phase without
// replacing its entity or asset. PNG center patches are checked against a CPU
// linear-color/alpha reference, not against a self-approved screenshot.
import os
import volery
import volery.app
import volery.asset
import volery.camera
import volery.color
import volery.ecs
import volery.image
import volery.input
import volery.mesh
import volery.pbr
import volery.render
import volery.sdl
import volery.shape
import volery.transform
import volery.window

const capture_dir = 'build/standard-material'

struct Probe {
mut:
	material ?asset.Handle[pbr.StandardMaterial]
}

fn main() {
	if os.getenv('VOLERY_INTERACTIVE') == '1' {
		panic('standard_material is a bounded acceptance probe; unset VOLERY_INTERACTIVE')
	}
	os.mkdir_all(capture_dir) or { panic(err) }
	// A missing capture must fail, not accidentally reuse a previous run.
	for name in ['opaque', 'mask', 'blend'] {
		os.rm(capture_path(name)) or {}
	}
	trace('building plugins')
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:        'I3 StandardMaterial unlit acceptance'
				resolution:   window.WindowResolution.new(320, 240)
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
	a.insert_resource(Probe{})
	// ScriptedInput deliberately disables native surfaces. Keep the real
	// runner and bound its lifetime with an ordinary AppExit message.
	a.add_plugins(pbr.PbrPlugin{})
		.add_plugins(sdl.SdlPlugin{})
		.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(CapturePhases{}))
	trace('entering native runner')
	a.run()
	trace('native runner returned')
	// Screenshot owns readback and submission; CPU verification runs only
	// after the bounded runner returns, never inside an active render pass.
	check_capture('opaque', [f32(0.2), 0.6, 0.9]!)
	check_capture('mask', [f32(0), 0, 0]!)
	check_capture('blend', [f32(0.05), 0.15, 0.225]!)
	println('STANDARD_MATERIAL_I3_PASS: opaque -> mask -> blend, CPU RGB reference')
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

fn trace(stage string) {
	if os.getenv('VOLERY_PROBE_TRACE') == '1' {
		eprintln('STANDARD_MATERIAL_STAGE: ${stage}')
	}
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	probe     ecs.ResMut[Probe]
}

fn (mut s Setup) run() ! {
	trace('startup')
	cube := s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{}))
	mat := s.materials.get_mut().add(pbr.StandardMaterial{
		base_color:   color.linear_rgba(0.2, 0.6, 0.9, 0.25)
		alpha_cutoff: 0.5
		unlit:        true
	})
	s.probe.get_mut().material = mat
	s.commands.spawn(mesh.Mesh3d{cube}).insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{mat})
	cam := s.commands.spawn(camera.Camera3d{})
	cam.insert(transform.from_xyz(0, 0, 5))
	cam.insert(camera.Projection.from_orthographic(camera.OrthographicProjection{
		scaling_mode: camera.ScalingMode{
			kind: .fixed
			a:    4
			b:    3
		}
	}))
	cam.insert(camera.Camera{
		clear_color: camera.clear_custom(color.linear_rgb(0, 0, 0))
	})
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
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
}

fn (mut s CapturePhases) run() ! {
	frame := s.frames.get().count
	trace('update ${frame}')
	if frame >= 28 {
		s.exit.write(app.AppExit.success())
		return
	}
	// Wait several frames after each asset mutation so canonical extraction,
	// preparation and the stale-bin sweep all participate.
	if frame == 10 || frame == 18 {
		h := s.probe.get().material or { return error('probe material missing') }
		mut m := s.materials.get_mut().get_mut(h.id) or {
			return error('probe asset missing')
		}
		m.alpha_mode = if frame == 10 { .mask } else { .blend }
	}
	name := match frame {
		6 { 'opaque' }
		14 { 'mask' }
		22 { 'blend' }
		else { return }
	}
	check_phases(name)
	s.commands.spawn(render.Screenshot{
		path: capture_path(name)
	})
}

// These counts describe the preceding completed render frame. At capture
// points the material has been stable for four frames, so they prove actual
// queueing and removal from the previous retained phase, not just alpha pixels.
fn check_phases(name string) {
	ctx := render.context()
	assert ctx.views.len == 1, 'probe must extract exactly one native camera'
	key := render.ViewKey(ctx.views[0].entity.to_bits())
	state := pbr.mesh_material_state()
	phases := render.render_phases()
	opaque := phases.binned_phase(state.opaque_id).get(key) or {
		panic('probe has no opaque phase')
	}
	mask := phases.binned_phase(state.mask_id).get(key) or {
		panic('probe has no mask phase')
	}
	transparent := phases.sorted_phase(state.transparent_id).get(key) or {
		panic('probe has no transparent phase')
	}
	assert opaque.entity_count() == if name == 'opaque' { 1 } else { 0 }
	assert mask.entity_count() == if name == 'mask' { 1 } else { 0 }
	assert transparent.len() == if name == 'blend' { 1 } else { 0 }
}

fn check_capture(name string, expected_linear [3]f32) {
	bytes := os.read_bytes(capture_path(name)) or { panic('missing ${name} capture: ${err}') }
	img := image.decode(bytes, .png, false) or { panic(err) }
	assert img.width >= 32 && img.height >= 32
	expected := color.linear_rgb(expected_linear[0], expected_linear[1], expected_linear[2]).to_srgba()
	rgb := [int(expected.red * 255 + 0.5), int(expected.green * 255 + 0.5),
		int(expected.blue * 255 + 0.5)]
	// Sample only interiors: no MSAA edge coverage, face boundaries or
	// coordinate-origin assumptions (both patches are vertically symmetric).
	check_patch(&img, int(img.width) / 2, int(img.height) / 2, rgb, name)
	check_patch(&img, int(img.width) / 10, int(img.height) / 2, [0, 0, 0], '${name} background')
}

fn check_patch(img &image.Image, x int, y int, rgb []int, label string) {
	for dy in -2 .. 3 {
		for dx in -2 .. 3 {
			offset := ((y + dy) * int(img.width) + x + dx) * 4
			for channel in 0 .. 3 {
				actual := int(img.data[offset + channel])
				delta := actual - rgb[channel]
				assert delta >= -4 && delta <= 4, '${label} (${x + dx},${y + dy}) channel ${channel}: got ${actual}, expected ${rgb[channel]} ±4'
			}
		}
	}
}
