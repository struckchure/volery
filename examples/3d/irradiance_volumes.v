// irradiance_volumes (Bevy's `examples/3d/irradiance_volumes.rs`): a sphere on
// a floor, lit by a shadowed point light and an irradiance volume
// (`light.IrradianceVolume`) filling the scene. Bounded run: it captures the
// sphere with the volume, then without it, and checks that the volume's
// ambient cubes colour the sphere by direction (green from -X, blue from
// +Z, the faces the camera sees) and that the sky is unchanged. Simplified
// from Bevy: generated voxels (a 4x4x4 grid of ambient cubes, a colour per
// face, brighter towards -X) instead of the baked Example.vxgi volume and its
// scene; no fox, voxel visualisation, rotation or controls.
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

const capture_dir = 'build/irradiance_volumes'

const with_volume = 'volume'
const without_volume = 'no_volume'

const sphere_scale = f32(2)
const irradiance_volume_intensity = f32(1800)

// The ambient cube's faces (+X, -X, +Y, -Y, +Z, -Z).
const cube_faces = [math.Vec3{0.3, 0.02, 0.02}, math.Vec3{0.02, 0.3, 0.02}, math.Vec3{0.2, 0.2, 0.2},
	math.Vec3{0.05, 0.04, 0.03}, math.Vec3{0.02, 0.02, 0.3}, math.Vec3{0.3, 0.3, 0.02}]

struct Probe {
mut:
	clip_from_world math.Mat4
	volume          ?ecs.Entity
	// gl41 is set on GL 4.1, where irradiance volumes are off (Bevy's
	// WebGL2 rule).
	gl41 bool
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in [with_volume, without_volume] {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'irradiance_volumes'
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
		.insert_resource(light.GlobalAmbientLight{ brightness: 0.06 })
		.insert_resource(Probe{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Cycle{}))
	if a.run().is_error() {
		eprintln('irradiance_volumes exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('irradiance_volumes: ${err}')
		exit(1)
	}
	println('IRRADIANCE_VOLUMES_PASS: the volume colours the sphere by direction')
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

// voxels is a 4x4x4 grid of ambient cubes in Bevy's layout (x wide, 2y
// high, 3z deep), brighter towards -X.
fn voxels() image.Image {
	n := 4
	mut img := image.Image.new_3d(u32(n), u32(2 * n), u32(3 * n), .rgba32_float)
	for slab in 0 .. 3 {
		for z in 0 .. n {
			for neg in 0 .. 2 {
				for y in 0 .. n {
					for x in 0 .. n {
						c := cube_faces[slab * 2 + neg].mul_scalar(1.5 - f32(x) / f32(n))
						i := ((slab * n + z) * 2 * n + neg * n + y) * n + x
						unsafe {
							p := &f32(&img.data[i * 16])
							p[0], p[1], p[2], p[3] = c.x, c.y, c.z, 1
						}
					}
				}
			}
		}
	}
	return img
}

fn sky() environment.EnvironmentMap {
	mut data := []f32{cap: 16 * 24}
	for c in [math.Vec3{0.5, 0.5, 0.5}, math.Vec3{0.5, 0.5, 0.5}, math.Vec3{0.8, 0.8, 0.8},
		math.Vec3{0.2, 0.2, 0.2}, math.Vec3{0.5, 0.5, 0.5}, math.Vec3{0.5, 0.5, 0.5}] {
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
	images       ecs.ResMut[asset.Assets[image.Image]]
	environments ecs.ResMut[asset.Assets[environment.EnvironmentMap]]
	probe        ecs.ResMut[Probe]
}

fn (mut s Setup) run() ! {
	mut meshes := s.meshes.get_mut()
	mut materials := s.materials.get_mut()
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(-10.012, 4.8605, 13.281).looking_at(math.Vec3{}, math.vec3_y))
		.insert(environment.Skybox{
			image:      s.environments.get_mut().add(sky())
			brightness: 150
		})
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.plane(shape.Plane3d{ half_size: math.Vec2{10, 10} },
		mesh.PlaneMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color: color.srgb(0.6, 0.6, 0.6)
		})})
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.sphere(shape.Sphere{ radius: 1 }, mesh.SphereMeshOptions{
		sectors: 64
		stacks:  36
	}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color:           color.srgb(0.9, 0.9, 0.9)
			perceptual_roughness: 0.6
		})})
		.insert(transform.from_xyz(0, sphere_scale, 0).with_scale(math.Vec3{sphere_scale, sphere_scale, sphere_scale}))
	s.commands.spawn(light.PointLight{
		intensity:           250000
		shadow_maps_enabled: true
	})
		.insert(transform.from_xyz(4.0762, 5.9039, 1.0055))
	// The volume covers the scene: 20 m wide and deep, 10 m high.
	s.probe.get_mut().volume = s.commands.spawn(light.IrradianceVolume{
		voxels:    s.images.get_mut().add(voxels())
		intensity: irradiance_volume_intensity
	})
		.insert(transform.Transform{
			translation: math.Vec3{0, 5, 0}
			scale:       math.Vec3{20, 10, 20}
		}).id()
}

// Cycle captures with the volume, then without.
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
			if dialect := ctx.shader_dialect() {
				s.probe.get_mut().gl41 = dialect == .glsl410
			}
			s.commands.spawn(render.Screenshot{ path: capture_path(with_volume) })
		}
		12 {
			if e := s.probe.get().volume {
				s.commands.entity(e).despawn()
			}
		}
		20 {
			s.commands.spawn(render.Screenshot{ path: capture_path(without_volume) })
		}
		24 {
			s.exit.write(app.AppExit.success())
		}
		else {}
	}
}

fn check(p &Probe) ! {
	a := image.decode(os.read_bytes(capture_path(with_volume))!, .png, false)!
	b := image.decode(os.read_bytes(capture_path(without_volume))!, .png, false)!
	m := p.clip_from_world
	centre := m.project_point3(math.Vec3{0, sphere_scale, 0})
	edge := m.project_point3(math.Vec3{0, sphere_scale * 2, 0})
	cx := (centre.x * 0.5 + 0.5) * f32(a.width)
	cy := (0.5 - centre.y * 0.5) * f32(a.height)
	r := f32(stdmath.abs(edge.y - centre.y)) * 0.5 * f32(a.height) * 0.8
	mut sa, mut sb := [3]f64{}, [3]f64{}
	mut n := 0
	for y in int(cy - r) .. int(cy + r) + 1 {
		for x in int(cx - r) .. int(cx + r) + 1 {
			dx, dy := f32(x) - cx, f32(y) - cy
			if dx * dx + dy * dy > r * r {
				continue
			}
			pa := a.pixel_rgba8(u32(x), u32(y))
			pb := b.pixel_rgba8(u32(x), u32(y))
			for c in 0 .. 3 {
				sa[c] += f64(pa[c])
				sb[c] += f64(pb[c])
			}
			n++
		}
	}
	if n < 1000 {
		return error('the sphere covers only ${n} pixels')
	}
	for c in 0 .. 3 {
		sa[c] /= n
		sb[c] /= n
	}
	// The camera sees the -X (green) and +Z (blue) sides: the volume adds
	// more green and blue than red.
	dr, dg, db := sa[0] - sb[0], sa[1] - sb[1], sa[2] - sb[2]
	if p.gl41 {
		if stdmath.abs(dr) + stdmath.abs(dg) + stdmath.abs(db) > 1 {
			return error('irradiance volumes should be off on GL 4.1: RGB change ${dr:.1}/${dg:.1}/${db:.1}')
		}
		println('GL 4.1: irradiance volumes off, the sphere is unchanged')
		return
	}
	if dg < 3 || db < 3 || dg < dr || db < dr {
		return error('the volume does not colour the sphere by direction: RGB change ${dr:.1}/${dg:.1}/${db:.1}')
	}
	sky_a := a.pixel_rgba8(4, 4)
	sky_b := b.pixel_rgba8(4, 4)
	if sky_a != sky_b {
		return error('the sky changed: ${sky_a} against ${sky_b}')
	}
	println('sphere RGB change with the volume ${dr:.1}/${dg:.1}/${db:.1} (mean ${sa[0]:.0}/${sa[1]:.0}/${sa[2]:.0} against ${sb[0]:.0}/${sb[1]:.0}/${sb[2]:.0})')
}
