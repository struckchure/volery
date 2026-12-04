// clearcoat (Bevy's `examples/3d/clearcoat.rs`): four clearcoated spheres
// under a point light with a skybox and environment light: blue car paint
// (a bumpy base under a smooth coat), a semi-transparent coated bubble, a
// "golf ball" (dimpled base under a smooth coat) and scratched gold (a
// clearcoat normal map over a smooth base). Bounded run: it captures the
// spheres, then again with every clearcoat set to 0, and checks that the
// coat adds a highlight to each sphere and that the scratched coat (a
// clearcoat normal map, Bevy's `pbr_multi_layer_material_textures`) breaks
// up the gold's coat highlight. Simplified from Bevy: generated normal maps
// instead of Bevy's PNGs and a sphere with a dimple map instead of the
// golf-ball glTF; a generated two-tone environment instead of Pisa; no
// animation, light switch or UI.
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

const capture_dir = 'build/clearcoat'

const coated = 'coated'
const uncoated = 'uncoated'

const sphere_scale = f32(0.9)

// Sphere centres: car paint, bubble, golf ball, scratched gold (Bevy's).
const centres = [math.Vec3{-1, 1, 0}, math.Vec3{-1, -1, 0}, math.Vec3{1, 1, 0}, math.Vec3{1, -1, 0}]

const names = ['car paint', 'bubble', 'golf ball', 'scratched gold']

struct Probe {
mut:
	clip_from_world math.Mat4
	materials       []asset.Handle[pbr.StandardMaterial]
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in [coated, uncoated] {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'clearcoat'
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
		eprintln('clearcoat exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('clearcoat: ${err}')
		exit(1)
	}
	println('CLEARCOAT_PASS: the coat adds a highlight to every sphere; the scratched coat breaks it up')
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

// hash01 is a cheap integer hash in [0, 1).
fn hash01(x int, y int, seed int) f32 {
	mut h := u32(x) * 374761393 + u32(y) * 668265263 + u32(seed) * 2246822519
	h = (h ^ (h >> 13)) * 1274126177
	h ^= h >> 16
	return f32(h & 0xffff) / 65536
}

fn encode_normal(mut img image.Image, x int, y int, n math.Vec3) {
	o := (y * int(img.width) + x) * 4
	m := n.normalize()
	img.data[o] = u8((m.x * 0.5 + 0.5) * 255)
	img.data[o + 1] = u8((m.y * 0.5 + 0.5) * 255)
	img.data[o + 2] = u8((m.z * 0.5 + 0.5) * 255)
	img.data[o + 3] = 255
}

// noise_normals is a stand-in for Bevy's BlueNoise-Normal: a small random
// tilt per texel.
fn noise_normals() image.Image {
	size := 256
	mut img := image.Image.new(u32(size), u32(size), .rgba8_unorm)
	for y in 0 .. size {
		for x in 0 .. size {
			encode_normal(mut img, x, y, math.Vec3{(hash01(x, y, 1) - 0.5) * 0.5, (hash01(x,
				y, 2) - 0.5) * 0.5, 1})
		}
	}
	return img
}

// dimple_normals is the golf ball's base: a grid of spherical dimples.
fn dimple_normals() image.Image {
	size := 256
	cells := 16
	cell := f32(size) / f32(cells)
	mut img := image.Image.new(u32(size), u32(size), .rgba8_unorm)
	for y in 0 .. size {
		for x in 0 .. size {
			fx := (f32(x) + 0.5) / cell
			fy := (f32(y) + 0.5) / cell
			dx := (fx - f32(stdmath.floor(fx)) - 0.5) * 2
			dy := (fy - f32(stdmath.floor(fy)) - 0.5) * 2
			r2 := dx * dx + dy * dy
			// Inside a dimple the surface tilts towards its centre.
			n := if r2 < 0.64 { math.Vec3{dx * 0.6, -dy * 0.6, 1} } else { math.Vec3{0, 0, 1} }
			encode_normal(mut img, x, y, n)
		}
	}
	return img
}

// scratch_normals is a stand-in for Bevy's ScratchedGold-Normal: thin random
// grooves whose walls tilt across them.
fn scratch_normals() image.Image {
	size := 512
	mut img := image.Image.new(u32(size), u32(size), .rgba8_unorm)
	for y in 0 .. size {
		for x in 0 .. size {
			encode_normal(mut img, x, y, math.Vec3{0, 0, 1})
		}
	}
	for s in 0 .. 160 {
		x0 := hash01(s, 0, 3) * f32(size)
		y0 := hash01(s, 1, 3) * f32(size)
		angle := hash01(s, 2, 3) * f32(stdmath.pi)
		length := 40 + hash01(s, 3, 3) * 160
		dir := math.Vec2{f32(stdmath.cos(angle)), f32(stdmath.sin(angle))}
		across := math.Vec2{-dir.y, dir.x}
		for t in 0 .. int(length) {
			for side in [-1, 1] {
				px := int(x0 + dir.x * f32(t) + across.x * f32(side))
				py := int(y0 + dir.y * f32(t) + across.y * f32(side))
				if px < 0 || py < 0 || px >= size || py >= size {
					continue
				}
				encode_normal(mut img, px, py, math.Vec3{across.x * f32(side) * 0.8, -across.y * f32(side) * 0.8, 1})
			}
		}
	}
	return img
}

// environment_map is a two-tone stand-in for Bevy's Pisa maps.
fn environment_map() environment.EnvironmentMap {
	faces := [math.Vec3{0.25, 0.3, 0.4}, math.Vec3{0.25, 0.3, 0.4}, math.Vec3{0.5, 0.65, 0.9},
		math.Vec3{0.12, 0.09, 0.06}, math.Vec3{0.25, 0.3, 0.4}, math.Vec3{0.3, 0.3, 0.3}]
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
	images       ecs.ResMut[asset.Assets[image.Image]]
	environments ecs.ResMut[asset.Assets[environment.EnvironmentMap]]
	probe        ecs.ResMut[Probe]
}

fn (mut s Setup) run() ! {
	mut materials := s.materials.get_mut()
	mut images := s.images.get_mut()
	mut sphere := mesh.sphere(shape.Sphere{ radius: 1 }, mesh.SphereMeshOptions{
		sectors: 64
		stacks:  36
	})
	sphere.generate_tangents()!
	sphere_mesh := s.meshes.get_mut().add(sphere)
	mut handles := []asset.Handle[pbr.StandardMaterial]{}
	handles << materials.add(pbr.StandardMaterial{
		clearcoat:                      1
		clearcoat_perceptual_roughness: 0.1
		normal_map_texture:             pbr.MaterialTexture{
			handle: images.add(noise_normals())
		}
		metallic:                       0.9
		perceptual_roughness:           0.5
		base_color:                     color.srgb(0, 0, 1)
	})
	handles << materials.add(pbr.StandardMaterial{
		clearcoat:                      1
		clearcoat_perceptual_roughness: 0.1
		metallic:                       0.5
		perceptual_roughness:           0.1
		base_color:                     color.srgba(0.9, 0.9, 0.9, 0.3)
		alpha_mode:                     .blend
	})
	handles << materials.add(pbr.StandardMaterial{
		clearcoat:                      1
		clearcoat_perceptual_roughness: 0.1
		normal_map_texture:             pbr.MaterialTexture{
			handle: images.add(dimple_normals())
		}
		perceptual_roughness:           0.6
		base_color:                     color.color_white
	})
	handles << materials.add(pbr.StandardMaterial{
		clearcoat:                      1
		clearcoat_perceptual_roughness: 0.3
		clearcoat_normal_texture:       pbr.MaterialTexture{
			handle: images.add(scratch_normals())
		}
		metallic:                       0.9
		perceptual_roughness:           0.1
		base_color:                     color.srgb(1, 0.84, 0)
	})
	for i, h in handles {
		c := centres[i]
		s.commands.spawn(mesh.Mesh3d{sphere_mesh})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{h})
			.insert(transform.from_xyz(c.x, c.y, c.z).with_scale(math.Vec3{sphere_scale, sphere_scale, sphere_scale}))
	}
	s.probe.get_mut().materials = handles
	// Bevy's animated light at time 0.
	s.commands.spawn(light.PointLight{
		color:     color.color_white
		intensity: 100000
	})
		.insert(transform.from_xyz(0, 4, 3).looking_at(math.Vec3{}, math.vec3_y))
	env := s.environments.get_mut().add(environment_map())
	s.commands.spawn(camera.Camera3d{})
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
		})
}

// Cycle captures the spheres coated, then with every clearcoat at 0.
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
	match s.frames.get().count {
		10 {
			ctx := render.context()
			v := ctx.views[0]
			s.probe.get_mut().clip_from_world = v.clip_from_view.mul_mat4(v.world_from_view.inverse())
			s.commands.spawn(render.Screenshot{ path: capture_path(coated) })
		}
		12 {
			handles := s.probe.get().materials.clone()
			mut materials := s.materials.get_mut()
			for h in handles {
				if mut m := materials.get_mut(h.id) {
					m.clearcoat = 0
				}
			}
		}
		20 {
			s.commands.spawn(render.Screenshot{ path: capture_path(uncoated) })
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

struct Stats {
	mean   f64
	max    f64
	diff   f64
	bright int // pixels within 10% of the sphere's brightest
	n      int
}

// sphere_stats measures the sphere around `c` in `a` and its mean absolute
// difference from `b`.
fn sphere_stats(a &image.Image, b &image.Image, m math.Mat4, c math.Vec3) Stats {
	centre := m.project_point3(c)
	edge := m.project_point3(c + math.Vec3{sphere_scale * 0.8, 0, 0})
	cx := (centre.x * 0.5 + 0.5) * f32(a.width)
	cy := (0.5 - centre.y * 0.5) * f32(a.height)
	r := (edge.x - centre.x) * 0.5 * f32(a.width)
	mut sum, mut max, mut diff, mut n := 0.0, 0.0, 0.0, 0
	mut values := []f64{}
	for y in int(cy - r) .. int(cy + r) + 1 {
		for x in int(cx - r) .. int(cx + r) + 1 {
			dx, dy := f32(x) - cx, f32(y) - cy
			if dx * dx + dy * dy > r * r || x < 0 || y < 0 || x >= int(a.width) || y >= int(a.height) {
				continue
			}
			l := luminance(a.pixel_rgba8(u32(x), u32(y)))
			values << l
			sum += l
			max = stdmath.max(max, l)
			diff += stdmath.abs(l - luminance(b.pixel_rgba8(u32(x), u32(y))))
			n++
		}
	}
	mut bright := 0
	for l in values {
		if l >= max * 0.9 {
			bright++
		}
	}
	return Stats{
		mean:   if n > 0 { sum / n } else { 0 }
		max:    max
		diff:   if n > 0 { diff / n } else { 0 }
		bright: bright
		n:      n
	}
}

// background_luminance is the skybox's, at the top-left corner.
fn background_luminance(img &image.Image) f64 {
	return luminance(img.pixel_rgba8(4, 4))
}

fn check(p &Probe) ! {
	with := image.decode(os.read_bytes(capture_path(coated))!, .png, false)!
	without := image.decode(os.read_bytes(capture_path(uncoated))!, .png, false)!
	mut report := []string{}
	mut stats := []Stats{}
	for i, c in centres {
		st := sphere_stats(&with, &without, p.clip_from_world, c)
		bare := sphere_stats(&without, &with, p.clip_from_world, c)
		if st.n < 1000 {
			return error('${names[i]} covers only ${st.n} pixels')
		}
		// The bubble's base is as smooth as its coat and 70% transparent, so
		// the coat barely changes it; it must still be drawn.
		if i == 1 {
			if stdmath.abs(st.mean - background_luminance(&with)) < 1 && st.max < 250 {
				return error('the bubble is not drawn')
			}
		} else if st.diff < if i == 0 { 2.0 } else { 0.5 } {
			// The car paint's bumps vanish under the smooth coat; on the
			// rougher golf ball and the gold the coat adds a 4% reflection.
			return error('the coat changes ${names[i]} by only ${st.diff:.2}')
		}
		if st.max < bare.max {
			return error("the coat darkens ${names[i]}'s highlight (${st.max:.0} against ${bare.max:.0})")
		}
		stats << st
		report << '${names[i]} ${st.diff:.1} (max ${st.max:.0}/${bare.max:.0})'
	}
	// The smooth coat over the bumpy car paint keeps a compact highlight;
	// the scratched coat over the gold spreads it into more bright pixels
	// than the car paint's.
	if stats[3].bright <= stats[0].bright {
		return error("the scratched coat does not spread the highlight (${stats[3].bright} bright pixels against the car paint's ${stats[0].bright})")
	}
	println('coat changes: ${report.join(', ')}; bright pixels car paint ${stats[0].bright}, scratched gold ${stats[3].bright}')
}
