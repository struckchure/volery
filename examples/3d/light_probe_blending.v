// light_probe_blending (Bevy's `examples/3d/light_probe_blending.rs`): two
// rooms 11 m apart, each with a 15 m reflection probe whose falloff (0.5)
// blends it into the other, and custom parallax-correction bounds the size
// of the room. Bounded run: instead of one sphere moving between the rooms,
// a row of mirror spheres stands from the first room to the second; it
// checks that the reflections go from the first room's red to the second's
// blue, with both in the middle where the probes overlap. Simplified from
// Bevy: generated room maps, no glTF rooms, prism, camera orbit or buttons.
import math as stdmath
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.environment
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

const capture_dir = 'build/light_probe_blending'

const capture = 'blending'

const room_separation = f32(11)
const light_probe_side_length = f32(15)
const light_probe_falloff = f32(0.5)
const light_probe_intensity = f32(500)
// Bevy's: the room's half size in light-probe space.
const parallax_correction = f32(10.0 / 15.0 / 2.0)

// The spheres from the first room's centre to the second's.
const sphere_z = [f32(0), -2.75, -5.5, -8.25, -11]

struct Probe {
mut:
	clip_from_world math.Mat4
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	os.rm(capture_path(capture)) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'light_probe_blending'
				resolution: window.WindowResolution.new(800, 400)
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
		.insert_resource(camera.ClearColor{ color: color.color_black })
		.insert_resource(light.GlobalAmbientLight{ brightness: 0 })
		.insert_resource(Probe{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Cycle{}))
	if a.run().is_error() {
		eprintln('light_probe_blending exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('light_probe_blending: ${err}')
		exit(1)
	}
	println('LIGHT_PROBE_BLENDING_PASS: reflections blend from the first room to the second')
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

// room_map is a room tinted `tint`: brighter ceiling, darker floor.
fn room_map(tint math.Vec3) environment.EnvironmentMap {
	mut data := []f32{cap: 16 * 24}
	for k in [f32(1), 1, 1.4, 0.4, 1, 1] {
		c := tint.mul_scalar(k)
		for _ in 0 .. 16 {
			data << [c.x, c.y, c.z, f32(1)]
		}
	}
	level := environment.CubeLevel{
		size: 4
		data: data
	}
	return environment.EnvironmentMap{
		diffuse:  [level]
		specular: [level]
	}
}

struct Setup {
mut:
	commands     ecs.Commands
	meshes       ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials    ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	environments ecs.ResMut[asset.Assets[environment.EnvironmentMap]]
}

fn (mut s Setup) run() ! {
	s.commands.spawn(camera.Camera3d{})
		.insert(render.Hdr{})
		.insert(transform.from_xyz(14, 0, -5.5).looking_at(math.Vec3{0, 0, -5.5}, math.vec3_y))
	sphere := s.meshes.get_mut().add(mesh.sphere(shape.Sphere{ radius: 1 }, mesh.SphereMeshOptions{
		sectors: 48
		stacks:  24
	}))
	mirror := s.materials.get_mut().add(pbr.StandardMaterial{
		base_color:           color.color_white
		metallic:             1
		perceptual_roughness: 0.1
	})
	for z in sphere_z {
		s.commands.spawn(mesh.Mesh3d{sphere})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{mirror})
			.insert(transform.from_xyz(0, 0, z))
	}
	mut envs := s.environments.get_mut()
	for i, tint in [math.Vec3{0.6, 0.1, 0.1}, math.Vec3{0.1, 0.1, 0.6}] {
		s.commands.spawn(light.LightProbe{
			falloff: math.Vec3{light_probe_falloff, light_probe_falloff, light_probe_falloff}
		})
			.insert(environment.EnvironmentMapLight{
				environment_map: envs.add(room_map(tint))
				intensity:       light_probe_intensity
			})
			.insert(transform.Transform{
				translation: math.Vec3{0, 0, -f32(i) * room_separation}
				scale:       math.Vec3{light_probe_side_length, light_probe_side_length, light_probe_side_length}
			})
			.insert(light.ParallaxCorrection{
				kind:   .custom
				bounds: math.Vec3{parallax_correction, parallax_correction, parallax_correction}
			})
	}
}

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
	match s.frames.get().count {
		10 {
			ctx := render.context()
			v := ctx.views[0]
			s.probe.get_mut().clip_from_world = v.clip_from_view.mul_mat4(v.world_from_view.inverse())
			s.commands.spawn(render.Screenshot{ path: capture_path(capture) })
		}
		14 {
			s.exit.write(app.AppExit.success())
		}
		else {}
	}
}

fn check(p &Probe) ! {
	img := image.decode(os.read_bytes(capture_path(capture))!, .png, false)!
	m := p.clip_from_world
	mut red_share := []f64{}
	for z in sphere_z {
		centre := m.project_point3(math.Vec3{0, 0, z})
		edge := m.project_point3(math.Vec3{0, 1, z})
		cx := (centre.x * 0.5 + 0.5) * f32(img.width)
		cy := (0.5 - centre.y * 0.5) * f32(img.height)
		r := f32(stdmath.abs(edge.y - centre.y)) * 0.5 * f32(img.height) * 0.6
		mut rs, mut bs := 0.0, 0.0
		for y in int(cy - r) .. int(cy + r) + 1 {
			for x in int(cx - r) .. int(cx + r) + 1 {
				dx, dy := f32(x) - cx, f32(y) - cy
				if dx * dx + dy * dy > r * r {
					continue
				}
				px := img.pixel_rgba8(u32(x), u32(y))
				rs += f64(px[0])
				bs += f64(px[2])
			}
		}
		if rs + bs < 1 {
			return error('the sphere at z ${z} is black')
		}
		red_share << rs / (rs + bs)
	}
	for i in 1 .. red_share.len {
		if red_share[i] > red_share[i - 1] + 0.01 {
			return error('the red share does not fall from room to room: ${red_share}')
		}
	}
	// Each end sees only its room (a pure room is 0.6 red to 0.1 blue,
	// less after tonemapping); the middle, where the probes' weights are
	// equal, sits halfway.
	first, last := red_share[0], red_share[red_share.len - 1]
	if first < 0.6 || last > 0.4 {
		return error("the end spheres are not the rooms' colours: ${red_share}")
	}
	mid := red_share[red_share.len / 2]
	if stdmath.abs(mid - (first + last) / 2) > 0.05 {
		return error('the middle sphere does not blend the probes equally: ${red_share}')
	}
	println('red share from the first room to the second: ${red_share.map('${it:.2}').join(', ')}')
}
