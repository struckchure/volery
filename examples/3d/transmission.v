// transmission (Bevy's `examples/3d/transmission.rs`): specular and diffuse
// transmission on a checkerboard: a glass sphere and red, green and blue
// glass spheres refract what is behind them (screen-space transmission), a
// candle and a sheet of paper let light through diffusely, lit by the
// candle's flame. Bounded run: it captures the scene, captures it again
// without `ScreenSpaceTransmission` on the camera, then once more with the
// diffuse transmission of the candle and paper set to 0, and checks that the
// checkerboard shows through the glass only with screen-space transmission,
// that everything outside the glass is unchanged by it (the main pass is
// split and resumed around the copy), and that diffuse transmission changes
// the candle and the paper. Simplified from Bevy: no controls, text, TAA,
// flicker or random colours; a generated two-tone environment map instead
// of Bevy's Pisa maps; UV spheres instead of icospheres.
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

const capture_dir = 'build/transmission'

const with_transmission = 'transmission'
const without_transmission = 'no_transmission'
const without_diffuse = 'no_diffuse'

// The specular-transmissive spheres: centre and radius.
const glass_spheres = [[f32(1), 0, 0, 0.9]!, [f32(1), -0.5, 2, 0.45]!, [f32(0), -0.5, 2, 0.45]!,
	[f32(-1), -0.5, 2, 0.45]!]

struct Probe {
mut:
	clip_from_world math.Mat4
	camera          ?ecs.Entity
	candle          asset.Handle[pbr.StandardMaterial]
	paper           asset.Handle[pbr.StandardMaterial]
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in [with_transmission, without_transmission, without_diffuse] {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'transmission'
				resolution: window.WindowResolution.new(800, 600)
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
		.insert_resource(light.PointLightShadowMap{ size: 2048 })
		.insert_resource(light.GlobalAmbientLight{ brightness: 0 })
		.insert_resource(Probe{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Cycle{}))
	if a.run().is_error() {
		eprintln('transmission exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('transmission: ${err}')
		exit(1)
	}
	println('TRANSMISSION_PASS: the glass refracts the scene, the rest is unchanged, diffuse transmission lights the candle and paper')
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

// environment_map is a two-tone stand-in for Bevy's Pisa maps: a bluish
// sky above, a dim brown ground below, grey-blue sides.
fn environment_map() environment.EnvironmentMap {
	faces := [math.Vec3{0.25, 0.3, 0.4}, math.Vec3{0.25, 0.3, 0.4}, math.Vec3{0.5, 0.65, 0.9},
		math.Vec3{0.12, 0.09, 0.06}, math.Vec3{0.25, 0.3, 0.4}, math.Vec3{0.25, 0.3, 0.4}]
	mut data := []f32{cap: 4 * 4 * 24}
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
	mut meshes := s.meshes.get_mut()
	mut materials := s.materials.get_mut()
	sphere_mesh := meshes.add(mesh.sphere(shape.Sphere{ radius: 0.9 }, mesh.SphereMeshOptions{
		sectors: 64
		stacks:  36
	}))
	cube_mesh := meshes.add(mesh.cuboid(shape.Cuboid{
		half_size: math.Vec3{0.35, 0.35, 0.35}
	}))
	plane_mesh := meshes.add(mesh.plane(shape.Plane3d{ half_size: math.Vec2{1, 1} }, mesh.PlaneMeshOptions{}))
	cylinder_mesh := meshes.add(mesh.cylinder(shape.Cylinder{ radius: 0.5, half_height: 1 },
		mesh.CylinderMeshOptions{
			resolution: 50
		}))
	// Two cubes behind the glass.
	s.commands.spawn(mesh.Mesh3d{cube_mesh})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color: color.srgb(0.9, 0.6, 0.2)
		})})
		.insert(transform.from_xyz(0.25, 0.5, -2).with_rotation(math.quat_from_euler(.xyz,
			1.4, 3.7, 21.3)))
	s.commands.spawn(mesh.Mesh3d{cube_mesh})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color: color.srgb(0.3, 0.6, 0.9)
		})})
		.insert(transform.from_xyz(-0.75, 0.7, -2).with_rotation(math.quat_from_euler(.xyz,
			0.4, 2.3, 4.7)))
	// The candle: diffuse transmission.
	candle := materials.add(pbr.StandardMaterial{
		base_color:           color.srgb(0.9, 0.2, 0.3)
		diffuse_transmission: 0.7
		perceptual_roughness: 0.32
		thickness:            0.2
	})
	s.probe.get_mut().candle = candle
	s.commands.spawn(mesh.Mesh3d{cylinder_mesh})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{candle})
		.insert(transform.from_xyz(-1, 0, 0))
	// The candle's flame.
	white := color.srgb(0.98, 0.92, 0.84).to_linear()
	orange := color.srgb(1, 0.27, 0).to_linear()
	s.commands.spawn(mesh.Mesh3d{sphere_mesh})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			emissive:             color.LinearRgba{white.red * 20 + orange.red * 4, white.green * 20 +
				orange.green * 4, white.blue * 20 + orange.blue * 4, 1}
			diffuse_transmission: 1
		})})
		.insert(transform.from_xyz(-1, 1.15, 0).with_scale(math.Vec3{0.1 / 0.9, 0.2 / 0.9, 0.1 / 0.9}))
		.insert(light.NotShadowCaster{})
	// The glass sphere and the red, green and blue ones.
	for i, tint in [color.color_white, color.srgb(1, 0, 0), color.srgb(0, 1, 0), color.srgb(0, 0, 1)] {
		g := glass_spheres[i]
		s.commands.spawn(mesh.Mesh3d{sphere_mesh})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
				base_color:            tint
				specular_transmission: 0.9
				diffuse_transmission:  1
				thickness:             1.8
				ior:                   1.5
				perceptual_roughness:  0.12
			})})
			.insert(transform.from_xyz(g[0], g[1], g[2]).with_scale(math.Vec3{g[3] / 0.9, g[3] / 0.9, g[3] / 0.9}))
	}
	// The checkerboard.
	black := materials.add(pbr.StandardMaterial{
		base_color:           color.color_black
		reflectance:          0.3
		perceptual_roughness: 0.8
	})
	whites := materials.add(pbr.StandardMaterial{
		base_color:           color.color_white
		reflectance:          0.3
		perceptual_roughness: 0.8
	})
	for x in -3 .. 4 {
		for z in -3 .. 4 {
			s.commands.spawn(mesh.Mesh3d{plane_mesh})
				.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{if (x + z) % 2 == 0 {
					black
				} else {
					whites
				}})
				.insert(transform.from_xyz(f32(x) * 2, -1, f32(z) * 2))
		}
	}
	// The paper: diffuse transmission, shadows on its back lobe too.
	paper := materials.add(pbr.StandardMaterial{
		base_color:           color.color_white
		diffuse_transmission: 0.6
		perceptual_roughness: 0.8
		reflectance:          1
		double_sided:         true
		cull_mode:            .none
	})
	s.probe.get_mut().paper = paper
	s.commands.spawn(mesh.Mesh3d{plane_mesh})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{paper})
		.insert(transform.from_xyz(0, 0.5, -3).with_scale(math.Vec3{2, 1, 1}).with_rotation(math.quat_from_euler(.xyz,
			f32(stdmath.pi / 2), 0, 0)))
		.insert(light.TransmittedShadowReceiver{})
	// The candle's light.
	s.commands.spawn(light.PointLight{
		color:               color.Color(white.mix(orange, 0.2))
		intensity:           4000
		radius:              0.2
		range:               5
		shadow_maps_enabled: true
	})
		.insert(transform.from_xyz(-1, 1.7, 0))
	env := s.environments.get_mut().add(environment_map())
	s.probe.get_mut().camera = s.commands.spawn(camera.Camera3d{})
		.insert(pbr.ScreenSpaceTransmission{})
		.insert(transform.from_xyz(1, 1.8, 7).looking_at(math.Vec3{}, math.vec3_y))
		.insert(render.Tonemapping.tony_mc_mapface)
		.insert(camera.Exposure{ ev100: 6 })
		.insert(environment.EnvironmentMapLight{
			environment_map: env
			intensity:       25
		}).id()
}

// Cycle captures the scene with screen-space transmission, without it,
// then without the candle's and the paper's diffuse transmission.
struct Cycle {
mut:
	commands  ecs.Commands
	frames    ecs.Res[app.FrameCount]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	probe     ecs.ResMut[Probe]
	exit      ecs.MessageWriter[app.AppExit]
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
			s.commands.spawn(render.Screenshot{ path: capture_path(with_transmission) })
		}
		12 {
			s.commands.entity(cam).remove[pbr.ScreenSpaceTransmission]()
		}
		20 {
			s.commands.spawn(render.Screenshot{ path: capture_path(without_transmission) })
		}
		22 {
			s.commands.entity(cam).insert(pbr.ScreenSpaceTransmission{})
			p := s.probe.get()
			mut materials := s.materials.get_mut()
			for h in [p.candle, p.paper] {
				if mut m := materials.get_mut(h.id) {
					m.diffuse_transmission = 0
				}
			}
		}
		30 {
			s.commands.spawn(render.Screenshot{ path: capture_path(without_diffuse) })
		}
		34 {
			s.exit.write(app.AppExit.success())
		}
		else {}
	}
}

fn luminance(p [4]u8) f64 {
	return 0.2126 * f64(p[0]) + 0.7152 * f64(p[1]) + 0.0722 * f64(p[2])
}

// screen returns the pixel position of world point `p`.
fn screen(img &image.Image, m math.Mat4, p math.Vec3) math.Vec2 {
	ndc := m.project_point3(p)
	return math.Vec2{(ndc.x * 0.5 + 0.5) * f32(img.width), (0.5 - ndc.y * 0.5) * f32(img.height)}
}

// Disc is a sphere's screen footprint, slightly enlarged.
struct Disc {
	centre math.Vec2
	radius f32
}

fn sphere_disc(img &image.Image, m math.Mat4, g [4]f32) Disc {
	c := math.Vec3{g[0], g[1], g[2]}
	centre := screen(img, m, c)
	// The silhouette is wider than the projected radius off-axis; 1.25x
	// covers it at this field of view.
	edge := screen(img, m, c + math.Vec3{0, g[3], 0})
	return Disc{centre, f32(stdmath.abs(edge.y - centre.y)) * 1.25}
}

fn (d Disc) contains(x f32, y f32, scale f32) bool {
	dx, dy := x - d.centre.x, y - d.centre.y
	r := d.radius * scale
	return dx * dx + dy * dy <= r * r
}

// region_stats returns the mean and standard deviation of the luminance
// inside `d` scaled by `scale`.
fn region_stats(img &image.Image, d Disc, scale f32) (f64, f64, int) {
	mut sum, mut sum2, mut n := 0.0, 0.0, 0
	for y in 0 .. img.height {
		for x in 0 .. img.width {
			if !d.contains(f32(x) + 0.5, f32(y) + 0.5, scale) {
				continue
			}
			l := luminance(img.pixel_rgba8(x, y))
			sum += l
			sum2 += l * l
			n++
		}
	}
	if n == 0 {
		return 0, 0, 0
	}
	mean := sum / n
	return mean, stdmath.sqrt(stdmath.max(sum2 / n - mean * mean, 0)), n
}

fn mean_abs_diff(a &image.Image, b &image.Image, d Disc) f64 {
	mut sum, mut n := 0.0, 0
	for y in 0 .. a.height {
		for x in 0 .. a.width {
			if d.contains(f32(x) + 0.5, f32(y) + 0.5, 1) {
				sum += stdmath.abs(luminance(a.pixel_rgba8(x, y)) - luminance(b.pixel_rgba8(x, y)))
				n++
			}
		}
	}
	return if n == 0 { 0 } else { sum / n }
}

fn check(p &Probe) ! {
	m := p.clip_from_world
	with := image.decode(os.read_bytes(capture_path(with_transmission))!, .png, false)!
	without := image.decode(os.read_bytes(capture_path(without_transmission))!, .png, false)!
	no_diffuse := image.decode(os.read_bytes(capture_path(without_diffuse))!, .png, false)!
	discs := glass_spheres.map(sphere_disc(&with, m, it))
	// The glass sphere's centre shows the checkerboard and cubes behind it
	// with screen-space transmission (contrast), only the smooth
	// environment without.
	mean_with, sd_with, n := region_stats(&with, discs[0], 0.55)
	mean_without, sd_without, _ := region_stats(&without, discs[0], 0.55)
	if n < 500 {
		return error('the glass sphere covers only ${n} pixels')
	}
	if sd_with < 12 || sd_with < 2 * sd_without {
		return error('the glass shows no scene behind it: luminance deviation ${sd_with:.1} with transmission, ${sd_without:.1} without')
	}
	// Outside the glass, splitting and resuming the main pass changes
	// nothing.
	mut changed, mut outside := 0, 0
	for y in 0 .. with.height {
		for x in 0 .. with.width {
			mut inside := false
			for d in discs {
				if d.contains(f32(x) + 0.5, f32(y) + 0.5, 1) {
					inside = true
					break
				}
			}
			if inside {
				continue
			}
			outside++
			if stdmath.abs(luminance(with.pixel_rgba8(x, y)) - luminance(without.pixel_rgba8(x,
				y))) > 6 {
				changed++
			}
		}
	}
	if changed > outside / 200 {
		return error('${changed} of ${outside} pixels outside the glass changed with screen-space transmission')
	}
	// Diffuse transmission: the candle's front and the paper change when
	// it is turned off (less diffuse reflection, no transmitted lobe).
	candle := Disc{screen(&with, m, math.Vec3{-1, 0.2, 0.5}), 8}
	// The paper's upper-left corner (it spans x -2..2, y -0.5..1.5),
	// above the candle and left of the blue cube.
	paper := Disc{screen(&with, m, math.Vec3{-1.7, 1.3, -2.99}), 8}
	candle_diff := mean_abs_diff(&with, &no_diffuse, candle)
	paper_diff := mean_abs_diff(&with, &no_diffuse, paper)
	if candle_diff < 4 || paper_diff < 2 {
		return error('diffuse transmission changes the candle by ${candle_diff:.1} and the paper by ${paper_diff:.1}')
	}
	// The R, G, B spheres tint what they refract.
	for i, channel in [0, 1, 2] {
		d := discs[i + 1]
		mut sums := [3]f64{}
		for y in 0 .. with.height {
			for x in 0 .. with.width {
				if d.contains(f32(x) + 0.5, f32(y) + 0.5, 0.5) {
					px := with.pixel_rgba8(x, y)
					for c in 0 .. 3 {
						sums[c] += f64(px[c])
					}
				}
			}
		}
		for c in 0 .. 3 {
			if c != channel && sums[channel] < sums[c] {
				return error('glass sphere ${i + 1} is not tinted by channel ${channel}: ${sums}')
			}
		}
	}
	println('glass: mean ${mean_with:.1} deviation ${sd_with:.1} with transmission, mean ${mean_without:.1} deviation ${sd_without:.1} without; ${changed} of ${outside} pixels outside changed; candle ${candle_diff:.1}, paper ${paper_diff:.1}')
}
