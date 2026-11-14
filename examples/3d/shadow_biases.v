// Bounded native canonical occluder/receiver readback. Build engine shaders first.
// VOLERY_SHADOW_KIND=0|1|2 selects directional/point/spot.
// VOLERY_SHADOW_FILTER=0|1 selects hardware2x2/Gaussian PCF.
// VOLERY_SHADOW_CASCADES=1..4 checks directional cascade transitions.
// VOLERY_SHADOW_CONTROL=no_caster|no_receiver|mask checks participation rules.
import math as stdmath
import os
import strconv
import volery
import volery.app
import volery.asset
import volery.camera
import volery.color
import volery.ecs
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

fn shadow_quad(half f32, z f32, x f32) mesh.Mesh {
	mut m := mesh.Mesh{}
	m.insert_attribute(mesh.attribute_position, mesh.float32x3([
		[x - half, -half, z]!,
		[x + half, -half, z]!,
		[x + half, half, z]!,
		[x - half, -half, z]!,
		[x + half, half, z]!,
		[x - half, half, z]!,
	]))
	m.insert_attribute(mesh.attribute_normal, mesh.float32x3([][3]f32{len: 6, init: [
		f32(0),
		0,
		1,
	]!}))
	m.insert_attribute(mesh.attribute_uv_0, mesh.float32x2([
		[f32(0), 0]!,
		[f32(1), 0]!,
		[f32(1), 1]!,
		[f32(0), 0]!,
		[f32(1), 1]!,
		[f32(0), 1]!,
	]))
	return m
}

struct CaptureShadows {
	path string
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s CaptureShadows) run() {
	if s.frames.get().count == 8 {
		s.commands.spawn(render.Screenshot{ path: s.path })
	}
	if s.frames.get().count >= 28 {
		s.exit.write(app.AppExit.success())
	}
}

fn main() {
	run_shadows() or {
		eprintln(err)
		exit(1)
	}
}

fn run_shadows() ! {
	kind := strconv.atoi(os.getenv('VOLERY_SHADOW_KIND')) or { 0 }
	filter := strconv.atoi(os.getenv('VOLERY_SHADOW_FILTER')) or { 1 }
	cascades := strconv.atoi(os.getenv('VOLERY_SHADOW_CASCADES')) or { 1 }
	control := os.getenv('VOLERY_SHADOW_CONTROL')
	if kind !in [0, 1, 2] || filter !in [0, 1] || cascades < 1 || cascades > 4
		|| control !in ['', 'no_caster', 'no_receiver', 'mask'] {
		return error('invalid shadow kind/filter/cascades/control')
	}
	output := if os.args.len > 1 { os.args[1] } else { 'build/shadow-biases.png' }
	os.mkdir_all(os.dir(output))!
	if os.exists(output) { os.rm(output)! }
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:        'Canonical shadow biases readback'
				resolution:   window.WindowResolution.new(256, 256)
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
	if !a.is_plugin_added[pbr.ShadowPlugin]() { a.add_plugins(pbr.ShadowPlugin{}) }
	mut world := a.world_mut()
	mut meshes := asset.Assets[mesh.Mesh]{ store: world.resource[asset.Assets[mesh.Mesh]]().store }
	mut materials := asset.Assets[pbr.StandardMaterial]{ store: world.resource[asset.Assets[pbr.StandardMaterial]]().store }
	mut images := asset.Assets[image.Image]{ store: world.resource[asset.Assets[image.Image]]().store }
	receiver_mesh := meshes.add(shadow_quad(1.8, -4, 0))
	occluder_mesh := meshes.add(shadow_quad(0.35, -2, -0.6))
	receiver_material := materials.add(pbr.StandardMaterial{ perceptual_roughness: 1 })
	mask := images.add(image.Image.new_fill(1, 1, [u8(255), 255, 255, 0], .rgba8_unorm))
	occluder_material := materials.add(pbr.StandardMaterial{
		perceptual_roughness: 1
		alpha_mode:           if control == 'mask' { .mask } else { .opaque }
		base_color_texture:   if control == 'mask' {
			?pbr.MaterialTexture(pbr.MaterialTexture{ handle: mask })
		} else {
			none
		}
	})
	receiver := world.spawn(mesh.Mesh3d{receiver_mesh})
	world.insert(receiver, pbr.MeshMaterial3d[pbr.StandardMaterial]{receiver_material})!
	world.insert(receiver, light.NotShadowCaster{})!
	if control == 'no_receiver' { world.insert(receiver, light.NotShadowReceiver{})! }
	occluder := world.spawn(mesh.Mesh3d{occluder_mesh})
	world.insert(occluder, pbr.MeshMaterial3d[pbr.StandardMaterial]{occluder_material})!
	if control == 'no_caster' { world.insert(occluder, light.NotShadowCaster{})! }
	direction := math.Vec3{0.5, 0, -1}.normalize()
	pose := transform.from_xyz(-2, 0, 0).looking_to(direction, math.Vec3{0, 1, 0})
	if kind == 0 {
		entity := world.spawn(light.DirectionalLight{
			illuminance:         1000
			shadow_maps_enabled: true
			shadow_depth_bias:   0.02
			shadow_normal_bias:  1.8
		})
		world.insert(entity, pose)!
		world.insert(entity, light.CascadeShadowConfig{
			num_cascades:            cascades
			maximum_distance:        10
			first_cascade_far_bound: 2.5
		})!
	} else if kind == 1 {
		entity := world.spawn(light.PointLight{
			intensity:           f32(4000 * stdmath.pi)
			range:               100
			shadow_maps_enabled: true
			shadow_depth_bias:   0.02
			shadow_normal_bias:  1.8
		})
		world.insert(entity, pose)!
	} else {
		entity := world.spawn(light.SpotLight{
			intensity:           f32(4000 * stdmath.pi)
			range:               100
			shadow_maps_enabled: true
			shadow_depth_bias:   0.02
			shadow_normal_bias:  1.8
		})
		world.insert(entity, pose)!
	}
	cam := world.spawn(camera.Camera3d{})
	world.insert(cam, transform.Transform{})!
	world.insert(cam, camera.Projection.from_orthographic(camera.OrthographicProjection{
		near:         0.1
		far:          10
		scaling_mode: camera.ScalingMode{ kind: .fixed_vertical, a: 4 }
	}))!
	world.insert(cam, camera.Camera{ clear_color: camera.clear_custom(color.linear_rgb(0, 0, 0)) })!
	world.insert(cam, camera.Exposure{ ev100: 9.7 })!
	world.insert(cam, light.AmbientLight{ brightness: 0.01 })!
	world.insert(cam, if filter == 0 {
		light.ShadowFilteringMethod.hardware2x2
	} else {
		light.ShadowFilteringMethod.gaussian
	})!
	world.insert(cam, render.Tonemapping.none)!
	world.insert(cam, render.Msaa.off)!
	a.add_systems(app.update, ecs.system(CaptureShadows{ path: output }))
	a.run()
	bytes := os.read_bytes(output)!
	captured := image.decode(bytes, .png, false)!
	// The projected shadow lies right of the visible occluder. Preserve the old
	// numerical lit-vs-occluded/control acceptance, not self-approved references.
	x_shadow := if kind in [1, 2] { f32(0.70) } else { f32(0.60) }
	x_lit := if kind in [1, 2] { f32(0.10) } else { f32(0.86) }
	dark := captured.pixel_rgba8(u32(f32(captured.width) * x_shadow), captured.height / 2)
	lit := captured.pixel_rgba8(u32(f32(captured.width) * x_lit), captured.height / 2)
	if lit[0] < 10 {
		return error('shadow control requires a genuinely illuminated receiver: ${lit}')
	}
	if control in ['no_caster', 'no_receiver', 'mask'] {
		if int(lit[0]) - int(dark[0]) > 20 {
			return error('shadow exclusion failed: ${dark}, ${lit}')
		}
	} else if int(lit[0]) - int(dark[0]) < 20 {
		return error('shadow readback failed: occluded=${dark}, illuminated=${lit}')
	}
	println('SHADOW_CANONICAL_PASS kind=${kind} filter=${filter} cascades=${cascades} control=${control}: occluded=${dark}, illuminated=${lit}')
}
