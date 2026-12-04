// specular_tint (Bevy's `examples/3d/specular_tint.rs`): a black, perfectly
// smooth dielectric sphere whose reflections are tinted by `specular_tint`
// (solid) or by a specular tint map (Bevy's `pbr_specular_textures`), under
// a skybox and environment light with no ambient light. Bounded run: it
// captures the sphere with a red tint, a blue tint and the map (reflectance
// 2.0 and a white tint, as Bevy's map mode sets them), and checks that the
// reflections take the tint's hue and that the map varies them. Simplified
// from Bevy: a generated colour-noise map instead of Bevy's AlphaNoise PNG,
// a generated environment instead of Pisa, a hue per capture instead of a
// continuous hue shift, no camera rotation or UI.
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

const capture_dir = 'build/specular_tint'

const red = 'red'
const blue = 'blue'
const tint_map = 'map'

struct Probe {
mut:
	clip_from_world math.Mat4
	material        asset.Handle[pbr.StandardMaterial]
	// The map is unused until the third capture: a strong handle keeps it
	// (Bevy's `AppAssets` resource holds a strong `Handle`).
	noise asset.StrongHandle[image.Image]
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in [red, blue, tint_map] {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'specular_tint'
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
		.insert_resource(light.GlobalAmbientLight{
			color:      color.color_black
			brightness: 0
		})
		.insert_resource(Probe{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Cycle{}))
	if a.run().is_error() {
		eprintln('specular_tint exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('specular_tint: ${err}')
		exit(1)
	}
	println('SPECULAR_TINT_PASS: reflections take the tint and the tint map varies them')
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

// noise_map is colour noise in 16 x 16 texel blobs (the stand-in for Bevy's
// AlphaNoise texture).
fn noise_map() image.Image {
	size := 128
	mut img := image.Image.new(u32(size), u32(size), .rgba8_unorm_srgb)
	for y in 0 .. size {
		for x in 0 .. size {
			cell := (y / 16) * 8 + x / 16
			o := (y * size + x) * 4
			img.data[o] = u8((cell * 97) % 256)
			img.data[o + 1] = u8((cell * 57 + 80) % 256)
			img.data[o + 2] = u8((cell * 31 + 160) % 256)
			img.data[o + 3] = 255
		}
	}
	return img
}

// environment_map is a stand-in for Bevy's Pisa maps: brighter sky, darker
// ground, a lighter face behind the camera.
fn environment_map() environment.EnvironmentMap {
	// Radiance in the range of Bevy's Pisa maps at its intensities.
	faces := [math.Vec3{0.04, 0.04, 0.04}, math.Vec3{0.03, 0.03, 0.03}, math.Vec3{0.09, 0.09, 0.09},
		math.Vec3{0.01, 0.01, 0.01}, math.Vec3{0.06, 0.06, 0.06}, math.Vec3{0.025, 0.025, 0.025}]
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
	env := s.environments.get_mut().add(environment_map())
	s.commands.spawn(camera.Camera3d{})
		.insert(render.Hdr{})
		.insert(transform.from_xyz(-2, 0, 3.5).looking_at(math.Vec3{}, math.vec3_y))
		.insert(environment.Skybox{
			image:      env
			brightness: 3000
		})
		.insert(environment.EnvironmentMapLight{
			environment_map: env
			intensity:       25000
		})
	material := s.materials.get_mut().add(pbr.StandardMaterial{
		base_color:           color.color_black
		reflectance:          1
		specular_tint:        color.hsva(0, 1, 1, 1)
		metallic:             0
		perceptual_roughness: 0
	})
	s.probe.get_mut().material = material
	mut images := s.images.get_mut()
	noise := images.add(noise_map())
	s.probe.get_mut().noise = images.retain(noise)!
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.sphere(shape.Sphere{},
		mesh.SphereMeshOptions{ sectors: 32, stacks: 18 }))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{material})
		.insert(transform.Transform{
			rotation: math.quat_from_rotation_x(f32(stdmath.pi * 0.5))
		})
}

// Cycle captures the sphere tinted red, blue, then by the map.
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
	p := s.probe.get()
	match s.frames.get().count {
		10 {
			ctx := render.context()
			v := ctx.views[0]
			s.probe.get_mut().clip_from_world = v.clip_from_view.mul_mat4(v.world_from_view.inverse())
			s.commands.spawn(render.Screenshot{ path: capture_path(red) })
		}
		12 {
			if mut m := s.materials.get_mut().get_mut(p.material.id) {
				m.specular_tint = color.hsva(240, 1, 1, 1)
			}
		}
		20 {
			s.commands.spawn(render.Screenshot{ path: capture_path(blue) })
		}
		22 {
			// Bevy's map mode: reflectance 2 spreads the map's [0, 0.5]
			// range to [0, 1]; a white tint leaves only the map.
			if mut m := s.materials.get_mut().get_mut(p.material.id) {
				m.reflectance = 2
				m.specular_tint = color.color_white
				m.specular_color_texture = pbr.MaterialTexture{
					handle: p.noise.handle
				}
			}
		}
		30 {
			s.commands.spawn(render.Screenshot{ path: capture_path(tint_map) })
		}
		34 {
			s.exit.write(app.AppExit.success())
		}
		else {}
	}
}

// sphere_pixels returns the pixels inside the sphere's disc (radius 0.5,
// shrunk to 80%).
fn sphere_pixels(img &image.Image, m math.Mat4) [][4]u8 {
	centre := m.project_point3(math.Vec3{})
	edge := m.project_point3(math.Vec3{0, 0.4, 0})
	cx := (centre.x * 0.5 + 0.5) * f32(img.width)
	cy := (0.5 - centre.y * 0.5) * f32(img.height)
	r := f32(stdmath.abs(edge.y - centre.y)) * 0.5 * f32(img.height)
	mut out := [][4]u8{}
	for y in int(cy - r) .. int(cy + r) + 1 {
		for x in int(cx - r) .. int(cx + r) + 1 {
			dx, dy := f32(x) - cx, f32(y) - cy
			if dx * dx + dy * dy <= r * r {
				out << img.pixel_rgba8(u32(x), u32(y))
			}
		}
	}
	return out
}

fn channel_means(px [][4]u8) [3]f64 {
	mut sums := [3]f64{}
	for p in px {
		for c in 0 .. 3 {
			sums[c] += f64(p[c])
		}
	}
	for c in 0 .. 3 {
		sums[c] /= f64(px.len)
	}
	return sums
}

fn check(p &Probe) ! {
	r := image.decode(os.read_bytes(capture_path(red))!, .png, false)!
	b := image.decode(os.read_bytes(capture_path(blue))!, .png, false)!
	mp := image.decode(os.read_bytes(capture_path(tint_map))!, .png, false)!
	rp := sphere_pixels(&r, p.clip_from_world)
	if rp.len < 1000 {
		return error('the sphere covers only ${rp.len} pixels')
	}
	rm := channel_means(rp)
	bm := channel_means(sphere_pixels(&b, p.clip_from_world))
	if rm[0] < 20 || rm[0] < 2 * rm[1] || rm[0] < 2 * rm[2] {
		return error('the red tint does not make the reflections red: ${rm}')
	}
	if bm[2] < 20 || bm[2] < 2 * bm[0] || bm[2] < 2 * bm[1] {
		return error('the blue tint does not make the reflections blue: ${bm}')
	}
	// The map: reflections vary in hue across the sphere (the blobs), where
	// a solid tint keeps one hue.
	mut hues := map[int]int{}
	for px in sphere_pixels(&mp, p.clip_from_world) {
		mx := stdmath.max(px[0], stdmath.max(px[1], px[2]))
		if mx < 30 {
			continue
		}
		dominant := if px[0] == mx {
			0
		} else if px[1] == mx {
			1
		} else {
			2
		}
		hues[dominant]++
	}
	if hues.len < 2 || hues.values().any(it < 100) {
		return error('the tint map does not vary the reflections: dominant channels ${hues}')
	}
	println('mean RGB: red tint ${rm[0]:.0}/${rm[1]:.0}/${rm[2]:.0}, blue tint ${bm[0]:.0}/${bm[1]:.0}/${bm[2]:.0}; map dominant channels ${hues}')
}
