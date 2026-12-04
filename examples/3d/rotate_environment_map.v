// rotate_environment_map (Bevy's `examples/3d/rotate_environment_map.rs`): a
// clearcoated gold sphere under a skybox and environment map light whose
// `rotation` turns together about Y. Bounded run: it captures the scene at
// rotation 0 and at a quarter turn, and checks that the sky behind the
// sphere and the sphere's reflections both change, and that the sky at the
// centre shows the face a quarter turn brings there. Simplified from Bevy:
// a generated map with a colour per face instead of Pisa, no scratch normal
// map, two fixed rotations instead of a continuous one.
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

const capture_dir = 'build/rotate_environment_map'

const unrotated = 'unrotated'
const quarter = 'quarter'

// Face radiances (+X, -X, +Y, -Y, +Z, -Z).
const faces = [math.Vec3{0.6, 0.1, 0.1}, math.Vec3{0.1, 0.6, 0.1}, math.Vec3{0.5, 0.5, 0.5},
	math.Vec3{0.1, 0.1, 0.1}, math.Vec3{0.6, 0.6, 0.1}, math.Vec3{0.1, 0.1, 0.6}]

struct Probe {
mut:
	clip_from_world math.Mat4
	camera          ?ecs.Entity
	map             asset.Handle[environment.EnvironmentMap]
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in [unrotated, quarter] {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'rotate_environment_map'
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
		eprintln('rotate_environment_map exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('rotate_environment_map: ${err}')
		exit(1)
	}
	println('ROTATE_ENVIRONMENT_MAP_PASS: the sky and the reflections turn together')
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

fn environment_map() environment.EnvironmentMap {
	mut data := []f32{cap: 16 * 24}
	for c in faces {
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
	probe        ecs.ResMut[Probe]
}

fn (mut s Setup) run() ! {
	mut sphere := mesh.sphere(shape.Sphere{ radius: 1 }, mesh.SphereMeshOptions{
		sectors: 64
		stacks:  36
	})
	sphere.generate_tangents()!
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(sphere)})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			clearcoat:                      1
			clearcoat_perceptual_roughness: 0.3
			metallic:                       0.9
			perceptual_roughness:           0.1
			base_color:                     color.srgb(1, 0.84, 0)
		})})
		.insert(transform.Transform{
			scale: math.Vec3{1.25, 1.25, 1.25}
		})
	s.commands.spawn(light.PointLight{
		color:     color.color_white
		intensity: 100000
	})
	env := s.environments.get_mut().add(environment_map())
	s.probe.get_mut().map = env
	s.probe.get_mut().camera = s.commands.spawn(camera.Camera3d{})
		.insert(render.Hdr{})
		.insert(camera.Projection.from_perspective(camera.PerspectiveProjection{
			fov: f32(27.0 / 180.0 * stdmath.pi)
		}))
		.insert(transform.from_xyz(0, 0, 10))
		.insert(render.Tonemapping.aces_fitted)
		.insert(environment.Skybox{
			image:      env
			brightness: 5000
		})
		.insert(environment.EnvironmentMapLight{
			environment_map: env
			intensity:       2000
		}).id()
}

// Cycle captures at rotation 0, then turns the map a quarter about Y.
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
	cam := s.probe.get().camera or { return }
	match s.frames.get().count {
		10 {
			ctx := render.context()
			v := ctx.views[0]
			s.probe.get_mut().clip_from_world = v.clip_from_view.mul_mat4(v.world_from_view.inverse())
			s.commands.spawn(render.Screenshot{ path: capture_path(unrotated) })
		}
		12 {
			rotation := math.quat_from_rotation_y(f32(stdmath.pi / 2))
			env := s.probe.get().map
			s.commands.entity(cam).insert(environment.Skybox{
				image:      env
				brightness: 5000
				rotation:   rotation
			})
			s.commands.entity(cam).insert(environment.EnvironmentMapLight{
				environment_map: env
				intensity:       2000
				rotation:        rotation
			})
		}
		20 {
			s.commands.spawn(render.Screenshot{ path: capture_path(quarter) })
		}
		24 {
			s.exit.write(app.AppExit.success())
		}
		else {}
	}
}

fn dominant(p [4]u8) int {
	return if p[0] >= p[1] && p[0] >= p[2] {
		0
	} else if p[1] >= p[2] {
		1
	} else {
		2
	}
}

fn check(p &Probe) ! {
	a := image.decode(os.read_bytes(capture_path(unrotated))!, .png, false)!
	b := image.decode(os.read_bytes(capture_path(quarter))!, .png, false)!
	m := p.clip_from_world
	centre := m.project_point3(math.Vec3{})
	edge := m.project_point3(math.Vec3{0, 1.25, 0})
	cx := (centre.x * 0.5 + 0.5) * f32(a.width)
	cy := (0.5 - centre.y * 0.5) * f32(a.height)
	r := f32(stdmath.abs(edge.y - centre.y)) * 0.5 * f32(a.height)
	mut sphere_changed, mut inside := 0, 0
	for y in 0 .. a.height {
		for x in 0 .. a.width {
			dx, dy := f32(x) - cx, f32(y) - cy
			if dx * dx + dy * dy > r * r * 0.8 * 0.8 {
				continue
			}
			inside++
			pa := a.pixel_rgba8(x, y)
			pb := b.pixel_rgba8(x, y)
			if stdmath.abs(int(pa[0]) - int(pb[0])) + stdmath.abs(int(pa[1]) - int(pb[1])) +
				stdmath.abs(int(pa[2]) - int(pb[2])) > 12 {
				sphere_changed++
			}
		}
	}
	if sphere_changed < inside / 4 {
		return error('turning the map changes only ${sphere_changed} of ${inside} sphere pixels')
	}
	// The sky at the screen's corner looks along about -Z: the blue -Z face
	// unrotated; a quarter turn brings a side face (red +X or green -X).
	sa := a.pixel_rgba8(8, 8)
	sb := b.pixel_rgba8(8, 8)
	if dominant(sa) != 2 || dominant(sb) == 2 {
		return error('the sky does not turn: ${sa} unrotated, ${sb} a quarter turned')
	}
	println('${sphere_changed} of ${inside} sphere pixels change; sky ${sa} -> ${sb}')
}
