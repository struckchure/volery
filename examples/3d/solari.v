// solari (Bevy's examples/3d/solari.rs, adapted): Solari's raytraced
// lighting, here with its reference pathtracer (Bevy's `--pathtracer`) on
// the "many lights" scene: a large checkered mirror-smooth plane, 8000
// random cubes and 441 emissive spheres, all `RaytracingMesh3d`. The image
// converges as samples accumulate.
//
// Metal only (hardware ray queries through the native-API escape hatch,
// Phase 14 T14g); elsewhere the scene plugin logs that it is unavailable.
//
// Not ported: Solari's realtime lighting (deferred with ReSTIR, Phase 14
// T14h) and DLSS (dropped), so the pathtracer is always on; the "pica pica"
// glTF scene that Bevy downloads; the free camera and the overlay text.
// Bevy's `textures/uv_checker_bw.png` is not in the repo, so the plane's
// checker is generated. Positions and colours come from V's seeded
// generator, not Bevy's ChaCha8.
//
// Bounded run (not interactive): it accumulates 48 frames, captures the
// window and checks that the emissive spheres light the scene.
import os
import rand
import time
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
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.solari
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.window

const capture = 'build/solari.png'

struct Probe {
mut:
	captured bool
	traced   bool // the device had ray queries (read while it is up)
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'solari'
				resolution: window.WindowResolution.new(960, 540)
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
		.add_plugins(solari.SolariPlugins{})
		.add_plugins(solari.PathtracingPlugin{})
		.insert_resource(Probe{})
	if !sdl.interactive() {
		a.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{time.second / 60}))
	}
	a.add_systems(app.startup, ecs.system(SetupManyLights{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('solari exited with an application error')
		exit(1)
	}
	if sdl.interactive() || !a.world().resource[Probe]().traced {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('solari: ${err}')
		exit(1)
	}
	println('SOLARI_PASS: pathtraced many-lights scene')
}

struct SetupManyLights {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	images    ecs.ResMut[asset.Assets[image.Image]]
}

// checker is a 256x256 black and white checker (8x8 squares), standing in
// for Bevy's uv_checker_bw.png.
fn checker() image.Image {
	mut img := image.Image.new(256, 256, .rgba8_unorm_srgb)
	for y in 0 .. 256 {
		for x in 0 .. 256 {
			v := if ((x / 32) + (y / 32)) % 2 == 0 { u8(230) } else { u8(25) }
			o := (y * 256 + x) * 4
			img.data[o] = v
			img.data[o + 1] = v
			img.data[o + 2] = v
			img.data[o + 3] = 255
		}
	}
	return img
}

fn (mut s SetupManyLights) run() ! {
	mut rng := rand.new_default(seed_: [u32(42), 7])
	mut plane_mesh := mesh.plane(shape.plane3d(math.vec3_y, math.Vec2{200, 200}),
		mesh.PlaneMeshOptions{})
	plane_mesh.generate_tangents()!
	if uv := plane_mesh.attribute(mesh.attribute_uv_0) {
		mut uvs := uv.as_float2() or { [][2]f32{} }
		for mut p in uvs {
			p[0] *= 3
			p[1] *= 3
		}
		plane_mesh.insert_attribute(mesh.attribute_uv_0, mesh.float32x2(uvs))
	}
	plane := s.meshes.get_mut().add(plane_mesh)
	mut cube_mesh := mesh.cuboid(shape.Cuboid{})
	cube_mesh.generate_tangents()!
	cube := s.meshes.get_mut().add(cube_mesh)
	mut sphere_mesh := mesh.sphere(shape.sphere(1), mesh.SphereMeshOptions{})
	sphere_mesh.generate_tangents()!
	sphere := s.meshes.get_mut().add(sphere_mesh)
	checker_handle := s.images.get_mut().add(checker())

	s.commands.spawn(solari.RaytracingMesh3d{plane})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color_texture:   pbr.MaterialTexture{
				handle: checker_handle
			}
			perceptual_roughness: 0
		})})
		.insert(transform.from_xyz(0, 0, 0))
	for _ in 0 .. 8000 {
		s.commands.spawn(solari.RaytracingMesh3d{cube})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
				base_color:           color.srgb(rng.f32(), rng.f32(), rng.f32())
				perceptual_roughness: rng.f32()
			})})
			.insert(transform.from_xyz(rng.f32_in_range(-180, 180) or { 0 }, 0.2, rng.f32_in_range(-180,
				180) or { 0 }).with_scale(math.vec3(rng.f32_in_range(0.2, 2) or { 1 }, rng.f32_in_range(0.2,
				2) or { 1 }, rng.f32_in_range(0.2, 2) or { 1 })))
	}
	for x in -10 .. 11 {
		for y in -10 .. 11 {
			s.commands.spawn(solari.RaytracingMesh3d{sphere})
				.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
					emissive: color.LinearRgba{rng.f32() * 60000, rng.f32() * 60000, rng.f32() * 60000, 1}
				})})
				.insert(transform.from_xyz(f32(x * 20), 7, f32(y * 20)))
		}
	}
	s.commands.spawn(camera.Camera3d{})
		.insert(camera.Camera{
			clear_color: camera.clear_custom(color.color_black)
		})
		.insert(transform.from_translation(math.vec3(6.11329, 166.74896, 451.8226)).with_rotation(math.Quat{-0.183938, 0.009093744, 0.0017017953, 0.9828943}))
		.insert(render.Msaa.off)
		.insert(render.Hdr{})
		.insert(solari.Pathtracer{})
}

struct Capture {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	probe    ecs.ResMut[Probe]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	n := s.frames.get().count
	if n == 48 {
		mut p := s.probe.get_mut()
		p.captured = true
		p.traced = render.native_supports(.ray_query)
		s.commands.spawn(render.Screenshot{ path: capture })
	}
	if n >= 52 {
		s.exit.write(app.AppExit.success())
	}
}

// check: the spheres light the plane and the cubes, so the frame is far
// from black and has colour.
fn check(p &Probe) ! {
	if !p.captured {
		return error('no capture')
	}
	img := image.decode(os.read_bytes(capture)!, .png, false)!
	mut lit := 0
	mut coloured := 0
	mut total := 0
	for y := u32(0); y < img.height; y += 4 {
		for x := u32(0); x < img.width; x += 4 {
			px := img.pixel_rgba8(x, y)
			total++
			mx := if px[0] > px[1] {
				if px[0] > px[2] { px[0] } else { px[2] }
			} else {
				if px[1] > px[2] { px[1] } else { px[2] }
			}
			mn := if px[0] < px[1] {
				if px[0] < px[2] { px[0] } else { px[2] }
			} else {
				if px[1] < px[2] { px[1] } else { px[2] }
			}
			if mx > 40 {
				lit++
			}
			if int(mx) - int(mn) > 40 {
				coloured++
			}
		}
	}
	if lit * 20 < total {
		return error('only ${lit} of ${total} sampled pixels are lit')
	}
	if coloured * 100 < total {
		return error('only ${coloured} of ${total} sampled pixels have colour')
	}
}
