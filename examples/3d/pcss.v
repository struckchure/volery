// pcss (Bevy's `examples/3d/pcss.rs`): percentage-closer soft shadows from a
// directional, a point and a spot light with Bevy's light, bias and size
// constants. Bevy switches the light type and soft shadows with buttons;
// this port steps through the six combinations itself, captures each, and
// checks that soft shadows change every light's shadow without losing it,
// and widen the directional light's penumbrae. (By Bevy's formula the point
// and spot lights' penumbrae stay narrow here: see `check`.) Simplified from Bevy: a stand-in
// tree (a trunk and five fronds) instead of the palm tree glTF, a plain
// clear colour instead of the KTX2 skybox, no TAA (the non-temporal filter),
// and no buttons.
import math as stdmath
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

const capture_dir = 'build/pcss'

// The size of the light, which affects the size of the penumbras.
const light_radius = f32(10)
// The intensity of the point and spot lights.
const point_light_intensity = f32(1_000_000_000)
// The range in meters of the point and spot lights.
const point_light_range = f32(110)
// The depth bias for directional and spot lights.
const directional_shadow_depth_bias = f32(0.20)
// The depth bias for point lights.
const point_shadow_depth_bias = f32(0.35)
// The near Z value for the point and spot shadow maps, in meters.
const shadow_map_near_z = f32(50)

const stages = ['directional_soft', 'directional_hard', 'point_soft', 'point_hard', 'spot_soft',
	'spot_hard']!

struct Probe {
mut:
	light ?ecs.Entity
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in stages {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'Percentage Closer Soft Shadows'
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
		.insert_resource(light.GlobalAmbientLight{ brightness: 400 })
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Cycle{}))
	if a.run().is_error() {
		eprintln('pcss exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check() or {
		eprintln('pcss: ${err}')
		exit(1)
	}
	println('PCSS_PASS: soft shadows for directional, point and spot lights')
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

// The light's transform in Bevy's example.
fn light_transform() transform.Transform {
	return transform.Transform{
		translation: math.Vec3{57.693, 34.334, -6.422}
		rotation:    math.quat_from_xyzw(0.6539259, -0.34646285, 0.36505926, -0.5648683)
	}
}

// spawn_light spawns the light of a stage (Bevy's `create_*_light`).
fn spawn_light(mut commands ecs.Commands, stage int) ecs.Entity {
	soft := stage % 2 == 0
	mut e := match stage / 2 {
		0 {
			commands.spawn(light.DirectionalLight{
				shadow_maps_enabled: true
				soft_shadow_size:    if soft { ?f32(light_radius) } else { none }
				shadow_depth_bias:   directional_shadow_depth_bias
			})
		}
		1 {
			commands.spawn(light.PointLight{
				intensity:            point_light_intensity
				range:                point_light_range
				shadow_maps_enabled:  true
				radius:               light_radius
				soft_shadows_enabled: soft
				shadow_depth_bias:    point_shadow_depth_bias
				shadow_map_near_z:    shadow_map_near_z
			})
		}
		else {
			commands.spawn(light.SpotLight{
				intensity:            point_light_intensity
				range:                point_light_range
				radius:               light_radius
				shadow_maps_enabled:  true
				soft_shadows_enabled: soft
				shadow_depth_bias:    directional_shadow_depth_bias
				shadow_map_near_z:    shadow_map_near_z
			})
		}
	}
	e.insert(light_transform())
	return e.id()
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	probe     ecs.ResMut[Probe]
}

fn (mut s Setup) run() ! {
	// Bevy's camera.
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.Transform{
			translation: math.Vec3{-12.912 * 0.7, 4.466 * 0.7, -10.624 * 0.7}
			rotation:    math.quat_from_euler(.yxz, f32(-134.76 / 180.0 * stdmath.pi), -0.175,
				0)
		})
		.insert(light.ShadowFilteringMethod.gaussian)
		.insert(camera.Camera{ clear_color: camera.clear_custom(color.srgb(0.45, 0.62, 0.85)) })
	sand := s.materials.get_mut().add(pbr.StandardMaterial{
		base_color:           color.srgb(0.85, 0.78, 0.6)
		perceptual_roughness: 1
	})
	bark := s.materials.get_mut().add(pbr.StandardMaterial{
		base_color: color.srgb(0.45, 0.3, 0.2)
	})
	leaf := s.materials.get_mut().add(pbr.StandardMaterial{
		base_color:   color.srgb(0.2, 0.5, 0.15)
		cull_mode:    .none
		double_sided: true
	})
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{40, 40}
	}, mesh.PlaneMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{sand})
	// A stand-in palm tree: a leaning trunk and five drooping fronds.
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.cylinder(shape.Cylinder{
		radius:      0.2
		half_height: 2.25
	}, mesh.CylinderMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{bark})
		.insert(transform.Transform{
			translation: math.Vec3{0.2, 2.25, 0}
			rotation:    math.quat_from_rotation_z(-0.08)
		})
	frond := s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{
		half_size: math.Vec3{1.6, 0.03, 0.4}
	}))
	for i in 0 .. 5 {
		yaw := f32(i) * f32(2 * stdmath.pi / 5)
		rotation := math.quat_from_rotation_y(yaw).mul_quat(math.quat_from_rotation_z(-0.35))
		s.commands.spawn(mesh.Mesh3d{frond})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{leaf})
			.insert(transform.Transform{
				translation: math.Vec3{0.4, 4.5, 0} + math.quat_from_rotation_y(yaw).mul_vec3(math.Vec3{1.4, -0.45, 0})
				rotation:    rotation
			})
	}
	s.probe.get_mut().light = spawn_light(mut s.commands, 0)
}

// Cycle steps through the light types with soft shadows on and off,
// capturing each (in place of Bevy's buttons).
struct Cycle {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	probe    ecs.ResMut[Probe]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Cycle) run() ! {
	if sdl.interactive() {
		return
	}
	n := int(s.frames.get().count)
	stage := n / 10
	if stage >= stages.len {
		if n == stages.len * 10 + 2 {
			s.exit.write(app.AppExit.success())
		}
		return
	}
	match n % 10 {
		0 {
			if stage > 0 {
				if old := s.probe.get().light {
					s.commands.entity(old).despawn()
				}
				s.probe.get_mut().light = spawn_light(mut s.commands, stage)
			}
		}
		8 {
			s.commands.spawn(render.Screenshot{ path: capture_path(stages[stage]) })
		}
		else {}
	}
}

// Stats describe the sand in the lower half of the image, averaged over
// 4x4 blocks (which removes the non-temporal filter's per-pixel noise).
struct Stats {
	shadowed   int // blocks in the umbra
	transition int // blocks on an edge: a step of 8% of the contrast or more
}

fn luminance(img &image.Image, x u32, y u32) f64 {
	p := img.pixel_rgba8(x, y)
	return 0.2126 * f64(p[0]) + 0.7152 * f64(p[1]) + 0.0722 * f64(p[2])
}

fn blocks(img &image.Image) ([]f64, int, int) {
	b := u32(4)
	w, h := img.width / b, img.height / b / 2
	mut out := []f64{}
	for by in h .. 2 * h {
		for bx in 0 .. w {
			mut sum := 0.0
			for y in 0 .. b {
				for x in 0 .. b {
					sum += luminance(img, bx * b + x, by * b + y)
				}
			}
			out << sum / f64(b * b)
		}
	}
	return out, int(w), int(h)
}

// stats measures both images of a light on the hard image's scale: its
// darkest and median sand.
fn stats(v []f64, w int, h int, shadow f64, lit f64) Stats {
	c := lit - shadow
	mut shadowed, mut transition := 0, 0
	for y in 1 .. h - 1 {
		for x in 1 .. w - 1 {
			i := y * w + x
			if v[i] < shadow + 0.25 * c {
				shadowed++
			}
			mut step := 0.0
			for j in [i - 1, i + 1, i - w, i + w] {
				step = stdmath.max(step, stdmath.abs(v[i] - v[j]))
			}
			if step >= 0.08 * c {
				transition++
			}
		}
	}
	return Stats{shadowed, transition}
}

fn check() ! {
	mut results := []string{}
	mut failures := []string{}
	for i in 0 .. 3 {
		soft_img := image.decode(os.read_bytes(capture_path(stages[2 * i]))!, .png, false)!
		hard_img := image.decode(os.read_bytes(capture_path(stages[2 * i + 1]))!, .png,
			false)!
		soft_blocks, w, h := blocks(&soft_img)
		hard_blocks, _, _ := blocks(&hard_img)
		mut sorted := hard_blocks.clone()
		sorted.sort()
		shadow := sorted[sorted.len / 200]
		lit := sorted[sorted.len / 2]
		soft := stats(soft_blocks, w, h, shadow, lit)
		hard := stats(hard_blocks, w, h, shadow, lit)
		mut changed := 0
		for j, v in soft_blocks {
			if stdmath.abs(v - hard_blocks[j]) > 0.1 * (lit - shadow) {
				changed++
			}
		}
		results << '${stages[2 * i]}: ${soft.shadowed} umbra, ${soft.transition} edge blocks; ${stages[2 * i + 1]}: ${hard.shadowed} umbra, ${hard.transition} edge blocks; ${changed} blocks differ'
		if hard.shadowed < 50 {
			failures << '${stages[2 * i + 1]}: no shadow on the sand'
		}
		if soft.shadowed < hard.shadowed / 2 {
			failures << '${stages[2 * i]}: the shadow is gone'
		}
		if changed < 50 {
			failures << '${stages[2 * i]}: soft shadows change nothing'
		}
		// Bevy's blur grows with the gap between blocker and receiver in
		// shadow-map depth. The directional light's orthographic depth gives
		// the fronds a wide penumbra; the point and spot lights' perspective
		// depth (near 50 m, light 67 m away) keeps theirs near the minimum.
		if i == 0 && soft.transition < hard.transition * 6 / 5 {
			failures << '${stages[0]}: no wider penumbra (${soft.transition} edge blocks against ${hard.transition})'
		}
	}
	println(results.join('\n'))
	if failures.len > 0 {
		return error(failures.join('; '))
	}
}
