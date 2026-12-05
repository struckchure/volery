// fog_volumes (Bevy's `examples/3d/fog_volumes.rs`): a fog volume shaped by
// a 3D density texture, lit by a volumetric directional light, seen by a
// camera with `light.VolumetricFog`. Bounded run: it captures the fog, then
// the scene with the volume despawned, and checks that the fog lights the
// shape inside the volume's cube and leaves the cube's empty corners and
// everything outside the cube untouched. Simplified from Bevy: a generated
// density (a bunny-like body, head and two ears built from spheres, 64³)
// instead of the bunny KTX2 volume; the camera does not orbit.
import math as stdmath
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.environment_render
import volery.pkg.image
import volery.pkg.input
import volery.pkg.light
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.transform
import volery.pkg.window

const capture_dir = 'build/fog_volumes'
const with_fog = 'fog'
const without_fog = 'no_fog'
const density_size = 64

// The density's blobs, in the volume's UVW space (0..1): centre, radius.
const blobs = [math.Vec4{0.5, 0.33, 0.5, 0.26}, math.Vec4{0.5, 0.62, 0.36, 0.15},
	math.Vec4{0.44, 0.82, 0.38, 0.06}, math.Vec4{0.56, 0.82, 0.38, 0.06}]!

struct Probe {
mut:
	clip_from_world math.Mat4
	volume          ?ecs.Entity
	density         ?asset.StrongHandle[image.Image]
	// gl41_msaa is set on GL 4.1, where multisampled depth cannot be bound
	// and the fog is off with Bevy's default MSAA.
	gl41_msaa bool
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in [with_fog, without_fog] {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'Fog Volumes'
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
		eprintln('fog_volumes exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('fog_volumes: ${err}')
		exit(1)
	}
	println('FOG_VOLUMES_PASS: the density texture shapes the lit fog inside its volume')
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

// density_at is the stand-in volume's density at a UVW point: 1 inside a
// blob, fading over its outer fifth.
fn density_at(p math.Vec3) f32 {
	mut d := f32(0)
	for b in blobs {
		r := b.w
		dist := p.distance(math.Vec3{b.x, b.y, b.z})
		t := f32((r - dist) / (0.2 * r))
		d = if t > d { t } else { d }
	}
	return if d > 1 { f32(1) } else { d }
}

// density is the generated 64³ R8 density texture, linearly filtered.
fn density() image.Image {
	n := density_size
	mut img := image.Image.new_3d(u32(n), u32(n), u32(n), .r8_unorm)
	img.sampler = image.ImageSampler{
		is_default: false
		descriptor: image.ImageSamplerDescriptor{
			mag_filter: .linear
			min_filter: .linear
		}
	}
	for z in 0 .. n {
		for y in 0 .. n {
			for x in 0 .. n {
				p := math.Vec3{(f32(x) + 0.5) / n, (f32(y) + 0.5) / n, (f32(z) + 0.5) / n}
				img.data[(z * n + y) * n + x] = u8(density_at(p) * 255)
			}
		}
	}
	return img
}

struct Setup {
mut:
	commands ecs.Commands
	images   ecs.ResMut[asset.Assets[image.Image]]
	probe    ecs.ResMut[Probe]
}

fn (mut s Setup) run() ! {
	mut images := s.images.get_mut()
	handle := images.add(density())
	// Keep the texture alive while the component holds its handle.
	s.probe.get_mut().density = images.retain(handle)!
	// Spawn the fog volume.
	s.probe.get_mut().volume = s.commands.spawn(light.FogVolume{
		density_texture: handle
		density_factor:  1
		scattering:      1
	})
		.insert(transform.from_xyz(0, 0.5, 0)).id()
	// Spawn a bright directional light that illuminates the fog well.
	s.commands.spawn(light.DirectionalLight{
		shadow_maps_enabled: true
		illuminance:         32000
	})
		.insert(transform.from_xyz(1, 1, -0.3).looking_at(math.Vec3{0, 0.5, 0}, math.vec3_y))
		.insert(light.VolumetricLight{})
	// Spawn a camera.
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(-0.75, 1, 2).looking_at(math.Vec3{}, math.vec3_y))
		.insert(render.Hdr{})
		.insert(light.VolumetricFog{
			step_count:        64
			ambient_intensity: 0
		})
}

// Cycle captures with the fog volume, then without it.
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
				s.probe.get_mut().gl41_msaa = dialect == .glsl410 && v.msaa > 1
			}
			s.commands.spawn(render.Screenshot{ path: capture_path(with_fog) })
		}
		12 {
			if e := s.probe.get().volume {
				s.commands.entity(e).despawn()
			}
		}
		20 {
			s.commands.spawn(render.Screenshot{ path: capture_path(without_fog) })
		}
		24 {
			s.exit.write(app.AppExit.success())
		}
		else {}
	}
}

fn luminance(p [4]u8) f64 {
	return 0.2126 * f64(p[0]) + 0.7152 * f64(p[1]) + 0.0722 * f64(p[2])
}

// project returns a world point's pixel position.
fn project(m math.Mat4, p math.Vec3, w u32, h u32) (f32, f32) {
	c := m.project_point3(p)
	return (c.x * 0.5 + 0.5) * f32(w), (0.5 - c.y * 0.5) * f32(h)
}

// mean_change is the mean luminance change in a small square around a
// world point.
fn mean_change(a &image.Image, b &image.Image, m math.Mat4, p math.Vec3) f64 {
	cx, cy := project(m, p, a.width, a.height)
	mut sum := 0.0
	mut n := 0
	for y in int(cy) - 3 .. int(cy) + 4 {
		for x in int(cx) - 3 .. int(cx) + 4 {
			if x < 0 || y < 0 || x >= int(a.width) || y >= int(a.height) {
				continue
			}
			sum += luminance(a.pixel_rgba8(u32(x), u32(y))) - luminance(b.pixel_rgba8(u32(x), u32(y)))
			n++
		}
	}
	return if n == 0 { 0 } else { sum / n }
}

fn check(p &Probe) ! {
	a := image.decode(os.read_bytes(capture_path(with_fog))!, .png, false)!
	b := image.decode(os.read_bytes(capture_path(without_fog))!, .png, false)!
	m := p.clip_from_world
	// The cube's screen bounding box: no pixel outside it may change.
	mut min_x, mut min_y := f32(1e9), f32(1e9)
	mut max_x, mut max_y := f32(-1e9), f32(-1e9)
	for i in 0 .. 8 {
		corner := math.Vec3{f32(i & 1) - 0.5, f32((i >> 1) & 1), f32((i >> 2) & 1) - 0.5}
		x, y := project(m, corner, a.width, a.height)
		min_x, max_x = stdmath.min(min_x, x), stdmath.max(max_x, x)
		min_y, max_y = stdmath.min(min_y, y), stdmath.max(max_y, y)
	}
	mut inside, mut outside := 0, 0
	for y in 0 .. int(a.height) {
		for x in 0 .. int(a.width) {
			pa := a.pixel_rgba8(u32(x), u32(y))
			pb := b.pixel_rgba8(u32(x), u32(y))
			if pa == pb {
				continue
			}
			if f32(x) >= min_x - 1 && f32(x) <= max_x + 1 && f32(y) >= min_y - 1
				&& f32(y) <= max_y + 1 {
				inside++
			} else {
				outside++
			}
		}
	}
	// The body's centre is inside the density; the cube's top corners are
	// empty (UVW (0.05, 0.95, 0.95) and (0.95, 0.95, 0.05)).
	body := mean_change(&a, &b, m, math.Vec3{0, 0.33, 0})
	corner_a := mean_change(&a, &b, m, math.Vec3{-0.45, 0.95, 0.45})
	corner_b := mean_change(&a, &b, m, math.Vec3{0.45, 0.95, -0.45})
	println('fog volume: ${inside} pixels change inside the cube, ${outside} outside; body +${body:.1}, empty corners +${corner_a:.1} / +${corner_b:.1}')
	if p.gl41_msaa {
		if inside + outside != 0 {
			return error('the fog should be off on GL 4.1 with MSAA: ${inside + outside} pixels changed')
		}
		println('GL 4.1 with MSAA: the fog is off, as expected')
		return
	}
	if outside != 0 {
		return error('${outside} pixels outside the fog volume changed')
	}
	if inside < 2000 || body < 20 {
		return error('the fog is too faint: ${inside} pixels, body +${body:.1}')
	}
	if stdmath.abs(corner_a) > 2 || stdmath.abs(corner_b) > 2 {
		return error('the density texture does not shape the fog: corners +${corner_a:.1} / +${corner_b:.1}')
	}
}
