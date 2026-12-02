// 3d_shapes: the 3D primitive meshes in a row, textured with a generated
// UV-debug image and lit by a point light that casts shadows (after Bevy's
// 3d/3d_shapes): cuboid, tetrahedron, capsule, torus, cylinder, cone,
// conical frustum, UV sphere. Bounded run: it checks every shape drew at
// its place, textured (not the floor's grey or the background).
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

const capture = 'build/3d_shapes.png'

const x_extent = f32(14)

struct Probe {
mut:
	clip_from_world math.Mat4
	captured        bool
	centers         []math.Vec3
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:        '3d_shapes'
				resolution:   window.WindowResolution.new(800, 450)
				present_mode: if os.getenv('VOLERY_PROBE_NO_VSYNC') == '1' {
					.immediate
				} else {
					.auto_vsync
				}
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
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('3d_shapes exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('3d_shapes: ${err}')
		exit(1)
	}
	println('3D_SHAPES_PASS: ${a.world().resource[Probe]().centers.len} shapes')
}

// uv_debug_texture is Bevy's 8x8 rainbow checker (3d_shapes'
// uv_debug_texture).
fn uv_debug_texture() image.Image {
	palette := [[u8(255), 102, 159], [u8(255), 159, 102], [u8(236), 255, 102], [u8(121), 255, 102],
		[u8(102), 255, 198], [u8(102), 198, 255], [u8(121), 102, 255], [u8(236), 102, 255]]
	mut img := image.Image.new(8, 8, .rgba8_unorm_srgb)
	for y in 0 .. 8 {
		for x in 0 .. 8 {
			c := palette[(x + 8 - y) % 8]
			o := (y * 8 + x) * 4
			img.data[o] = c[0]
			img.data[o + 1] = c[1]
			img.data[o + 2] = c[2]
			img.data[o + 3] = 255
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
	debug := s.materials.get_mut().add(pbr.StandardMaterial{
		base_color_texture: pbr.MaterialTexture{
			handle: s.images.get_mut().add(uv_debug_texture())
		}
	})
	shapes := [
		mesh.cuboid(shape.Cuboid{}),
		mesh.tetrahedron(shape.Tetrahedron{}),
		mesh.capsule3d(shape.Capsule3d{}, mesh.Capsule3dMeshOptions{}),
		mesh.torus(shape.Torus{}, mesh.TorusMeshOptions{}),
		mesh.cylinder(shape.Cylinder{}, mesh.CylinderMeshOptions{}),
		mesh.cone(shape.Cone{}, mesh.ConeMeshOptions{}),
		mesh.conical_frustum(shape.ConicalFrustum{}, mesh.ConicalFrustumMeshOptions{}),
		mesh.sphere(shape.Sphere{}, mesh.SphereMeshOptions{}),
	]
	for i, m in shapes {
		x := -x_extent / 2 + f32(i) / f32(shapes.len - 1) * x_extent
		s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(m)})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{debug})
			.insert(transform.Transform{
				translation: math.Vec3{x, 2, 0}
				rotation:    math.quat_from_rotation_x(-f32(stdmath.pi) / 4)
			})
		s.probe.get_mut().centers << math.Vec3{x, 2, 0}
	}
	s.commands.spawn(light.PointLight{
		shadow_maps_enabled: true
		intensity:           10000000
		range:               100
		shadow_depth_bias:   0.2
	})
		.insert(transform.from_xyz(8, 16, 8))
	// ground plane
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{
			x: 25
			y: 25
		}
	}, mesh.PlaneMeshOptions{ subdivisions_x: 10, subdivisions_z: 10 }))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.srgb(0.3, 0.3, 0.3)
		})})
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(0, 7, 14).looking_at(math.Vec3{0, 1, 0}, math.vec3_y))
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
	if n == 10 {
		v := render.context().views[0]
		mut p := s.probe.get_mut()
		p.clip_from_world = v.clip_from_view.mul_mat4(v.world_from_view.inverse())
		p.captured = true
		s.commands.spawn(render.Screenshot{ path: capture })
	}
	if n >= 16 {
		s.exit.write(app.AppExit.success())
	}
}

// saturated reports a coloured pixel: the debug texture is saturated, the
// floor and background are grey.
fn saturated(p [4]u8) bool {
	hi := stdmath.max(int(p[0]), stdmath.max(int(p[1]), int(p[2])))
	lo := stdmath.min(int(p[0]), stdmath.min(int(p[1]), int(p[2])))
	return hi - lo > 40
}

fn check(p &Probe) ! {
	if !p.captured {
		return error('no capture')
	}
	img := image.decode(os.read_bytes(capture)!, .png, false)!
	names := ['cuboid', 'tetrahedron', 'capsule', 'torus', 'cylinder', 'cone', 'conical frustum',
		'sphere']
	for i, c in p.centers {
		ndc := p.clip_from_world.project_point3(c)
		cx := int((ndc.x * 0.5 + 0.5) * f32(img.width))
		cy := int((0.5 - ndc.y * 0.5) * f32(img.height))
		// The torus has a hole at its centre: look in a small window.
		r := int(img.width / 80)
		mut found := 0
		for dy := -r; dy <= r; dy++ {
			for dx := -r; dx <= r; dx++ {
				if saturated(img.pixel_rgba8(u32(cx + dx), u32(cy + dy))) {
					found++
				}
			}
		}
		if found < r {
			return error('${names[i]} did not draw textured at (${cx}, ${cy})')
		}
	}
}
