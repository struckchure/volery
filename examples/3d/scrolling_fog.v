// scrolling_fog (Bevy's `examples/3d/scrolling_fog.rs`): a large fog volume
// with a repeating 3D noise density scrolled through its volume each frame
// (`density_texture_offset`), lit by a volumetric directional light that a
// pillar shadows, seen with TAA, bloom and jittered raymarching from inside
// the volume. Bounded run: it captures the fog twice a second apart and
// once with the volume despawned, and checks that the fog brightens the
// view and that scrolling moves it. Simplified from Bevy: a generated
// tileable value noise (64³) instead of the fog_noise KTX2 volume, and a
// 2048 shadow map (Volery's portable limit) instead of 4096.
import math as stdmath
import os
import volery
import volery.pkg.anti_alias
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
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.window

const capture_dir = 'build/scrolling_fog'
const first = 'fog_a'
const second = 'fog_b'
const without_fog = 'no_fog'
const noise_size = 64
// The noise's lattice period, in cells; it divides the texture size so the
// noise tiles.
const noise_period = 8

struct Probe {
mut:
	volume ?ecs.Entity
	noise  ?asset.StrongHandle[image.Image]
	// first_at is when the first capture was asked for, in seconds, and
	// second_frame the frame of the second one (0 until then).
	first_at     f32
	second_frame u32
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in [first, second, without_fog] {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'Scrolling Fog'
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
		.insert_resource(
		// Bevy's 4096, capped at Volery's portable 2048.
		light.DirectionalLightShadowMap{ size: 2048 })
		.insert_resource(Probe{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(ScrollFog{}))
		.add_systems(app.update, ecs.system(Cycle{}))
	if a.run().is_error() {
		eprintln('scrolling_fog exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check() or {
		eprintln('scrolling_fog: ${err}')
		exit(1)
	}
	println('SCROLLING_FOG_PASS: the noise fog lights the view and scrolls')
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

fn lattice(x int, y int, z int) f32 {
	// A hash of the wrapped lattice point.
	mut h := u32(x % noise_period) * 73856093 ^ u32(y % noise_period) * 19349663 ^ u32(z % noise_period) * 83492791
	h = (h ^ (h >> 13)) * 1274126177
	h ^= h >> 16
	return f32(h & 0xffff) / 65535
}

fn smooth(t f32) f32 {
	return t * t * (3 - 2 * t)
}

// noise is a tileable 3D value noise in R8 with a repeating, linearly
// filtered sampler (Bevy's example loads its noise with these settings).
fn noise() image.Image {
	n := noise_size
	cell := f32(n) / noise_period
	mut img := image.Image.new_3d(u32(n), u32(n), u32(n), .r8_unorm)
	img.sampler = image.ImageSampler{
		is_default: false
		descriptor: image.ImageSamplerDescriptor{
			address_mode_u: .repeat
			address_mode_v: .repeat
			address_mode_w: .repeat
			mag_filter:     .linear
			min_filter:     .linear
			mipmap_filter:  .linear
		}
	}
	for z in 0 .. n {
		for y in 0 .. n {
			for x in 0 .. n {
				px, py, pz := f32(x) / cell, f32(y) / cell, f32(z) / cell
				ix, iy, iz := int(px), int(py), int(pz)
				fx, fy, fz := smooth(px - ix), smooth(py - iy), smooth(pz - iz)
				mut v := f32(0)
				for c in 0 .. 8 {
					dx, dy, dz := c & 1, (c >> 1) & 1, (c >> 2) & 1
					w := (if dx == 1 { fx } else { 1 - fx }) * (if dy == 1 { fy } else { 1 - fy }) * (if dz == 1 {
						fz
					} else {
						1 - fz
					})
					v += w * lattice(ix + dx, iy + dy, iz + dz)
				}
				img.data[(z * n + y) * n + x] = u8(stdmath.clamp(v, f32(0), f32(1)) * 255)
			}
		}
	}
	return img
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	images    ecs.ResMut[asset.Assets[image.Image]]
	probe     ecs.ResMut[Probe]
}

fn (mut s Setup) run() ! {
	mut meshes := s.meshes.get_mut()
	mut materials := s.materials.get_mut()
	// Spawn camera with temporal anti-aliasing and a VolumetricFog
	// configuration.
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(0, 2, 0).looking_at(math.Vec3{-5, 3.5, -6}, math.vec3_y))
		.insert(render.Msaa.off)
		.insert(anti_alias.TemporalAntiAliasing{})
		.insert(post_process.Bloom{ enabled: true })
		.insert(light.VolumetricFog{
			ambient_intensity: 0
			jitter:            0.5
		})
	// Spawn a directional light shining at the camera with the
	// VolumetricLight component.
	s.commands.spawn(light.DirectionalLight{
		shadow_maps_enabled: true
	})
		.insert(transform.from_xyz(-5, 5, -7).looking_at(math.Vec3{}, math.vec3_y))
		.insert(light.VolumetricLight{})
	// Spawn ground mesh.
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.cuboid(shape.Cuboid{
		half_size: math.Vec3{32, 0.5, 32}
	}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color:           color.color_black
			perceptual_roughness: 1
		})})
		.insert(transform.from_xyz(0, -0.5, 0))
	// Spawn pillar standing between the camera and the sun.
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.cuboid(shape.Cuboid{
		half_size: math.Vec3{1, 4.5, 1}
	}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color: color.color_black
		})})
		.insert(transform.from_xyz(-10, 4.5, -11))
	// Load a repeating 3d noise texture (generated here).
	mut images := s.images.get_mut()
	handle := images.add(noise())
	s.probe.get_mut().noise = images.retain(handle)!
	// Spawn a FogVolume and use the repeating noise texture as its density
	// texture.
	s.probe.get_mut().volume = s.commands.spawn(light.FogVolume{
		density_texture: handle
		density_factor:  0.05
	})
		.insert(transform.Transform{
			translation: math.Vec3{0, 32, 0}
			scale:       math.Vec3{64, 64, 64}
		}).id()
}

struct FogItem {
mut:
	fog &light.FogVolume
}

// ScrollFog moves the fog density texture offset every frame (Bevy's
// `scroll_fog`).
struct ScrollFog {
	clock ecs.Res[vtime.Time[vtime.Empty]]
mut:
	q ecs.Query[FogItem]
}

fn (mut s ScrollFog) run() ! {
	dt := s.clock.get().delta_secs()
	for mut item in s.q.iter_mut() {
		item.fog.density_texture_offset = item.fog.density_texture_offset + math.Vec3{0, 0, 0.04 * dt}
	}
}

// Cycle captures the fog a second apart, then without the volume. The gap
// is measured by the clock, as the scrolling is: a count of frames would
// make it depend on the frame rate.
struct Cycle {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	clock    ecs.Res[vtime.Time[vtime.Empty]]
	probe    ecs.ResMut[Probe]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Cycle) run() ! {
	if sdl.interactive() {
		return
	}
	frame := s.frames.get().count
	now := s.clock.get().elapsed_secs()
	mut probe := s.probe.get_mut()
	if frame == 30 {
		s.commands.spawn(render.Screenshot{ path: capture_path(first) })
		probe.first_at = now
		return
	}
	if frame < 30 {
		return
	}
	if probe.second_frame == 0 {
		if now - probe.first_at >= 1 {
			s.commands.spawn(render.Screenshot{ path: capture_path(second) })
			probe.second_frame = frame
		}
		return
	}
	match frame - probe.second_frame {
		2 {
			if e := probe.volume {
				s.commands.entity(e).despawn()
			}
		}
		30 {
			s.commands.spawn(render.Screenshot{ path: capture_path(without_fog) })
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

fn mean_luminance(img &image.Image) f64 {
	mut sum := 0.0
	for y in 0 .. img.height {
		for x in 0 .. img.width {
			sum += luminance(img.pixel_rgba8(x, y))
		}
	}
	return sum / f64(img.width * img.height)
}

fn check() ! {
	a := image.decode(os.read_bytes(capture_path(first))!, .png, false)!
	b := image.decode(os.read_bytes(capture_path(second))!, .png, false)!
	c := image.decode(os.read_bytes(capture_path(without_fog))!, .png, false)!
	mut moved := 0.0
	for y in 0 .. a.height {
		for x in 0 .. a.width {
			moved += stdmath.abs(luminance(a.pixel_rgba8(x, y)) - luminance(b.pixel_rgba8(x, y)))
		}
	}
	moved /= f64(a.width * a.height)
	la, lb, lc := mean_luminance(&a), mean_luminance(&b), mean_luminance(&c)
	println('mean luminance: fog ${la:.1} and ${lb:.1} a second later, ${lc:.1} without the volume; scrolling moves ${moved:.2} a pixel')
	if la - lc < 10 || lb - lc < 10 {
		return error('the fog should brighten the view: ${la:.1} / ${lb:.1} against ${lc:.1}')
	}
	if moved < 0.5 {
		return error('the fog did not scroll: ${moved:.2} a pixel')
	}
}
