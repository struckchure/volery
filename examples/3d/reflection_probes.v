// reflection_probes (Bevy's `examples/3d/reflection_probes.rs`): a mirror-like
// metallic sphere inside a reflection probe (`light.LightProbe` with an
// `environment.EnvironmentMapLight`), under a skybox and a view environment
// map. Bounded run: it captures the sphere with the probe (Bevy's
// `ReflectionProbe` mode), then without it (Bevy's `EnvironmentMap` mode),
// and checks that the sphere reflects the probe's coloured room with the
// probe and the grey sky without it, while the sky itself is unchanged.
// Then it gives the probe a `GeneratedEnvironmentMapLight` filtered at run
// time from the sky (Bevy's `GeneratedEnvironmentMap` mode) and checks that
// the sphere reflects the sky as with the authored map (off without compute,
// on GL 4.1, where the view's map shows instead).
// Simplified from Bevy: generated maps (a room with a colour per wall for
// the probe, a grey sky for the view) instead of the Cubes glTF and its
// baked maps; no rotation or text.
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

const capture_dir = 'build/reflection_probes'

const with_probe = 'probe'
const without_probe = 'environment'
const generated_probe = 'generated'

const env_map_intensity = f32(5000)

struct Probe {
mut:
	clip_from_world math.Mat4
	probe           ?ecs.Entity
	sky             asset.Handle[environment.EnvironmentMap]
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in [with_probe, without_probe, generated_probe] {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'reflection_probes'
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
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Cycle{}))
	if a.run().is_error() {
		eprintln('reflection_probes exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('reflection_probes: ${err}')
		exit(1)
	}
	println('REFLECTION_PROBES_PASS: the sphere reflects the probe inside it and the sky without it')
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

// cube_map makes a 16-texel cube map with one radiance per face (+X, -X,
// +Y, -Y, +Z, -Z) and three mips, the same for diffuse and specular.
fn cube_map(faces []math.Vec3) environment.EnvironmentMap {
	mut levels := []environment.CubeLevel{}
	for mip in 0 .. 3 {
		size := 16 >> mip
		mut data := []f32{cap: size * size * 24}
		for c in faces {
			for _ in 0 .. size * size {
				data << [c.x, c.y, c.z, f32(1)]
			}
		}
		levels << environment.CubeLevel{
			size: size
			data: data
		}
	}
	return environment.EnvironmentMap{
		diffuse:  levels
		specular: levels
	}
}

struct Setup {
mut:
	commands     ecs.Commands
	meshes       ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials    ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	environments ecs.ResMut[asset.Assets[environment.EnvironmentMap]]
	probe        ecs.ResMut[Probe]
}

fn (mut s Setup) run() ! {
	mut envs := s.environments.get_mut()
	// The view's map: a neutral grey sky.
	sky := envs.add(cube_map([math.Vec3{0.35, 0.35, 0.35}, math.Vec3{0.35, 0.35, 0.35},
		math.Vec3{0.6, 0.6, 0.6}, math.Vec3{0.1, 0.1, 0.1}, math.Vec3{0.35, 0.35, 0.35},
		math.Vec3{0.35, 0.35, 0.35}]))
	// The probe's map: a room with a colour per wall.
	room := envs.add(cube_map([math.Vec3{0.6, 0.05, 0.05}, math.Vec3{0.05, 0.6, 0.05},
		math.Vec3{0.6, 0.6, 0.6}, math.Vec3{0.1, 0.1, 0.1}, math.Vec3{0.05, 0.05, 0.6},
		math.Vec3{0.6, 0.6, 0.05}]))
	s.probe.get_mut().sky = sky
	s.commands.spawn(camera.Camera3d{})
		.insert(render.Hdr{})
		.insert(camera.Exposure{ ev100: 11 })
		.insert(render.Tonemapping.aces_fitted)
		.insert(transform.from_xyz(-3.883, 0.325, 2.781).looking_at(math.Vec3{}, math.vec3_y))
		.insert(environment.Skybox{
			image:      sky
			brightness: env_map_intensity
		})
		.insert(environment.EnvironmentMapLight{
			environment_map: sky
			intensity:       env_map_intensity
		})
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.sphere(shape.Sphere{ radius: 1 },
		mesh.SphereMeshOptions{ sectors: 64, stacks: 36 }))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color:           color.color_white
			metallic:             1
			perceptual_roughness: 0.2
		})})
	// The probe encloses the sphere (radius 1); Bevy turns parallax
	// correction off since the reflected scene is distant.
	s.probe.get_mut().probe = s.commands.spawn(light.LightProbe{})
		.insert(environment.EnvironmentMapLight{
			environment_map: room
			intensity:       env_map_intensity
		})
		.insert(transform.Transform{
			scale: math.Vec3{2, 2, 2}
		})
		.insert(light.ParallaxCorrection{ kind: .none }).id()
}

// Cycle captures the sphere with the probe, then without it.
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
			s.commands.spawn(render.Screenshot{ path: capture_path(with_probe) })
		}
		12 {
			if e := s.probe.get().probe {
				s.commands.entity(e).despawn()
			}
		}
		20 {
			s.commands.spawn(render.Screenshot{ path: capture_path(without_probe) })
		}
		22 {
			s.commands.spawn(light.LightProbe{})
				.insert(environment.GeneratedEnvironmentMapLight{
					environment_map: s.probe.get().sky
					intensity:       env_map_intensity
				})
				.insert(transform.Transform{
					scale: math.Vec3{2, 2, 2}
				})
				.insert(light.ParallaxCorrection{ kind: .none })
		}
		34 {
			s.commands.spawn(render.Screenshot{ path: capture_path(generated_probe) })
		}
		38 {
			s.exit.write(app.AppExit.success())
		}
		else {}
	}
}

// saturation is the spread between a pixel's largest and smallest channel.
fn saturation(p [4]u8) int {
	mx := stdmath.max(p[0], stdmath.max(p[1], p[2]))
	mn := stdmath.min(p[0], stdmath.min(p[1], p[2]))
	return int(mx) - int(mn)
}

fn check(p &Probe) ! {
	a := image.decode(os.read_bytes(capture_path(with_probe))!, .png, false)!
	b := image.decode(os.read_bytes(capture_path(without_probe))!, .png, false)!
	m := p.clip_from_world
	centre := m.project_point3(math.Vec3{})
	edge := m.project_point3(math.Vec3{0, 1, 0})
	cx := (centre.x * 0.5 + 0.5) * f32(a.width)
	cy := (0.5 - centre.y * 0.5) * f32(a.height)
	r := f32(stdmath.abs(edge.y - centre.y)) * 0.5 * f32(a.height)
	mut inside, mut sat_a, mut sat_b := 0, 0.0, 0.0
	mut outside, mut changed := 0, 0
	for y in 0 .. a.height {
		for x in 0 .. a.width {
			dx, dy := f32(x) - cx, f32(y) - cy
			d2 := dx * dx + dy * dy
			pa := a.pixel_rgba8(x, y)
			pb := b.pixel_rgba8(x, y)
			if d2 < r * r * 0.8 * 0.8 {
				inside++
				sat_a += saturation(pa)
				sat_b += saturation(pb)
			} else if d2 > r * r * 1.3 * 1.3 {
				outside++
				for c in 0 .. 3 {
					if stdmath.abs(int(pa[c]) - int(pb[c])) > 2 {
						changed++
						break
					}
				}
			}
		}
	}
	if inside < 1000 {
		return error('the sphere covers only ${inside} pixels')
	}
	sat_a /= inside
	sat_b /= inside
	if sat_a < 40 || sat_b > 15 {
		return error('the sphere does not reflect the probe (saturation ${sat_a:.1} with it, ${sat_b:.1} without)')
	}
	if changed > outside / 200 {
		return error('${changed} of ${outside} pixels of the sky changed with the probe')
	}
	// The generated probe reflects the sky, filtered at run time, as the
	// authored sky map does.
	g := image.decode(os.read_bytes(capture_path(generated_probe))!, .png, false)!
	mut gen_diff := 0.0
	mut sat_g := 0.0
	for y in 0 .. g.height {
		for x in 0 .. g.width {
			dx, dy := f32(x) - cx, f32(y) - cy
			if dx * dx + dy * dy < r * r * 0.8 * 0.8 {
				pg := g.pixel_rgba8(x, y)
				pb := b.pixel_rgba8(x, y)
				for c in 0 .. 3 {
					gen_diff += stdmath.abs(int(pg[c]) - int(pb[c]))
				}
				sat_g += saturation(pg)
			}
		}
	}
	gen_diff /= inside * 3
	sat_g /= inside
	if gen_diff > 12 || sat_g > 15 {
		return error('the generated probe does not reflect the sky like the authored map (mean difference ${gen_diff:.1}, saturation ${sat_g:.1})')
	}
	println('sphere saturation ${sat_a:.1} with the probe, ${sat_b:.1} without; ${changed} of ${outside} sky pixels changed; generated probe against the authored sky: mean difference ${gen_diff:.1}')
}
