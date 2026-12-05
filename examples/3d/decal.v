// decal (Bevy's `examples/3d/decal.rs`): three forward decals, opaque
// blue, blended green and additive red, over a white floor scattered with
// turned cubes, seen by a camera with a depth prepass.
// Bounded run: it captures the scene with the decals, despawns them,
// captures it again and checks each decal's own corner of the floor: the
// blue one turns it blue, the green one green and the red one red, while a
// floor corner no decal covers stays the same. Simplified from Bevy: the
// checker texture (`uv_checker_bw.png`) is generated here, the cubes are
// placed with a small xorshift instead of ChaCha8, and there is no free
// camera.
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

const capture_dir = 'build/decal'

const with_decals = 'decals'
const without_decals = 'plain'

struct Probe {
mut:
	clip_from_world math.Mat4
	decals          []ecs.Entity
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in [with_decals, without_decals] {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'decal'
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
		eprintln('decal exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('decal: ${err}')
		exit(1)
	}
	println('DECAL_PASS: the blue, green and red forward decals tint their floor corners')
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

// uv_checker is a black and white 8x8 checker (Bevy's uv_checker_bw.png is
// a labelled checker).
fn uv_checker() image.Image {
	size := 256
	mut img := image.Image.new(u32(size), u32(size), .rgba8_unorm_srgb)
	for v in 0 .. size {
		for u in 0 .. size {
			c := if (u / 32 + v / 32) % 2 == 0 { u8(255) } else { u8(40) }
			o := (v * size + u) * 4
			img.data[o], img.data[o + 1], img.data[o + 2], img.data[o + 3] = c, c, c, 255
		}
	}
	return img
}

// Rng is a xorshift32 standing in for Bevy's seeded ChaCha8.
struct Rng {
mut:
	state u32
}

fn (mut r Rng) next_f32() f32 {
	r.state ^= r.state << 13
	r.state ^= r.state >> 17
	r.state ^= r.state << 5
	return f32(r.state >> 8) / f32(1 << 24)
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	decals    ecs.ResMut[asset.Assets[pbr.ExtendedMaterial[pbr.StandardMaterial, pbr.ForwardDecalMaterialExt]]]
	images    ecs.ResMut[asset.Assets[image.Image]]
	probe     ecs.ResMut[Probe]
}

fn (mut s Setup) run() ! {
	checker := s.images.get_mut().add(uv_checker())
	specs := [
		// Opaque blue, Bevy's "Decal Blue".
		DecalSpec{color.srgb(0.3, 0.5, 0.8), .opaque, 0, math.Vec3{-1, 0, -1}},
		// Blended green.
		DecalSpec{color.srgba(0, 1, 0, 0.5), .blend, 2, math.Vec3{1, 0, -1}},
		// Additive red.
		DecalSpec{color.srgba(1, 0, 0, 0.5), .add, 4, math.Vec3{0, 0, 1}},
	]
	for spec in specs {
		handle := s.decals.get_mut().add(pbr.ExtendedMaterial[pbr.StandardMaterial, pbr.ForwardDecalMaterialExt]{
			base:      pbr.StandardMaterial{
				base_color:         spec.color
				base_color_texture: pbr.MaterialTexture{
					handle: checker
				}
				alpha_mode:         spec.alpha
				depth_bias:         spec.depth_bias
			}
			extension: pbr.ForwardDecalMaterialExt{
				depth_fade_factor: 1
			}
		})
		e := s.commands.spawn(pbr.ForwardDecal{})
			.insert(pbr.MeshMaterial3d[pbr.ExtendedMaterial[pbr.StandardMaterial, pbr.ForwardDecalMaterialExt]]{handle})
			.insert(transform.from_scale(math.Vec3{4, 4, 4}).with_translation(spec.position)).id()
		s.probe.get_mut().decals << e
	}
	s.commands.spawn(camera.Camera3d{})
		.insert(environment.DepthPrepass{})
		.insert(transform.from_xyz(2, 9.5, 2.5).looking_at(math.Vec3{}, math.vec3_y))
	white := s.materials.get_mut().add(pbr.StandardMaterial{
		base_color: color.color_white
	})
	// Bevy's floor is a 10x10 rectangle turned to face +Y.
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{5, 5}
	}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{white})
	// A few cubes with random rotations, to show the decals on non-flat
	// geometry.
	cube := s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{
		half_size: math.Vec3{0.3, 0.3, 0.3}
	}))
	mut rng := Rng{19878367}
	n := 10
	for i in 0 .. n {
		for j in 0 .. n {
			axis := math.Vec3{rng.next_f32(), rng.next_f32(), rng.next_f32()}.normalize_or_zero()
			degrees := f32(int(rng.next_f32() * 360))
			s.commands.spawn(mesh.Mesh3d{cube})
				.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{white})
				.insert(transform.Transform{
					translation: math.Vec3{f32(-n + 1) / 2 + f32(i), -0.2, f32(-n + 1) / 2 + f32(j)}
					rotation:    math.quat_from_axis_angle(axis, degrees * f32(stdmath.pi) / 180)
					scale:       math.vec3_one
				})
		}
	}
	s.commands.spawn(light.PointLight{
		shadow_maps_enabled: true
	})
		.insert(transform.from_xyz(4, 8, 4))
}

struct DecalSpec {
	color      color.Color
	alpha      pbr.AlphaMode
	depth_bias f32
	position   math.Vec3
}

// Cycle captures the scene with the decals, despawns them, and captures it
// again.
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
			s.commands.spawn(render.Screenshot{ path: capture_path(with_decals) })
		}
		12 {
			for e in s.probe.get().decals {
				s.commands.entity(e).despawn()
			}
		}
		20 {
			s.commands.spawn(render.Screenshot{ path: capture_path(without_decals) })
		}
		24 {
			s.exit.write(app.AppExit.success())
		}
		else {}
	}
}

// mean_rgb is the mean colour of the 15x15 pixels around world point p.
fn mean_rgb(img &image.Image, m math.Mat4, p math.Vec3) ![3]f64 {
	ndc := m.project_point3(p)
	if ndc.x < -0.95 || ndc.x > 0.95 || ndc.y < -0.95 || ndc.y > 0.95 {
		return error('point ${p} is off screen')
	}
	cx := int((ndc.x * 0.5 + 0.5) * f32(img.width))
	cy := int((0.5 - ndc.y * 0.5) * f32(img.height))
	mut sum := [3]f64{}
	mut count := 0
	for y in cy - 7 .. cy + 8 {
		for x in cx - 7 .. cx + 8 {
			if x < 0 || y < 0 || x >= int(img.width) || y >= int(img.height) {
				continue
			}
			px := img.pixel_rgba8(u32(x), u32(y))
			for c in 0 .. 3 {
				sum[c] += f64(px[c])
			}
			count++
		}
	}
	for c in 0 .. 3 {
		sum[c] /= f64(count)
	}
	return sum
}

fn load_capture(name string) !image.Image {
	return image.decode(os.read_bytes(capture_path(name))!, .png, false)!
}

fn check(p &Probe) ! {
	decals := load_capture(with_decals)!
	plain := load_capture(without_decals)!
	m := p.clip_from_world
	// Each decal's own corner of the floor (between the cubes' rows).
	blue_on := mean_rgb(&decals, m, math.Vec3{-2.5, 0, -3})!
	blue_off := mean_rgb(&plain, m, math.Vec3{-2.5, 0, -3})!
	green_on := mean_rgb(&decals, m, math.Vec3{2.5, 0, -3})!
	green_off := mean_rgb(&plain, m, math.Vec3{2.5, 0, -3})!
	red_on := mean_rgb(&decals, m, math.Vec3{0, 0, 2.5})!
	red_off := mean_rgb(&plain, m, math.Vec3{0, 0, 2.5})!
	free_on := mean_rgb(&decals, m, math.Vec3{-3.5, 0, 2.5})!
	free_off := mean_rgb(&plain, m, math.Vec3{-3.5, 0, 2.5})!
	println('blue corner ${blue_off} -> ${blue_on}; green ${green_off} -> ${green_on}; red ${red_off} -> ${red_on}; free ${free_off} -> ${free_on}')
	// The windows average lit and dark checker cells, so the decals show as
	// chroma shifts against the neutral floor.
	if !(blue_on[2] - blue_on[0] > 8 && blue_on[2] - blue_on[1] > 4) {
		return error('the blue decal does not turn its corner blue: ${blue_on}')
	}
	if !(green_on[1] - green_on[0] > 5 && green_on[1] - green_on[2] > 5) {
		return error('the green decal does not turn its corner green: ${green_on}')
	}
	if !(red_on[0] - red_off[0] > 8 && red_on[1] - red_off[1] < 2 && red_on[2] - red_off[2] < 2) {
		return error('the red decal does not add red to its corner: ${red_off} -> ${red_on}')
	}
	for c in 0 .. 3 {
		if free_on[c] - free_off[c] > 2 || free_off[c] - free_on[c] > 2 {
			return error('the uncovered corner changed: ${free_off} -> ${free_on}')
		}
	}
}
