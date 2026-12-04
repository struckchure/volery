// pccm (Bevy's `examples/3d/pccm.rs`): parallax-corrected cubemap
// reflections. A mirror-finished box near the floor of a 10 m room reflects
// the room through a reflection probe that fills it. Bounded run: it
// captures the box with parallax correction (`light.ParallaxCorrection`
// `auto`, Bevy's default for reflection probes), then without (`none`), and
// checks that the correction moves the reflection on the box while the room
// around it is unchanged. Simplified from Bevy: the room is six unlit
// checkered walls and the probe's map is generated to match them (Bevy
// bakes both in Blender); no camera control, rotation or buttons.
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

const capture_dir = 'build/pccm'

const corrected = 'corrected'
const uncorrected = 'uncorrected'

const environment_map_intensity = f32(100)

// The walls' colours, per cube face (+X, -X, +Y, -Y, +Z, -Z).
const wall_colours = [math.Vec3{0.8, 0.2, 0.2}, math.Vec3{0.2, 0.8, 0.2}, math.Vec3{0.8, 0.8, 0.8},
	math.Vec3{0.3, 0.3, 0.6}, math.Vec3{0.8, 0.8, 0.2}, math.Vec3{0.2, 0.6, 0.8}]

const cells = 4

struct Probe {
mut:
	clip_from_world math.Mat4
	probe           ?ecs.Entity
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in [corrected, uncorrected] {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'pccm'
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
		eprintln('pccm exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('pccm: ${err}')
		exit(1)
	}
	println('PCCM_PASS: parallax correction moves the reflection on the box; the room is unchanged')
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

// checker_shade darkens every other cell of a 4x4 grid.
fn checker_shade(u f32, v f32) f32 {
	return if (int(u * cells) + int(v * cells)) % 2 == 0 { f32(1) } else { f32(0.45) }
}

// wall_image is a wall's texture: its colour in a 4x4 checker.
fn wall_image(c math.Vec3) image.Image {
	size := 64
	mut img := image.Image.new(u32(size), u32(size), .rgba8_unorm)
	for y in 0 .. size {
		for x in 0 .. size {
			k := checker_shade((f32(x) + 0.5) / f32(size), (f32(y) + 0.5) / f32(size))
			o := (y * size + x) * 4
			img.data[o] = u8(c.x * k * 255)
			img.data[o + 1] = u8(c.y * k * 255)
			img.data[o + 2] = u8(c.z * k * 255)
			img.data[o + 3] = 255
		}
	}
	return img
}

// room_map is the probe's map: each face its wall's checker (radiance), as
// seen from the room's centre. The face's (u, v) are its texel coordinates.
fn room_map() environment.EnvironmentMap {
	size := 32
	mut data := []f32{cap: size * size * 24}
	for c in wall_colours {
		for y in 0 .. size {
			for x in 0 .. size {
				k := checker_shade((f32(x) + 0.5) / f32(size), (f32(y) + 0.5) / f32(size))
				data << [c.x * k, c.y * k, c.z * k, f32(1)]
			}
		}
	}
	level := environment.CubeLevel{
		size: size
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
	mut images := s.images.get_mut()
	s.commands.spawn(camera.Camera3d{})
		.insert(render.Hdr{})
		.insert(transform.from_xyz(0, 0, 4).looking_at(math.Vec3{0, -2.5, 0}, math.vec3_y))
	// The room: six unlit walls facing in, 10 m apart.
	wall := meshes.add(mesh.plane(shape.Plane3d{ half_size: math.Vec2{5, 5} }, mesh.PlaneMeshOptions{}))
	normals := [math.Vec3{-1, 0, 0}, math.Vec3{1, 0, 0}, math.Vec3{0, -1, 0}, math.Vec3{0, 1, 0},
		math.Vec3{0, 0, -1}, math.Vec3{0, 0, 1}]
	for i, c in wall_colours {
		n := normals[i]
		s.commands.spawn(mesh.Mesh3d{wall})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
				unlit:              true
				base_color_texture: pbr.MaterialTexture{
					handle: images.add(wall_image(c))
				}
			})})
			.insert(transform.Transform{
				translation: n.mul_scalar(-5)
				rotation:    math.quat_from_rotation_arc(math.vec3_y, n)
			})
	}
	// The inner mirror box (Bevy's).
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.cuboid(shape.Cuboid{
		half_size: math.Vec3{5, 1, 2}
	}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color:           color.color_white
			metallic:             1
			reflectance:          1
			perceptual_roughness: 0
		})})
		.insert(transform.from_xyz(0, -4, -2.5))
	// The probe fills the room (slightly larger, as Bevy's, against
	// z-fighting with the walls).
	s.probe.get_mut().probe = s.commands.spawn(light.LightProbe{})
		.insert(environment.EnvironmentMapLight{
			environment_map: s.environments.get_mut().add(room_map())
			intensity:       environment_map_intensity
		})
		.insert(transform.Transform{
			scale: math.Vec3{10.01, 10.01, 10.01}
		}).id()
}

// Cycle captures with parallax correction, then without.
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
			s.commands.spawn(render.Screenshot{ path: capture_path(corrected) })
		}
		12 {
			if e := s.probe.get().probe {
				s.commands.entity(e).insert(light.ParallaxCorrection{ kind: .none })
			}
		}
		20 {
			s.commands.spawn(render.Screenshot{ path: capture_path(uncorrected) })
		}
		24 {
			s.exit.write(app.AppExit.success())
		}
		else {}
	}
}

fn check(p &Probe) ! {
	a := image.decode(os.read_bytes(capture_path(corrected))!, .png, false)!
	b := image.decode(os.read_bytes(capture_path(uncorrected))!, .png, false)!
	m := p.clip_from_world
	// The box's top face, projected: its corners at y = -3.
	mut x0, mut y0, mut x1, mut y1 := f32(1e9), f32(1e9), f32(-1e9), f32(-1e9)
	for corner in [math.Vec3{-5, -3, -4.5}, math.Vec3{5, -3, -4.5}, math.Vec3{-5, -3, -0.5},
		math.Vec3{5, -3, -0.5}] {
		ndc := m.project_point3(corner)
		x := (ndc.x * 0.5 + 0.5) * f32(a.width)
		y := (0.5 - ndc.y * 0.5) * f32(a.height)
		x0, y0 = f32(stdmath.min(x0, x)), f32(stdmath.min(y0, y))
		x1, y1 = f32(stdmath.max(x1, x)), f32(stdmath.max(y1, y))
	}
	x0, x1 = f32(stdmath.max(x0, 0)), f32(stdmath.min(x1, f32(a.width - 1)))
	y0, y1 = f32(stdmath.max(y0, 0)), f32(stdmath.min(y1, f32(a.height - 1)))
	mut top, mut top_changed := 0, 0
	mut above, mut above_changed := 0, 0
	for y in 0 .. a.height {
		for x in 0 .. a.width {
			pa := a.pixel_rgba8(x, y)
			pb := b.pixel_rgba8(x, y)
			mut diff := 0
			for c in 0 .. 3 {
				diff = stdmath.max(diff, stdmath.abs(int(pa[c]) - int(pb[c])))
			}
			fx, fy := f32(x), f32(y)
			// The middle of the box's top face.
			if fx > x0 + (x1 - x0) * 0.2 && fx < x1 - (x1 - x0) * 0.2 && fy > y0 + (y1 - y0) * 0.3
				&& fy < y1 - (y1 - y0) * 0.3 {
				top++
				if diff > 8 {
					top_changed++
				}
			} else if fy < y0 - 10 {
				// Walls above the box: not reflective.
				above++
				if diff > 2 {
					above_changed++
				}
			}
		}
	}
	if top < 500 {
		return error('the box top covers only ${top} pixels (${x0}, ${y0}, ${x1}, ${y1})')
	}
	if top_changed < top / 10 {
		return error('parallax correction changes only ${top_changed} of ${top} pixels on the box')
	}
	if above_changed > above / 200 {
		return error('${above_changed} of ${above} wall pixels changed')
	}
	println('box top: ${top_changed} of ${top} pixels move with parallax correction; ${above_changed} of ${above} wall pixels changed')
}
