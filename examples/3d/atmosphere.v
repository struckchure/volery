// atmosphere (Bevy's `examples/3d/atmosphere.rs`): Earth's atmosphere seen
// from just above the ground at sunrise, a sun disk and the sky's colour
// changing with the sun's height. Bevy moves the sun and switches the
// rendering method and planet with keys; this port captures a low sun, a
// high sun, and the high sun with the raymarched method, and checks that
// the sky is blue overhead with a high sun, reddened toward a low sun, and
// that both methods agree. Simplified from Bevy: a stand-in terrain (a
// ground plane and a few blocks) instead of the terrain glTF; no water
// material, volumetric fog, SSR, TAA or Mars preset (its phase texture is
// not ported). The camera's `AtmosphereEnvironmentMapLight` lights a
// sphere's sunless side with the sky; a last capture without it checks
// that the sky's light is blue and brightens it. Without compute (macOS
// GL 4.1, GLES3, WebGL2), where Bevy has the atmosphere off, Volery renders
// its LUTs, the environment cube and its filters with fragment shaders
// (D15) and the same checks run.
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
const no_environment = 'no_environment'

const sphere_position = math.Vec3{0, 0.15, -0.5}

// Bevy's `light_consts::lux::RAW_SUNLIGHT`.
const raw_sunlight = f32(130_000)

struct Probe {
mut:
	camera          ?ecs.Entity
	sun             ?ecs.Entity
	medium          ?asset.StrongHandle[light.ScatteringMedium]
	clip_from_world math.Mat4
	// no_compute is set without compute shaders: the LUTs and the
	// environment light's cube and filters are fragment passes.
	no_compute bool
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in [low_sun, high_sun, raymarched, no_environment] {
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
	no := os.getenv('ATMO_NO')
	mut cam := s.commands.spawn(camera.Camera3d{})
	cam.insert(transform.from_xyz(-2.8, 0.045, 0).looking_at(math.Vec3{}, math.vec3_y))
		.insert(camera.Exposure{ ev100: 13 })
		.insert(render.Tonemapping.aces_fitted)
		.insert(render.Msaa.off)
		.insert(camera.Camera{ clear_color: camera.clear_custom(color.color_black) })
	if !no.contains('settings') {
		cam.insert(pbr.AtmosphereSettings{})
	}
	if !no.contains('env') {
		cam.insert(light.AtmosphereEnvironmentMapLight{})
	}
	if !no.contains('bloom') {
		cam.insert(post_process.Bloom{ enabled: true })
	}
	s.probe.get_mut().camera = cam.id()
	// The sun, low over the horizon.
	s.probe.get_mut().sun = s.commands.spawn(light.DirectionalLight{
		shadow_maps_enabled: !no.contains('shadow')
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
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.sphere(shape.Sphere{ radius: 0.15 },
		mesh.SphereMeshOptions{
			sectors: 32
			stacks:  18
		}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color:           color.srgb(0.9, 0.9, 0.9)
			perceptual_roughness: 0.6
		})})
		.insert(transform.from_xyz(sphere_position.x, sphere_position.y, sphere_position.z))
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
	hold := os.getenv('ATMO_HOLD').int()
	if hold > 0 && s.frames.get().count > u32(hold) {
		return
	}
	match s.frames.get().count {
		10 {
			ctx := render.context()
			s.probe.get_mut().no_compute = !ctx.capabilities.has(.compute | .storage_images)
			v := ctx.views[0]
			s.probe.get_mut().clip_from_world = v.clip_from_view.mul_mat4(v.world_from_view.inverse())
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
		32 {
			if e := p.camera {
				s.commands.entity(e).remove[light.AtmosphereEnvironmentMapLight]()
			}
		}
		40 {
			s.commands.spawn(render.Screenshot{ path: capture_path(no_environment) })
		}
		44 {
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

// sphere_rgb is the mean colour of the sphere's centre.
fn sphere_rgb(img &image.Image, m math.Mat4) [3]f64 {
	c := m.project_point3(sphere_position)
	cx := int((c.x * 0.5 + 0.5) * f32(img.width))
	cy := int((0.5 - c.y * 0.5) * f32(img.height))
	mut sum := [3]f64{}
	mut n := 0
	for y in cy - 6 .. cy + 7 {
		for x in cx - 6 .. cx + 7 {
			px := img.pixel_rgba8(u32(x), u32(y))
			for k in 0 .. 3 {
				sum[k] += f64(px[k])
			}
			n++
		}
	}
	for k in 0 .. 3 {
		sum[k] /= f64(n)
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
	plain := load(no_environment)!
	lit := sphere_rgb(&ray, p.clip_from_world)
	unlit := sphere_rgb(&plain, p.clip_from_world)
	println('sphere RGB: ${lit[0]:.1}/${lit[1]:.1}/${lit[2]:.1} with the atmosphere environment light, ${unlit[0]:.1}/${unlit[1]:.1}/${unlit[2]:.1} without')
	// The sky: the top fifth of the view (the camera looks at the horizon).
	low_sky := mean_rgb(&low, 0, 0.2)
	high_sky := mean_rgb(&high, 0, 0.2)
	ray_sky := mean_rgb(&ray, 0, 0.2)
	// Near the horizon (just above the middle).
	low_horizon := mean_rgb(&low, 0.35, 0.45)
	println('sky RGB: low sun ${low_sky[0]:.1}/${low_sky[1]:.1}/${low_sky[2]:.1} (horizon ${low_horizon[0]:.1}/${low_horizon[1]:.1}/${low_horizon[2]:.1}), high sun ${high_sky[0]:.1}/${high_sky[1]:.1}/${high_sky[2]:.1}, raymarched ${ray_sky[0]:.1}/${ray_sky[1]:.1}/${ray_sky[2]:.1}')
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
	if lit[2] - unlit[2] < 10 || lit[2] - unlit[2] <= lit[0] - unlit[0] {
		return error('the atmosphere environment light should add blue sky light to the sphere')
	}
	if p.no_compute {
		println('no compute: the LUTs and the environment light ran as fragment passes')
	}
}
