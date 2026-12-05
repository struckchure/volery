// atmosphere (Bevy's `examples/3d/atmosphere.rs`): Earth's atmosphere seen
// from just above the ground at sunrise, a sun disk and the sky's colour
// changing with the sun's height. Bevy moves the sun and switches the
// rendering method and planet with keys; this port captures a low sun, a
// high sun, and the high sun with the raymarched method, and checks that
// the sky is blue overhead with a high sun, reddened toward a low sun, and
// that both methods agree. Simplified from Bevy: a stand-in terrain (a
// ground plane and a few blocks) instead of the terrain glTF; no water
// material, volumetric fog, SSR, TAA, Mars preset (its phase texture is
// not ported) or environment light (T11y). Off on GL 4.1 (no compute): the
// sky stays the clear colour there, which the check expects.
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
import volery.pkg.post_process
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.transform
import volery.pkg.window

const capture_dir = 'build/atmosphere'
const low_sun = 'low_sun'
const high_sun = 'high_sun'
const raymarched = 'raymarched'

// Bevy's `light_consts::lux::RAW_SUNLIGHT`.
const raw_sunlight = f32(130_000)

struct Probe {
mut:
	camera ?ecs.Entity
	sun    ?ecs.Entity
	medium ?asset.StrongHandle[light.ScatteringMedium]
	// gl41 is set on GL 4.1, where the atmosphere is off (no compute).
	gl41 bool
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in [low_sun, high_sun, raymarched] {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'atmosphere'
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
		.insert_resource(light.GlobalAmbientLight{ brightness: 0 })
		.insert_resource(Probe{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Cycle{}))
	if a.run().is_error() {
		eprintln('atmosphere exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('atmosphere: ${err}')
		exit(1)
	}
	println('ATMOSPHERE_PASS: a blue sky overhead, reddened toward a low sun')
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	media     ecs.ResMut[asset.Assets[light.ScatteringMedium]]
	probe     ecs.ResMut[Probe]
}

fn (mut s Setup) run() ! {
	mut media := s.media.get_mut()
	earth := media.add(light.ScatteringMedium.earth(256, 256))
	s.probe.get_mut().medium = media.retain(earth)!
	s.commands.spawn(light.Atmosphere.earth(earth))
	s.probe.get_mut().camera = s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(-2.8, 0.045, 0).looking_at(math.Vec3{}, math.vec3_y))
		.insert(pbr.AtmosphereSettings{})
		.insert(camera.Exposure{ ev100: 13 })
		.insert(render.Tonemapping.aces_fitted)
		.insert(post_process.Bloom{ enabled: true })
		.insert(render.Msaa.off)
		.insert(camera.Camera{ clear_color: camera.clear_custom(color.color_black) }).id()
	// The sun, low over the horizon.
	s.probe.get_mut().sun = s.commands.spawn(light.DirectionalLight{
		shadow_maps_enabled: true
		illuminance:         raw_sunlight
	})
		.insert(transform.from_xyz(1, 0.4, 0).looking_at(math.Vec3{}, math.vec3_y))
		.insert(light.VolumetricLight{})
		.insert(light.sun_disk_earth).id()
	// A stand-in terrain: grass and a few rocks.
	ground := s.materials.get_mut().add(pbr.StandardMaterial{
		base_color:           color.srgb(0.25, 0.35, 0.15)
		perceptual_roughness: 0.9
	})
	rock := s.materials.get_mut().add(pbr.StandardMaterial{
		base_color:           color.srgb(0.45, 0.42, 0.4)
		perceptual_roughness: 0.8
	})
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{50, 50}
	}, mesh.PlaneMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{ground})
	for i, p in [math.Vec3{0.4, 0.05, 0.3}, math.Vec3{1.2, 0.1, -0.6}, math.Vec3{2.5, 0.2, 0.9}] {
		size := 0.05 + 0.05 * f32(i)
		s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{
			half_size: math.Vec3{size, size * 2, size}
		}))})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{rock})
			.insert(transform.from_xyz(p.x, p.y, p.z))
	}
}

// Cycle captures the low sun, raises it, then switches to raymarching.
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
	p := s.probe.get()
	match s.frames.get().count {
		10 {
			if dialect := render.context().shader_dialect() {
				s.probe.get_mut().gl41 = dialect == .glsl410
			}
			s.commands.spawn(render.Screenshot{ path: capture_path(low_sun) })
		}
		12 {
			if e := p.sun {
				s.commands.entity(e).insert(transform.from_xyz(1, 3, 0.5).looking_at(math.Vec3{},
					math.vec3_y))
			}
		}
		20 {
			s.commands.spawn(render.Screenshot{ path: capture_path(high_sun) })
		}
		22 {
			if e := p.camera {
				s.commands.entity(e).insert(pbr.AtmosphereSettings{
					rendering_method: .raymarched
				})
			}
		}
		30 {
			s.commands.spawn(render.Screenshot{ path: capture_path(raymarched) })
		}
		34 {
			s.exit.write(app.AppExit.success())
		}
		else {}
	}
}

// mean_rgb is the mean colour of a band of rows (fractions of the height).
fn mean_rgb(img &image.Image, top f32, bottom f32) [3]f64 {
	mut sum := [3]f64{}
	mut n := 0
	for y in int(top * f32(img.height)) .. int(bottom * f32(img.height)) {
		for x in 0 .. int(img.width) {
			px := img.pixel_rgba8(u32(x), u32(y))
			for c in 0 .. 3 {
				sum[c] += f64(px[c])
			}
			n++
		}
	}
	for c in 0 .. 3 {
		sum[c] /= f64(n)
	}
	return sum
}

fn load(name string) !image.Image {
	return image.decode(os.read_bytes(capture_path(name))!, .png, false)!
}

fn check(p &Probe) ! {
	low := load(low_sun)!
	high := load(high_sun)!
	ray := load(raymarched)!
	// The sky: the top fifth of the view (the camera looks at the horizon).
	low_sky := mean_rgb(&low, 0, 0.2)
	high_sky := mean_rgb(&high, 0, 0.2)
	ray_sky := mean_rgb(&ray, 0, 0.2)
	// Near the horizon (just above the middle).
	low_horizon := mean_rgb(&low, 0.35, 0.45)
	println('sky RGB: low sun ${low_sky[0]:.1}/${low_sky[1]:.1}/${low_sky[2]:.1} (horizon ${low_horizon[0]:.1}/${low_horizon[1]:.1}/${low_horizon[2]:.1}), high sun ${high_sky[0]:.1}/${high_sky[1]:.1}/${high_sky[2]:.1}, raymarched ${ray_sky[0]:.1}/${ray_sky[1]:.1}/${ray_sky[2]:.1}')
	if p.gl41 {
		if high_sky[0] + high_sky[1] + high_sky[2] > 3 {
			return error('the atmosphere should be off on GL 4.1')
		}
		println('GL 4.1: the atmosphere is off (no compute), as expected')
		return
	}
	if high_sky[2] < 30 || high_sky[2] < high_sky[0] * 1.2 {
		return error('a high sun should give a blue sky')
	}
	if low_horizon[0] / stdmath.max(low_horizon[2], 1) <= high_sky[0] / stdmath.max(high_sky[2], 1) {
		return error('a low sun should redden the horizon')
	}
	for c in 0 .. 3 {
		if stdmath.abs(ray_sky[c] - high_sky[c]) > 0.25 * stdmath.max(high_sky[c], 8) {
			return error('the raymarched sky differs from the lookup-texture sky')
		}
	}
}
