// parallax_mapping (Bevy's `examples/3d/parallax_mapping.rs`): a cube with a
// colour map, a normal map and a depth map, parallax-mapped, on a green
// plane, lit by a shadowed point light, with four large background cubes of
// the same material. Bounded run: it captures the cube with relief mapping
// (Bevy's default, 4 search steps), with parallax occlusion mapping, and
// without the depth map, and checks that both methods shift the texture
// inside the cube's faces against the flat capture, and that the two methods
// agree more with each other than with the flat one. Simplified from Bevy:
// generated brick maps instead of Bevy's PNGs (the normal map derived from
// the depth map, as Bevy's was), no spinning, camera moves, controls or text.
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
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.transform
import volery.pkg.window

const capture_dir = 'build/parallax_mapping'

const relief = 'relief'
const occlusion = 'occlusion'
const flat = 'flat'

const map_size = 256

struct Probe {
mut:
	clip_from_world math.Mat4
	material        asset.Handle[pbr.StandardMaterial]
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in [relief, occlusion, flat] {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'parallax_mapping'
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
		eprintln('parallax_mapping exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('parallax_mapping: ${err}')
		exit(1)
	}
	println('PARALLAX_MAPPING_PASS: relief and occlusion mapping shift the cube faces alike')
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

// brick_depth is the depth map: 0 (highest) on the bricks with a bevelled
// edge, 1 (lowest) in the mortar; 4 courses of 2 bricks, offset by half a
// brick every other course.
fn brick_depth(u f32, v f32) f32 {
	rows := f32(4)
	row := int(v * rows)
	mut x := u * 2 + if row % 2 == 1 { f32(0.5) } else { f32(0) }
	x -= f32(stdmath.floor(x))
	y := v * rows - f32(row)
	edge := f32(stdmath.min(stdmath.min(x, 1 - x) * 2, stdmath.min(y, 1 - y)))
	mortar := f32(0.06)
	if edge < mortar {
		return 1
	}
	bevel := f32(0.12)
	if edge < mortar + bevel {
		return 1 - (edge - mortar) / bevel
	}
	return 0
}

fn brick_maps() (image.Image, image.Image, image.Image) {
	mut colour := image.Image.new(map_size, map_size, .rgba8_unorm_srgb)
	mut depth := image.Image.new(map_size, map_size, .rgba8_unorm)
	mut normal := image.Image.new(map_size, map_size, .rgba8_unorm)
	step := f32(1) / f32(map_size)
	for py in 0 .. map_size {
		for px in 0 .. map_size {
			u := (f32(px) + 0.5) * step
			v := (f32(py) + 0.5) * step
			d := brick_depth(u, v)
			o := (py * map_size + px) * 4
			dv := u8(d * 255)
			depth.data[o], depth.data[o + 1], depth.data[o + 2], depth.data[o + 3] = dv, dv, dv, 255
			// Bricks red-brown, a shade per brick; mortar light grey.
			row := int(v * 4)
			brick := int(u * 2 + if row % 2 == 1 { f32(0.5) } else { f32(0) }) + row * 3
			shade := f32((brick * 37) % 9) / 40
			r, g, b := if d > 0.99 {
				u8(200), u8(195), u8(185)
			} else {
				u8(150 + shade * 200), u8(60 + shade * 100), u8(40 + shade * 60)
			}
			colour.data[o], colour.data[o + 1], colour.data[o + 2], colour.data[o + 3] = r, g, b, 255
			// The normal from the height (1 - depth) gradient, +Y up in
			// texture space (rows go down).
			du := brick_depth(u + step, v) - brick_depth(u - step, v)
			dvv := brick_depth(u, v + step) - brick_depth(u, v - step)
			n := math.Vec3{du * 2, -dvv * 2, 1}.normalize()
			normal.data[o] = u8((n.x * 0.5 + 0.5) * 255)
			normal.data[o + 1] = u8((n.y * 0.5 + 0.5) * 255)
			normal.data[o + 2] = u8((n.z * 0.5 + 0.5) * 255)
			normal.data[o + 3] = 255
		}
	}
	return colour, depth, normal
}

fn tangent_mesh(m mesh.Mesh) mesh.Mesh {
	mut out := m
	out.generate_tangents() or { panic(err) }
	return out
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
	mut images := s.images.get_mut()
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(1.5, 1.5, 1.5).looking_at(math.Vec3{}, math.vec3_y))
	// The light, shown as a small white sphere.
	s.commands.spawn(light.PointLight{
		shadow_maps_enabled: true
	})
		.insert(transform.from_xyz(2, 1, -1.1))
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.sphere(shape.Sphere{ radius: 0.05 },
		mesh.SphereMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial.from_color(color.color_white))})
		.insert(transform.from_xyz(2, 1, -1.1))
		.insert(light.NotShadowCaster{})
	// The dark green plane.
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.plane(shape.Plane3d{ half_size: math.Vec2{5, 5} },
		mesh.PlaneMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color:           color.srgb_u8(0, 80, 0)
			perceptual_roughness: 0.45
			reflectance:          0.18
		})})
		.insert(transform.from_xyz(0, -1, 0))
	colour, depth, normal := brick_maps()
	material := materials.add(pbr.StandardMaterial{
		perceptual_roughness:        0.4
		base_color_texture:          pbr.MaterialTexture{
			handle: images.add(colour)
		}
		normal_map_texture:          pbr.MaterialTexture{
			handle: images.add(normal)
		}
		depth_map:                   pbr.MaterialTexture{
			handle: images.add(depth)
		}
		parallax_depth_scale:        0.09
		parallax_mapping_method:     .relief
		relief_mapping_search_steps: 4
		max_parallax_layer_count:    f32(stdmath.exp2(5))
	})
	s.probe.get_mut().material = material
	s.commands.spawn(mesh.Mesh3d{meshes.add(tangent_mesh(mesh.cuboid(shape.Cuboid{})))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{material})
	background := meshes.add(tangent_mesh(mesh.cuboid(shape.Cuboid{
		half_size: math.Vec3{20, 20, 20}
	})))
	for t in [math.Vec3{45, 0, 0}, math.Vec3{-45, 0, 0}, math.Vec3{0, 0, 45}, math.Vec3{0, 0, -45}] {
		s.commands.spawn(mesh.Mesh3d{background})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{material})
			.insert(transform.from_xyz(t.x, t.y, t.z))
	}
}

// Cycle captures the cube with relief mapping, occlusion mapping and no
// depth map.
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
	handle := s.probe.get().material
	match s.frames.get().count {
		10 {
			ctx := render.context()
			v := ctx.views[0]
			s.probe.get_mut().clip_from_world = v.clip_from_view.mul_mat4(v.world_from_view.inverse())
			s.commands.spawn(render.Screenshot{ path: capture_path(relief) })
		}
		12 {
			if mut m := s.materials.get_mut().get_mut(handle.id) {
				m.parallax_mapping_method = .occlusion
			}
		}
		20 {
			s.commands.spawn(render.Screenshot{ path: capture_path(occlusion) })
		}
		22 {
			if mut m := s.materials.get_mut().get_mut(handle.id) {
				m.depth_map = none
			}
		}
		30 {
			s.commands.spawn(render.Screenshot{ path: capture_path(flat) })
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

// cube_box returns the screen bounding box of the unit cube (x0, y0, x1, y1).
fn cube_box(img &image.Image, m math.Mat4) [4]int {
	mut b := [int(img.width), int(img.height), 0, 0]!
	for i in 0 .. 8 {
		p := math.Vec3{if i & 1 == 0 { f32(-0.5) } else { 0.5 }, if i & 2 == 0 {
			f32(-0.5)
		} else {
			0.5
		}, if i & 4 == 0 { f32(-0.5) } else { 0.5 }}
		ndc := m.project_point3(p)
		x := int((ndc.x * 0.5 + 0.5) * f32(img.width))
		y := int((0.5 - ndc.y * 0.5) * f32(img.height))
		b[0] = stdmath.min(b[0], x)
		b[1] = stdmath.min(b[1], y)
		b[2] = stdmath.max(b[2], x)
		b[3] = stdmath.max(b[3], y)
	}
	return b
}

// box_diff returns the mean absolute luminance difference inside the box
// shrunk by a quarter on each side (the cube's faces, not the plane).
fn box_diff(a &image.Image, b &image.Image, bx [4]int) f64 {
	w, h := bx[2] - bx[0], bx[3] - bx[1]
	mut sum, mut n := 0.0, 0
	for y in bx[1] + h / 4 .. bx[3] - h / 4 {
		for x in bx[0] + w / 4 .. bx[2] - w / 4 {
			sum += stdmath.abs(luminance(a.pixel_rgba8(u32(x), u32(y))) - luminance(b.pixel_rgba8(u32(x),
				u32(y))))
			n++
		}
	}
	return if n == 0 { 0 } else { sum / n }
}

fn check(p &Probe) ! {
	r := image.decode(os.read_bytes(capture_path(relief))!, .png, false)!
	o := image.decode(os.read_bytes(capture_path(occlusion))!, .png, false)!
	f := image.decode(os.read_bytes(capture_path(flat))!, .png, false)!
	bx := cube_box(&r, p.clip_from_world)
	if bx[2] - bx[0] < 50 || bx[3] - bx[1] < 50 {
		return error('the cube covers only ${bx}')
	}
	relief_flat := box_diff(&r, &f, bx)
	occlusion_flat := box_diff(&o, &f, bx)
	relief_occlusion := box_diff(&r, &o, bx)
	if relief_flat < 4 || occlusion_flat < 4 {
		return error('parallax barely shifts the faces: relief ${relief_flat:.2}, occlusion ${occlusion_flat:.2} against flat')
	}
	if relief_occlusion > relief_flat * 0.75 {
		return error('relief and occlusion mapping disagree (${relief_occlusion:.2}) about as much as relief and flat (${relief_flat:.2})')
	}
	println('cube faces: relief ${relief_flat:.2}, occlusion ${occlusion_flat:.2} against flat; relief against occlusion ${relief_occlusion:.2}')
}
