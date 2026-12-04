// mixed_lighting (Bevy's `examples/3d/mixed_lighting.rs`): baked and dynamic
// lighting together. The static floor carries a lightmap (baked light); a
// dynamic sphere above it takes its diffuse light from an irradiance volume
// with `affects_lightmapped_meshes: false` (the lightmap already holds that
// light), as in Bevy's mixed-indirect mode. Bounded run: it captures the
// scene, then again without the volume, and checks that the lightmapped
// floor is unchanged while the sphere loses the volume's light. Simplified
// from Bevy: a generated lightmap and volume instead of the baked island
// scene, one lighting mode, no sphere dragging or buttons.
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

const capture_dir = 'build/mixed_lighting'

const with_volume = 'mixed'
const without_volume = 'baked_only'

struct Probe {
mut:
	clip_from_world math.Mat4
	volume          ?ecs.Entity
	gl41            bool
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in [with_volume, without_volume] {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'mixed_lighting'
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
		eprintln('mixed_lighting exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('mixed_lighting: ${err}')
		exit(1)
	}
	println('MIXED_LIGHTING_PASS: the lightmapped floor keeps its baked light; the volume lights the sphere')
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

// baked_lightmap is a warm pool of light fading from the floor's centre.
fn baked_lightmap() image.Image {
	size := 64
	mut img := image.Image.new(u32(size), u32(size), .rgba8_unorm)
	for y in 0 .. size {
		for x in 0 .. size {
			dx := (f32(x) + 0.5) / f32(size) - 0.5
			dy := (f32(y) + 0.5) / f32(size) - 0.5
			k := f32(stdmath.max(0, 1 - 2 * stdmath.sqrt(dx * dx + dy * dy)))
			o := (y * size + x) * 4
			img.data[o] = u8(40 + 200 * k)
			img.data[o + 1] = u8(30 + 150 * k)
			img.data[o + 2] = u8(20 + 80 * k)
			img.data[o + 3] = 255
		}
	}
	return img
}

// volume_voxels is a 2x2x2 grid of ambient cubes, a uniform warm light.
fn volume_voxels() image.Image {
	mut img := image.Image.new_3d(2, 4, 6, .rgba32_float)
	for i in 0 .. 2 * 4 * 6 {
		unsafe {
			p := &f32(&img.data[i * 16])
			p[0], p[1], p[2], p[3] = 0.4, 0.3, 0.15, 1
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
	mut images := s.images.get_mut()
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(0, 4, 8).looking_at(math.Vec3{0, 0.5, 0}, math.vec3_y))
	// The static floor with its baked lightmap, addressed by UV_1 (a copy
	// of UV_0 here; Bevy's baked scene has its own).
	mut floor := mesh.plane(shape.Plane3d{ half_size: math.Vec2{5, 5} }, mesh.PlaneMeshOptions{})
	uv0 := floor.attribute(mesh.attribute_uv_0) or { return error('the plane has no UV_0') }
	floor.insert_attribute(mesh.attribute_uv_1, uv0)
	s.commands.spawn(mesh.Mesh3d{meshes.add(floor)})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color:        color.srgb(0.8, 0.8, 0.8)
			lightmap_exposure: 5000
		})})
		.insert(pbr.Lightmap{
			image: images.add(baked_lightmap())
		})
	// The dynamic sphere.
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.sphere(shape.Sphere{ radius: 1 }, mesh.SphereMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color: color.srgb(0.8, 0.8, 0.8)
		})})
		.insert(transform.from_xyz(0, 1.5, 0))
	s.probe.get_mut().volume = s.commands.spawn(light.IrradianceVolume{
		voxels:                     images.add(volume_voxels())
		intensity:                  1500
		affects_lightmapped_meshes: false
	})
		.insert(transform.Transform{
			translation: math.Vec3{0, 2.5, 0}
			scale:       math.Vec3{10, 5, 10}
		}).id()
}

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
				s.probe.get_mut().gl41 = dialect == .glsl410
			}
			s.commands.spawn(render.Screenshot{ path: capture_path(with_volume) })
		}
		12 {
			if e := s.probe.get().volume {
				s.commands.entity(e).despawn()
			}
		}
		20 {
			s.commands.spawn(render.Screenshot{ path: capture_path(without_volume) })
		}
		24 {
			s.exit.write(app.AppExit.success())
		}
		else {}
	}
}

fn mean_luminance(img &image.Image, m math.Mat4, c math.Vec3, radius f32) f64 {
	centre := m.project_point3(c)
	cx := (centre.x * 0.5 + 0.5) * f32(img.width)
	cy := (0.5 - centre.y * 0.5) * f32(img.height)
	mut sum, mut n := 0.0, 0
	for y in int(cy - radius) .. int(cy + radius) + 1 {
		for x in int(cx - radius) .. int(cx + radius) + 1 {
			p := img.pixel_rgba8(u32(x), u32(y))
			sum += 0.2126 * f64(p[0]) + 0.7152 * f64(p[1]) + 0.0722 * f64(p[2])
			n++
		}
	}
	return sum / n
}

fn check(p &Probe) ! {
	a := image.decode(os.read_bytes(capture_path(with_volume))!, .png, false)!
	b := image.decode(os.read_bytes(capture_path(without_volume))!, .png, false)!
	m := p.clip_from_world
	// The floor in front of the sphere, inside the baked pool of light.
	floor_a := mean_luminance(&a, m, math.Vec3{0, 0, 2}, 10)
	floor_b := mean_luminance(&b, m, math.Vec3{0, 0, 2}, 10)
	sphere_a := mean_luminance(&a, m, math.Vec3{0, 1.5, 1}, 10)
	sphere_b := mean_luminance(&b, m, math.Vec3{0, 1.5, 1}, 10)
	// The clear colour, at the top-left corner.
	bg := a.pixel_rgba8(4, 4)
	background := 0.2126 * f64(bg[0]) + 0.7152 * f64(bg[1]) + 0.0722 * f64(bg[2])
	if floor_a < background + 20 {
		return error('the lightmapped floor is not lit (${floor_a:.1}, background ${background:.1})')
	}
	if stdmath.abs(floor_a - floor_b) > 0.5 {
		return error('the volume changes the lightmapped floor: ${floor_a:.1} against ${floor_b:.1}')
	}
	if p.gl41 {
		if stdmath.abs(sphere_a - sphere_b) > 0.5 {
			return error('irradiance volumes should be off on GL 4.1')
		}
		println('GL 4.1: irradiance volumes off; floor ${floor_a:.1}')
		return
	}
	if sphere_a < sphere_b + 10 {
		return error('the volume does not light the sphere: ${sphere_a:.1} against ${sphere_b:.1}')
	}
	println('floor ${floor_a:.1} with the volume, ${floor_b:.1} without; sphere ${sphere_a:.1} against ${sphere_b:.1}')
}
