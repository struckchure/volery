// atmospheric_fog (Bevy's `examples/3d/atmospheric_fog.rs`): atmospheric
// distance fog over a mountain landscape: `DistanceFog` with the
// atmospheric falloff built from a visibility distance and extinction and
// inscattering colours, and a directional light colour that makes the fog
// glow towards the sun.
//
// Keys as Bevy's: Space toggles the fog, S the directional light's
// influence on it.
//
// Simplified from Bevy: a generated height field stands in for the
// Mountains glTF (not in the repository), and there is no help text.
//
// Bounded run: it captures the scene with the fog, without the directional
// light influence and without fog, and checks that the fog tints the sky and
// the far mountains blue and leaves the near ground almost alone, and that
// the directional light brightens the fog towards the sun.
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

const capture_dir = 'build/atmospheric_fog'

const camera_position = math.Vec3{-1, 0.1, 1}

// The sun shines along this direction (Bevy's light looks at it from the
// origin).
const sun_direction = math.Vec3{-0.15, -0.05, 0.25}

struct Probe {
mut:
	camera          ecs.Entity
	clip_from_world math.Mat4
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in ['fog', 'no_directional', 'no_fog'] {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'atmospheric_fog'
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
	a.add_systems(app.startup, ecs.system(SetupCameraFog{}))
		.add_systems(app.startup, ecs.system(SetupTerrainScene{}))
		.add_systems(app.update, ecs.system(ToggleSystem{}))
		.add_systems(app.update, ecs.system(SelfCheck{}))
	if a.run().is_error() {
		eprintln('atmospheric_fog exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('atmospheric_fog: ${err}')
		exit(1)
	}
	println('ATMOSPHERIC_FOG_PASS: the fog tints the sky and far mountains, spares the near ground and glows towards the sun')
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

// fog is the example's fog with the given strengths (Bevy toggles the two
// colours' alphas).
fn fog(alpha f32, directional_alpha f32) environment.DistanceFog {
	return environment.DistanceFog{
		// The falloff: objects keep at least 5% contrast up to 15 world
		// units; the extinction colour is what is left after the air absorbs
		// light, the inscattering colour the light gained from the sun.
		...environment.DistanceFog.from_visibility_colors(15, color.srgb(0.35, 0.5, 0.66),
			color.srgb(0.8, 0.844, 1.0))
		color:                      color.srgba(0.35, 0.48, 0.66, alpha)
		directional_light_color:    color.srgba(1.0, 0.95, 0.85, directional_alpha)
		directional_light_exponent: 30
	}
}

struct SetupCameraFog {
mut:
	commands ecs.Commands
	probe    ecs.ResMut[Probe]
}

fn (mut s SetupCameraFog) run() ! {
	cam := s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(camera_position.x, camera_position.y, camera_position.z).looking_at(math.Vec3{},
			math.vec3_y))
		.insert(fog(1, 0.5))
		.id()
	s.probe.get_mut().camera = cam
}

// terrain_height is the stand-in landscape (units are kilometres, as the
// Bevy model's): ridges that rise away from a flat patch around the camera.
fn terrain_height(x f32, z f32) f32 {
	ridges := stdmath.abs(stdmath.sin(x * 1.3 + stdmath.cos(z * 0.9) * 1.1)) * 0.32 +
		stdmath.abs(stdmath.sin(z * 1.7 + x * 0.6)) * 0.2 + stdmath.sin(x * 4.1) * stdmath.cos(z * 3.7) * 0.04
	dx := x - camera_position.x
	dz := z - camera_position.z
	away := stdmath.sqrt(dx * dx + dz * dz)
	rise := stdmath.min(stdmath.max((away - 0.5) / 5.0, 0), 1)
	return f32(ridges * rise * (2 - rise) - 0.02)
}

// terrain_mesh is an `n` x `n` grid of the height field over 16 x 16 km.
fn terrain_mesh() mesh.Mesh {
	n := 160
	half := f32(8)
	mut positions := [][3]f32{cap: n * n}
	mut uvs := [][2]f32{cap: n * n}
	for j in 0 .. n {
		for i in 0 .. n {
			x := (f32(i) / f32(n - 1) * 2 - 1) * half
			z := (f32(j) / f32(n - 1) * 2 - 1) * half
			positions << [x, terrain_height(x, z), z]!
			uvs << [f32(i) / f32(n - 1), f32(j) / f32(n - 1)]!
		}
	}
	mut indices := []u32{cap: (n - 1) * (n - 1) * 6}
	for j in 0 .. n - 1 {
		for i in 0 .. n - 1 {
			a := u32(j * n + i)
			b := a + 1
			c := a + u32(n)
			d := c + 1
			indices << [a, c, b, b, c, d]
		}
	}
	mut m := mesh.Mesh.new(.triangle_list, image.RenderAssetUsages{})
	m.insert_attribute(mesh.attribute_position, mesh.float32x3(positions))
	m.insert_attribute(mesh.attribute_uv_0, mesh.float32x2(uvs))
	m.insert_indices(mesh.indices_u32(indices))
	m.compute_smooth_normals()
	return m
}

struct SetupTerrainScene {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
}

fn (mut s SetupTerrainScene) run() ! {
	// Sun, with a cascade shadow map scaled for this scene (the defaults
	// are too large: mesh units are kilometres).
	s.commands.spawn(light.DirectionalLight{
		color:               color.srgb(0.98, 0.95, 0.82)
		shadow_maps_enabled: true
	})
		.insert(transform.from_xyz(0, 0, 0).looking_at(sun_direction, math.vec3_y))
		.insert(light.CascadeShadowConfig{
			first_cascade_far_bound: 0.3
			maximum_distance:        3
		})

	// Terrain
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(terrain_mesh())})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color:           color.srgb(0.45, 0.4, 0.33)
			perceptual_roughness: 0.9
		})})

	// Sky
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{
		half_size: math.Vec3{1, 0.5, 0.5}
	}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.srgb_u8(0x88, 0x88, 0x88)
			unlit:      true
			cull_mode:  .none
		})})
		.insert(transform.from_scale(math.Vec3{20, 20, 20}))
		.insert(light.NotShadowCaster{})
}

struct FogItem {
	fog &environment.DistanceFog
}

// ToggleSystem is Bevy's `toggle_system`.
struct ToggleSystem {
	keys  ecs.Res[input.ButtonInput[input.KeyCode]]
	probe ecs.Res[Probe]
mut:
	commands ecs.Commands
	fogs     ecs.Query[FogItem]
}

fn (mut s ToggleSystem) run() ! {
	k := s.keys.get()
	for item in s.fogs.iter() {
		mut alpha := item.fog.color.alpha()
		mut directional_alpha := item.fog.directional_light_color.alpha()
		if k.just_pressed(.space) {
			alpha = 1 - alpha
		}
		if k.just_pressed(.key_s) {
			directional_alpha = 0.5 - directional_alpha
		}
		if alpha != item.fog.color.alpha()
			|| directional_alpha != item.fog.directional_light_color.alpha() {
			s.commands.entity(s.probe.get().camera).insert(fog(alpha, directional_alpha))
		}
	}
}

// SelfCheck captures the fog, then the fog without the directional light's
// influence, then no fog (in place of the keys).
struct SelfCheck {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	probe    ecs.ResMut[Probe]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s SelfCheck) run() ! {
	if sdl.interactive() {
		return
	}
	cam := s.probe.get().camera
	match s.frames.get().count {
		12 {
			v := render.context().views[0]
			s.probe.get_mut().clip_from_world = v.clip_from_view.mul_mat4(v.world_from_view.inverse())
			s.commands.spawn(render.Screenshot{ path: capture_path('fog') })
		}
		14 {
			s.commands.entity(cam).insert(fog(1, 0))
		}
		20 {
			s.commands.spawn(render.Screenshot{ path: capture_path('no_directional') })
		}
		22 {
			s.commands.entity(cam).insert(fog(0, 0))
		}
		28 {
			s.commands.spawn(render.Screenshot{ path: capture_path('no_fog') })
		}
		32 {
			s.exit.write(app.AppExit.success())
		}
		else {}
	}
}

// mean is the mean colour of the rows `from..to` (fractions of the height).
fn mean(img &image.Image, from f32, to f32) [3]f64 {
	mut sum := [3]f64{}
	mut n := 0
	for y in u32(from * f32(img.height)) .. u32(to * f32(img.height)) {
		for x in 0 .. img.width {
			p := img.pixel_rgba8(x, y)
			for c in 0 .. 3 {
				sum[c] += f64(p[c])
			}
			n++
		}
	}
	return [sum[0] / n, sum[1] / n, sum[2] / n]!
}

// change is the mean difference per channel between two captures over rows.
fn change(a &image.Image, b &image.Image, from f32, to f32) f64 {
	mut sum := f64(0)
	mut n := 0
	for y in u32(from * f32(a.height)) .. u32(to * f32(a.height)) {
		for x in 0 .. a.width {
			p := a.pixel_rgba8(x, y)
			q := b.pixel_rgba8(x, y)
			for c in 0 .. 3 {
				sum += stdmath.abs(f64(p[c]) - f64(q[c]))
			}
			n += 3
		}
	}
	return sum / n
}

fn luma(p [4]u8) f64 {
	return 0.2126 * f64(p[0]) + 0.7152 * f64(p[1]) + 0.0722 * f64(p[2])
}

// sky_glow is how much brighter `a` is than `b` in the top rows, over a
// tenth of the width starting at fraction `u`.
fn sky_glow(a &image.Image, b &image.Image, u f32) f64 {
	mut sum := f64(0)
	mut n := 0
	for y in 0 .. a.height / 12 {
		for x in u32(u * f32(a.width)) .. u32((u + 0.1) * f32(a.width)) {
			sum += luma(a.pixel_rgba8(x, y)) - luma(b.pixel_rgba8(x, y))
			n++
		}
	}
	return sum / n
}

fn check(p &Probe) ! {
	with_fog := image.decode(os.read_bytes(capture_path('fog'))!, .png, false)!
	no_directional := image.decode(os.read_bytes(capture_path('no_directional'))!, .png, false)!
	no_fog := image.decode(os.read_bytes(capture_path('no_fog'))!, .png, false)!
	// The sky (the top rows) is grey without fog and takes the fog's blue.
	sky_plain := mean(&no_fog, 0, 0.08)
	sky := mean(&no_directional, 0, 0.08)
	if stdmath.abs(sky_plain[2] - sky_plain[0]) > 8 {
		return error('the sky without fog is ${sky_plain}, want grey')
	}
	if sky[2] < sky[0] + 20 {
		return error('the fogged sky is ${sky}, want it blue')
	}
	// The near ground (the bottom rows) changes far less than the distance
	// (the band under the sky).
	near := change(&no_directional, &no_fog, 0.92, 1)
	far := change(&no_directional, &no_fog, 0.3, 0.45)
	if far < 12 || near * 2 > far {
		return error('fog changed the near ground by ${near:.1f} and the distance by ${far:.1f}')
	}
	// The directional light brightens the fog towards the sun: the sky over
	// the sun's direction far more than the sky at the far side.
	to_sun := sun_direction.mul_scalar(-1).normalize()
	ndc := p.clip_from_world.project_point3(camera_position + to_sun.mul_scalar(5))
	if ndc.x < -0.8 || ndc.x > 0.8 || ndc.y < -1 || ndc.y > 1 {
		return error('the sun direction is off screen (${ndc})')
	}
	sun_u := ndc.x * 0.5 + 0.5
	far_u := if sun_u < 0.5 { f32(0.9) } else { f32(0) }
	glow := sky_glow(&with_fog, &no_directional, sun_u - 0.05)
	away := sky_glow(&with_fog, &no_directional, far_u)
	println('atmospheric_fog: sky ${sky_plain} -> ${sky}; fog changes near ${near:.1f}, far ${far:.1f}; sun glow +${glow:.1f} over the sun, +${away:.1f} at the far side')
	if glow < 10 || away > glow / 2 {
		return error('the directional light adds ${glow:.1f} towards the sun and ${away:.1f} away from it')
	}
}
