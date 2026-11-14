// Bounded canonical HDR/post-tone QA. Default: all ten modes, MSAA off and 4.
//   VOLERY_BLOOM=1 enables the positive-brightening comparison.
//   VOLERY_FXAA=1 enables the measured intermediate-edge comparison.
//   VOLERY_PROBE_MSAA=off|4 restricts the default two-configuration run.
//   VOLERY_PROBE_NO_VSYNC=1 explicitly opts into immediate presentation.
// Requires generated canonical shader variants and a normal native SDL display.
import os
import volery
import volery.anti_alias
import volery.app
import volery.asset
import volery.camera
import volery.color
import volery.dev_tools.tone_probe
import volery.ecs
import volery.image
import volery.input
import volery.light
import volery.math
import volery.mesh
import volery.pbr
import volery.post_process
import volery.render
import volery.sdl
import volery.shape
import volery.transform
import volery.window

const period = u32(32)
const base_ev = f32(9.7)
const capture_dir = 'build/tonemapping'

struct Probe {
	msaa  render.Msaa
	bloom bool
	fxaa  bool
mut:
	camera ecs.Entity
}

fn main() {
	run_probe() or {
		eprintln(err)
		exit(1)
	}
}

fn run_probe() ! {
	if os.getenv('VOLERY_INTERACTIVE') == '1' {
		return error('tonemapping is a bounded native acceptance probe; unset VOLERY_INTERACTIVE')
	}
	os.mkdir_all(capture_dir)!
	samples := match os.getenv('VOLERY_PROBE_MSAA') {
		'' { [render.Msaa.off, .sample4] }
		'off', '1' { [render.Msaa.off] }
		'4' { [render.Msaa.sample4] }
		else { return error('VOLERY_PROBE_MSAA must be off or 4') }
	}
	for msaa in samples {
		probe := Probe{
			msaa:  msaa
			bloom: os.getenv('VOLERY_BLOOM') == '1'
			fxaa:  os.getenv('VOLERY_FXAA') == '1'
		}
		// Delete only this run's known output paths. A missing write cannot
		// accidentally reuse a PNG from an earlier successful invocation.
		for method in tone_probe.methods() {
			for stage in ['base', 'graded', 'exposure', 'bloom', 'fxaa'] {
				path := capture_path(msaa, method, stage)
				if os.exists(path) {
					os.rm(path)!
				}
			}
		}
		mut a := app.App.new()
		// PbrPlugin installs the canonical bloom/FXAA hooks once.
		result := a.add_plugins(volery.DefaultPlugins{})
			.add_plugins(window.WindowPlugin{
				primary_window: window.Window{
					title:        'Canonical HDR post-tone QA'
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
			.add_plugins(pbr.PbrPlugin{})
			.add_plugins(sdl.SdlPlugin{})
			.insert_resource(probe)
			.add_systems(app.startup, ecs.system(Setup{}))
			.add_systems(app.update, ecs.system(Capture{}))
			.run()
		if result.is_error() {
			return error('tonemapping: native app exited with error')
		}
		check_captures(probe)!
		println('TONEMAPPING_PASS: all 10 canonical modes, ${msaa}, camera exposure once, grading EV, bloom=${probe.bloom}, FXAA=${probe.fxaa}')
	}
}

fn capture_path(msaa render.Msaa, method render.Tonemapping, stage string) string {
	return os.join_path(capture_dir, '${msaa}-${method}-${stage}.png')
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	probe     ecs.ResMut[Probe]
}

fn (mut s Setup) run() ! {
	quad := s.meshes.get_mut().add(mesh.rectangle(shape.Rectangle{ half_size: math.Vec2{1.1, 0.7} }))
	r := tone_probe.radiance
	// Physical emissive-only radiance: no lights, no environment, ambient zero.
	// Alpha 1 is emission's exposure weight, not the patch's opacity.
	m := s.materials.get_mut().add(pbr.StandardMaterial{
		base_color: color.linear_rgb(0, 0, 0)
		emissive:   color.LinearRgba{r[0], r[1], r[2], 1}
		unlit:      false
	})
	s.commands.spawn(mesh.Mesh3d{quad})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{m})
		.insert(transform.Transform{ rotation: math.quat_from_rotation_z(0.29) })
	cam := s.commands.spawn(camera.Camera3d{})
	cam.insert(transform.from_xyz(0, 0, 5))
	cam.insert(camera.Projection.from_orthographic(camera.OrthographicProjection{
		scaling_mode: camera.ScalingMode{ kind: .fixed, a: 4, b: 3 }
	}))
	cam.insert(camera.Camera{ clear_color: camera.clear_custom(color.linear_rgb(0, 0, 0)) })
	s.probe.get_mut().camera = cam.id()
	cam.insert(light.AmbientLight{ brightness: 0 })
	cam.insert(camera.Exposure{ ev100: base_ev })
	cam.insert(render.Hdr{})
	cam.insert(s.probe.get().msaa)
	cam.insert(render.DebandDither.disabled)
	// No Tonemapping component: the first case must exercise default Tony.
	cam.insert(render.ColorGrading{})
	cam.insert(post_process.Bloom{})
	cam.insert(anti_alias.Fxaa{})
}

struct Capture {
mut:
	world ecs.WorldAccess
}

fn (mut s Capture) run() ! {
	mut w := s.world.get_mut()
	frames := w.get_resource[app.FrameCount]() or { return error('frame counter missing') }
	frame := frames.count
	methods := tone_probe.methods()
	index := int(frame / period)
	if index >= methods.len {
		w.write_message(app.AppExit.success())
		return
	}
	probe_ptr := w.get_resource[Probe]() or { return error('probe state missing') }
	probe := *probe_ptr
	cam := probe.camera
	method := methods[index]
	tick := frame % period
	if tick == 0 {
		if index > 0 {
			w.insert(cam, method)!
		}
		w.insert(cam, render.ColorGrading{})!
		w.insert(cam, camera.Exposure{ ev100: base_ev })!
		w.insert(cam, post_process.Bloom{})!
		w.insert(cam, anti_alias.Fxaa{})!
	}
	if tick == 7 {
		w.insert(cam, render.ColorGrading.with_identical_sections(render.ColorGradingGlobal{ exposure: tone_probe.grading_ev }, render.ColorGradingSection{}))!
	}
	if tick == 14 {
		w.insert(cam, camera.Exposure{ ev100: base_ev + 1 })!
	}
	if tick == 21 {
		w.insert(cam, post_process.Bloom{ enabled: probe.bloom, threshold: 0.02, intensity: 0.8 })!
	}
	if tick == 27 {
		w.insert(cam, post_process.Bloom{})!
		w.insert(cam, render.ColorGrading{})!
		w.insert(cam, camera.Exposure{ ev100: base_ev })!
		w.insert(cam, anti_alias.Fxaa{ enabled: probe.fxaa })!
	}
	stage := match tick {
		5 { 'base' }
		12 { 'graded' }
		19 { 'exposure' }
		25 {
			if probe.bloom { 'bloom' } else { '' }
		}
		30 {
			if probe.fxaa { 'fxaa' } else { '' }
		}
		else { '' }
	}
	if stage != '' {
		// Inspect the preceding stable extracted frame. Physical HDR must
		// bypass in-material tonemapping and use the canonical post-tone pass.
		ctx := render.context()
		assert ctx.views.len == 1
		assert ctx.views[0].hdr && ctx.views[0].format.hdr
		assert ctx.views[0].tonemapping == method
		assert ctx.views[0].msaa == probe.msaa.samples()
		ev := if stage in ['exposure', 'bloom'] { base_ev + 1 } else { base_ev }
		assert ctx.views[0].exposure == camera.Exposure{ ev100: ev }.exposure()
		grading := if stage in ['graded', 'exposure', 'bloom'] {
			tone_probe.grading_ev
		} else {
			f32(0)
		}
		assert ctx.views[0].grading.global.exposure == grading
		w.spawn(render.Screenshot{ path: capture_path(probe.msaa, method, stage) })
	}
}

fn check_captures(probe Probe) ! {
	base_exposure := camera.Exposure{ ev100: base_ev }.exposure()
	lower_exposure := camera.Exposure{ ev100: base_ev + 1 }.exposure()
	for method in tone_probe.methods() {
		base := tone_probe.read_capture(capture_path(probe.msaa, method, 'base'))!
		graded := tone_probe.read_capture(capture_path(probe.msaa, method, 'graded'))!
		exposed := tone_probe.read_capture(capture_path(probe.msaa, method, 'exposure'))!
		tone_probe.accept_patch(&base, tone_probe.expected_codes(method, base_exposure, 0)!,
			'${probe.msaa}/${method}/base')!
		tone_probe.accept_patch(&graded, tone_probe.expected_codes(method, base_exposure, tone_probe.grading_ev)!,
			'${probe.msaa}/${method}/graded')!
		tone_probe.accept_patch(&exposed, tone_probe.expected_codes(method, lower_exposure, tone_probe.grading_ev)!,
			'${probe.msaa}/${method}/exposure')!
		if probe.bloom {
			bloom := tone_probe.read_capture(capture_path(probe.msaa, method, 'bloom'))!
			tone_probe.accept_bloom(&exposed, &bloom, '${probe.msaa}/${method}')!
		}
		if probe.fxaa {
			filtered := tone_probe.read_capture(capture_path(probe.msaa, method, 'fxaa'))!
			tone_probe.accept_patch(&filtered, tone_probe.expected_codes(method, base_exposure, 0)!,
				'${probe.msaa}/${method}/fxaa interior')!
			tone_probe.accept_fxaa(&base, &filtered, '${probe.msaa}/${method}')!
		}
	}
}
