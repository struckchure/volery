// volumetric_fog (Bevy's `examples/3d/volumetric_fog.rs`): a room filled
// with a large fog volume, lit by three volumetric, shadowed lights: a
// directional light falling through roof slats (light shafts), a red point
// light and a spot light. Bevy toggles the point and spot lights'
// `VolumetricLight` with P and L; this port captures all three, then each
// with one light's `VolumetricLight` removed, and checks that each light
// adds its own scattering (the point light's red), and that the slats cut
// the directional light into shafts. Simplified from Bevy: a stand-in room
// (floor, back wall, slatted roof, two crates) instead of the
// VolumetricFogExample glTF, a plain clear colour instead of the KTX2
// skybox; the lights do not move and there are no keys.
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

const capture_dir = 'build/volumetric_fog'
const all_lights = 'all'
const no_point = 'no_point'
const no_spot = 'no_spot'
const no_sun = 'no_sun'
const no_fog = 'no_fog'

const point_position = math.Vec3{-0.4, 1.9, 1.0}

struct Probe {
mut:
	clip_from_world math.Mat4
	point           ?ecs.Entity
	spot            ?ecs.Entity
	sun             ?ecs.Entity
	volume          ?ecs.Entity
	// gl41_msaa is set on GL 4.1, where multisampled depth cannot be bound
	// and the fog is off with Bevy's default MSAA.
	gl41_msaa bool
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in [all_lights, no_point, no_spot, no_sun, no_fog] {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'volumetric_fog'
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
		eprintln('volumetric_fog exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('volumetric_fog: ${err}')
		exit(1)
	}
	println('VOLUMETRIC_FOG_PASS: directional shafts, point and spot lights scatter in the fog')
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	probe     ecs.ResMut[Probe]
}

fn (mut s Setup) box(half math.Vec3, at math.Vec3, material asset.Handle[pbr.StandardMaterial]) {
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{
		half_size: half
	}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{material})
		.insert(transform.from_xyz(at.x, at.y, at.z))
}

fn (mut s Setup) run() ! {
	stone := s.materials.get_mut().add(pbr.StandardMaterial{
		base_color:           color.srgb(0.5, 0.48, 0.45)
		perceptual_roughness: 0.9
	})
	wood := s.materials.get_mut().add(pbr.StandardMaterial{
		base_color:           color.srgb(0.35, 0.22, 0.12)
		perceptual_roughness: 0.8
	})
	// The room: floor, back wall, a slatted roof and two crates.
	s.box(math.Vec3{6, 0.05, 6}, math.Vec3{-1, -0.05, 0}, stone)
	s.box(math.Vec3{6, 2.5, 0.1}, math.Vec3{-1, 2.5, -4}, stone)
	for i in 0 .. 6 {
		s.box(math.Vec3{6, 0.05, 0.3}, math.Vec3{-1, 4, -3.5 + f32(i) * 1.2}, wood)
	}
	s.box(math.Vec3{0.4, 0.4, 0.4}, math.Vec3{-2.8, 0.4, -1.5}, wood)
	s.box(math.Vec3{0.3, 0.3, 0.3}, math.Vec3{0.2, 0.3, -2.2}, wood)
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(-1.7, 1.5, 4.5).looking_at(math.Vec3{-1.5, 1.7, 3.5}, math.vec3_y))
		.insert(render.Tonemapping.tony_mc_mapface)
		.insert(post_process.Bloom{ enabled: true })
		.insert(camera.Camera{ clear_color: camera.clear_custom(color.srgb(0.02, 0.02, 0.02)) })
		.insert(light.VolumetricFog{
			// This value is explicitly set to 0 since we have no environment
			// map light.
			ambient_intensity: 0
		})
	// The sun through the slats (Bevy's glTF light, made volumetric and
	// shadowed by `tweak_scene`).
	s.probe.get_mut().sun = s.commands.spawn(light.DirectionalLight{
		shadow_maps_enabled: true
		illuminance:         10000
	})
		.insert(transform.from_xyz(1, 4, 1).looking_at(math.Vec3{-1, 0, -1}, math.vec3_y))
		.insert(light.VolumetricLight{}).id()
	// Add the point light.
	s.probe.get_mut().point = s.commands.spawn(light.PointLight{
		shadow_maps_enabled: true
		range:               150
		color:               color.srgb(1, 0, 0)
		intensity:           10_000
	})
		.insert(transform.from_xyz(point_position.x, point_position.y, point_position.z))
		.insert(light.VolumetricLight{}).id()
	// Add the spot light.
	s.probe.get_mut().spot = s.commands.spawn(light.SpotLight{
		intensity:           50_000 // lumens
		color:               color.color_white
		shadow_maps_enabled: true
		inner_angle:         0.76
		outer_angle:         0.94
	})
		.insert(transform.from_xyz(-1.8, 3.9, -2.7).looking_at(math.Vec3{}, math.vec3_y))
		.insert(light.VolumetricLight{}).id()
	// Add the fog volume.
	s.probe.get_mut().volume = s.commands.spawn(light.FogVolume{})
		.insert(transform.Transform{
			scale: math.Vec3{35, 35, 35}
		}).id()
}

// Cycle captures all lights, then turns off the point light's and the
// spot light's scattering in turn (Bevy's P and L keys), then the fog.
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
			ctx := render.context()
			v := ctx.views[0]
			s.probe.get_mut().clip_from_world = v.clip_from_view.mul_mat4(v.world_from_view.inverse())
			if dialect := ctx.shader_dialect() {
				s.probe.get_mut().gl41_msaa = dialect == .glsl410 && v.msaa > 1
			}
			s.commands.spawn(render.Screenshot{ path: capture_path(all_lights) })
		}
		12 {
			if e := p.point {
				s.commands.entity(e).remove[light.VolumetricLight]()
			}
		}
		20 {
			s.commands.spawn(render.Screenshot{ path: capture_path(no_point) })
		}
		22 {
			if e := p.point {
				s.commands.entity(e).insert(light.VolumetricLight{})
			}
			if e := p.spot {
				s.commands.entity(e).remove[light.VolumetricLight]()
			}
		}
		30 {
			s.commands.spawn(render.Screenshot{ path: capture_path(no_spot) })
		}
		32 {
			if e := p.spot {
				s.commands.entity(e).insert(light.VolumetricLight{})
			}
			if e := p.sun {
				s.commands.entity(e).remove[light.VolumetricLight]()
			}
		}
		40 {
			s.commands.spawn(render.Screenshot{ path: capture_path(no_sun) })
		}
		42 {
			if e := p.volume {
				s.commands.entity(e).despawn()
			}
		}
		50 {
			s.commands.spawn(render.Screenshot{ path: capture_path(no_fog) })
		}
		54 {
			s.exit.write(app.AppExit.success())
		}
		else {}
	}
}

// Diff sums the change between two captures over the whole image.
struct Diff {
	red     f64 // mean red change
	green   f64 // mean green change
	changed int // pixels that changed by more than 2 in any channel
}

fn diff(a &image.Image, b &image.Image) Diff {
	mut r, mut g := 0.0, 0.0
	mut changed := 0
	for y in 0 .. a.height {
		for x in 0 .. a.width {
			pa := a.pixel_rgba8(x, y)
			pb := b.pixel_rgba8(x, y)
			r += f64(pa[0]) - f64(pb[0])
			g += f64(pa[1]) - f64(pb[1])
			for c in 0 .. 3 {
				if stdmath.abs(int(pa[c]) - int(pb[c])) > 2 {
					changed++
					break
				}
			}
		}
	}
	n := f64(a.width * a.height)
	return Diff{r / n, g / n, changed}
}

fn load(name string) !image.Image {
	return image.decode(os.read_bytes(capture_path(name))!, .png, false)!
}

// shafts counts the bands of the sun's scattering down the middle column
// (all lights against the capture without the sun's `VolumetricLight`):
// the slats' shadows alternate lit and dark fog.
fn shafts(a &image.Image, b &image.Image) (int, f64) {
	x := a.width / 2
	mut values := []f64{}
	for y in 0 .. a.height {
		pa := a.pixel_rgba8(x, y)
		pb := b.pixel_rgba8(x, y)
		values << luminance(pa) - luminance(pb)
	}
	mut sorted := values.clone()
	sorted.sort()
	lo, hi := sorted[values.len / 10], sorted[values.len * 9 / 10]
	mid := (lo + hi) / 2
	mut bands := 0
	mut above := values[0] > mid
	for v in values {
		if (v > mid) != above && stdmath.abs(v - mid) > 0.2 * (hi - lo) {
			above = v > mid
			bands++
		}
	}
	return bands, hi - lo
}

fn luminance(p [4]u8) f64 {
	return 0.2126 * f64(p[0]) + 0.7152 * f64(p[1]) + 0.0722 * f64(p[2])
}

fn check(p &Probe) ! {
	all := load(all_lights)!
	without_point := load(no_point)!
	without_spot := load(no_spot)!
	without_fog := load(no_fog)!
	point := diff(&all, &without_point)
	spot := diff(&all, &without_spot)
	fog := diff(&all, &without_fog)
	println('point light scattering: red +${point.red:.2}, green +${point.green:.2}, ${point.changed} pixels; spot light: red +${spot.red:.2}, green +${spot.green:.2}, ${spot.changed} pixels; whole fog: ${fog.changed} pixels')
	if p.gl41_msaa {
		if fog.changed != 0 || point.changed != 0 || spot.changed != 0 {
			return error('the fog should be off on GL 4.1 with MSAA')
		}
		println('GL 4.1 with MSAA: the fog is off, as expected')
		return
	}
	if point.changed < 1000 || point.red < 1 || point.red < 4 * stdmath.abs(point.green) {
		return error('the point light should add red scattering')
	}
	if spot.changed < 1000 || spot.green < 0.5 {
		return error('the spot light should add white scattering')
	}
	without_sun := load(no_sun)!
	sun := diff(&all, &without_sun)
	bands, contrast := shafts(&all, &without_sun)
	println('sun scattering: green +${sun.green:.2}, ${sun.changed} pixels; ${bands} band edges down the middle (contrast ${contrast:.1})')
	if sun.changed < 1000 || sun.green < 0.5 {
		return error('the sun should scatter in the fog')
	}
	if bands < 4 || contrast < 5 {
		return error('the slats should cut the sun into shafts: ${bands} band edges, contrast ${contrast:.1}')
	}
}
