// Bounded canonical skybox/environment + opt-in prepass numeric acceptance.
// VOLERY_SKYBOX_FOG=1 enables fog.
// VOLERY_PREPASS=both|depth|normal|none (default both).
// VOLERY_PREPASS_DEBUG=normal|depth captures RAW diagnostic bytes, NOT the
// post-tonemapped window. Readback occurs only after canonical frame commit.
// VOLERY_ENV_LATE=1 installs mesh geometry hooks before the environment plugin.
// VOLERY_SKYBOX_BLEND=1 checks linear alpha compositing of unlit red over sky.
import math as stdmath
import os
import volery
import volery.app
import volery.asset
import volery.camera
import volery.color
import volery.ecs
import volery.environment
import volery.environment_render
import volery.image
import volery.input
import volery.light
import volery.math
import volery.mesh
import volery.pbr
import volery.render
import volery.sdl
import volery.transform
import volery.window

struct CaptureEnvironment {
	path string
	raw  bool
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s CaptureEnvironment) run() {
	if s.frames.get().count == 8 && !s.raw {
		s.commands.spawn(render.Screenshot{ path: s.path })
	}
	if s.frames.get().count >= 28 {
		s.exit.write(app.AppExit.success())
	}
}

@[heap]
struct RawPrepassCapture {
	path string
mut:
	sent bool
}

fn environment_quad() mesh.Mesh {
	mut quad := mesh.Mesh{}
	quad.insert_attribute(mesh.attribute_position, mesh.float32x3([
		[f32(-0.7), -0.7, 0]!,
		[f32(0.7), -0.7, 0]!,
		[f32(0.7), 0.7, 0]!,
		[f32(-0.7), -0.7, 0]!,
		[f32(0.7), 0.7, 0]!,
		[f32(-0.7), 0.7, 0]!,
	]))
	quad.insert_attribute(mesh.attribute_normal, mesh.float32x3([][3]f32{len: 6, init: [
		f32(0),
		0,
		1,
	]!}))
	return quad
}

fn main() {
	run_environment() or {
		eprintln(err)
		exit(1)
	}
}

fn run_environment() ! {
	prepass := os.getenv_opt('VOLERY_PREPASS') or { 'both' }
	debug := os.getenv('VOLERY_PREPASS_DEBUG')
	late := os.getenv('VOLERY_ENV_LATE') == '1'
	blend := os.getenv('VOLERY_SKYBOX_BLEND') == '1'
	fog := os.getenv('VOLERY_SKYBOX_FOG') == '1'
	if prepass !in ['both', 'depth', 'normal', 'none'] || debug !in ['', 'normal', 'depth'] {
		return error('invalid VOLERY_PREPASS or VOLERY_PREPASS_DEBUG')
	}
	if blend && (debug != '' || fog) {
		return error('skybox blend probe is separate from raw prepass and fog probes')
	}
	if (debug == 'normal' && prepass !in ['both', 'normal'])
		|| (debug == 'depth' && prepass !in ['both', 'depth']) {
		return error('diagnostic requires the selected prepass to be explicitly enabled')
	}
	output := if os.args.len > 1 { os.args[1] } else { 'build/skybox.png' }
	os.mkdir_all(os.dir(output))!
	if os.exists(output) { os.rm(output)! }
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:        'Canonical environment, skybox and prepasses'
				resolution:   window.WindowResolution.new(192, 192)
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
		.add_plugins(sdl.SdlPlugin{})
	// PbrPlugin must reuse this registration in the late-order case, not replace
	// its state or register a second mesh geometry hook.
	if late { a.add_plugins(pbr.MeshMaterialPlugin{}) }
	early_mesh_state := if late { voidptr(pbr.mesh_material_state()) } else { unsafe { nil } }
	if !a.is_plugin_added[environment_render.EnvironmentPlugin]() {
		a.add_plugins(environment_render.EnvironmentPlugin{})
	}
	a.add_plugins(pbr.PbrPlugin{})
	if late && voidptr(pbr.mesh_material_state()) != early_mesh_state {
		return error('PbrPlugin replaced the preinstalled canonical mesh material owner')
	}
	if !a.is_plugin_added[pbr.PrepassPlugin]() { a.add_plugins(pbr.PrepassPlugin{}) }
	mut world := a.world_mut()
	mut maps := asset.Assets[environment.EnvironmentMap]{ store: world.resource[asset.Assets[environment.EnvironmentMap]]().store }
	mut meshes := asset.Assets[mesh.Mesh]{ store: world.resource[asset.Assets[mesh.Mesh]]().store }
	mut materials := asset.Assets[pbr.StandardMaterial]{ store: world.resource[asset.Assets[pbr.StandardMaterial]]().store }
	map_handle := maps.add(environment.EnvironmentMap.solid([f32(0.1), 0.4, 0.8, 1]!))
	mesh_handle := meshes.add(environment_quad())
	material_handle := materials.add(if blend {
		pbr.StandardMaterial{
			base_color: color.linear_rgba(1, 0, 0, 0.5)
			alpha_mode: .blend
			unlit:      true
		}
	} else {
		pbr.StandardMaterial{}
	})
	object := world.spawn(mesh.Mesh3d{mesh_handle})
	world.insert(object, pbr.MeshMaterial3d[pbr.StandardMaterial]{material_handle})!
	cam := world.spawn(camera.Camera3d{})
	world.insert(cam, transform.from_xyz(0, 0, 4))!
	world.insert(cam, camera.Projection.from_perspective(camera.PerspectiveProjection{
		near: 0.1
		far:  20
	}))!
	world.insert(cam, camera.Exposure{ ev100: 0 })!
	world.insert(cam, light.AmbientLight{ brightness: 0 })!
	world.insert(cam, environment.EnvironmentMapLight{ environment_map: map_handle })!
	world.insert(cam, environment.Skybox{ image: map_handle })!
	world.insert(cam, render.Tonemapping.none)!
	world.insert(cam, render.Msaa.off)!
	if prepass in ['both', 'depth'] { world.insert(cam, environment.DepthPrepass{})! }
	if prepass in ['both', 'normal'] { world.insert(cam, environment.NormalPrepass{})! }
	if debug == 'depth' {
		// Far-left / center / near-right strips at actual view depths 8,4,2.
		for position in [math.Vec3{-2, 0, -4}, math.Vec3{1, 0, 2}] {
			strip := world.spawn(mesh.Mesh3d{mesh_handle})
			world.insert(strip, pbr.MeshMaterial3d[pbr.StandardMaterial]{material_handle})!
			world.insert(strip, transform.from_xyz(position.x, position.y, position.z))!
		}
	}
	if fog {
		world.insert(cam, environment.DistanceFog{ color: color.srgb(1, 0, 0), start: 0, end: 8 })!
	}
	raw := &RawPrepassCapture{ path: output }
	if debug != '' {
		pbr.request_prepass_debug(cam, debug == 'normal')!
		mut ctx := render.context()
		ctx.add_view_hook(fn [raw, cam] (view &render.ExtractedView, mut ctx render.RenderContext) {
			mut capture := unsafe { raw }
			if capture.sent || view.entity != cam || ctx.globals.frame_count < 8 { return }
			texture := pbr.prepass_debug_texture(render.ViewKey(view.entity.to_bits())) or { return }
			// Enqueue only. This active-pass hook must not read, begin a pass,
			// encode/tonemap, or commit. view_target reads after its ONE commit.
			ctx.request_texture_screenshot(texture, capture.path) or { panic(err) }
			capture.sent = true
		})
	}
	a.add_systems(app.update, ecs.system(CaptureEnvironment{ path: output, raw: debug != '' }))
	a.run()
	if debug != '' && !raw.sent { return error('raw prepass capture was never enqueued') }
	captured := image.decode(os.read_bytes(output)!, .png, false)!
	background := captured.pixel_rgba8(captured.width / 24, captured.height / 24)
	center := captured.pixel_rgba8(captured.width / 2, captured.height / 2)
	if debug != '' {
		if background[0] != 0 || background[1] != 0 || background[2] != 0 {
			return error('prepass background must be zero: ${background}')
		}
		if debug == 'normal' {
			for channel, expected in [128, 128, 255] {
				if stdmath.abs(int(center[channel]) - expected) > 1 {
					return error('GPU world normal != (0,0,1): ${center}')
				}
			}
		} else {
			far := captured.pixel_rgba8(captured.width / 5, captured.height / 2)
			near := captured.pixel_rgba8(captured.width * 9 / 10, captured.height / 2)
			for i, pixel in [far, center, near] {
				depth := [f32(8), 4, 2][i]
				clip := camera.PerspectiveProjection{ near: 0.1 }.get_clip_from_view().mul_vec4(math.Vec4{0, 0, -depth, 1})
				expected := int(clip.z / clip.w * 255 + 0.5)
				if stdmath.abs(int(pixel[0]) - expected) > 1 || pixel[0] != pixel[1] || pixel[1] != pixel[2] {
					return error('GPU copied depth at distance ${depth}: ${pixel}, CPU clip expected ${expected}')
				}
			}
			if !(far[0] < center[0] && center[0] < near[0]) {
				return error('reverse depth copy is not monotonic: ${far}, ${center}, ${near}')
			}
		}
	} else {
		if background[2] <= background[1] || background[1] <= background[0] || background[2] < 80 {
			return error('GPU skybox did not produce authored blue environment: ${background}')
		}
		if blend {
			check_skybox_blend(center, background)!
		} else if fog {
			if center[0] <= center[2] {
				return error('GPU distance fog did not redden the surface: ${center}')
			}
		} else if center[2] <= center[0] || center[2] < 40 {
			return error('GPU environment did not light the surface: ${center}')
		}
	}
	println('ENVIRONMENT_CANONICAL_PASS: ${captured.width}x${captured.height}, sky=${background}, surface=${center}, fog=${fog}, debug=${debug}, blend=${blend}, late=${late}')
}

fn check_skybox_blend(center [4]u8, background [4]u8) ! {
	// StandardMaterial unlit RGB is exposure-independent. Skybox radiance is
	// exposed before alpha blending in the canonical scene-linear color target.
	exposure := camera.Exposure{ ev100: 0 }.exposure()
	sky := math.Vec3{0.1, 0.4, 0.8}.mul_scalar(exposure)
	over := math.Vec3{1, 0, 0}.mul_scalar(0.5) + sky.mul_scalar(0.5)
	for i, linear in [sky, over] {
		srgb := color.linear_rgb(linear.x, linear.y, linear.z).to_srgba()
		expected := [int(srgb.red * 255 + 0.5), int(srgb.green * 255 + 0.5),
			int(srgb.blue * 255 + 0.5)]
		pixel := if i == 0 { background } else { center }
		for channel in 0 .. 3 {
			if stdmath.abs(int(pixel[channel]) - expected[channel]) > 4 {
				return error('linear skybox blend probe ${i} channel ${channel}: GPU ${pixel}, CPU sRGB ${expected}')
			}
		}
	}
	if int(center[0]) - int(background[0]) < 20 {
		return error('skybox overwrote transparent red geometry: center=${center}, sky=${background}')
	}
}
