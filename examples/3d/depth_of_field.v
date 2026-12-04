// depth_of_field (Bevy's `examples/3d/depth_of_field.rs`): an HDR camera
// with bloom and `DepthOfField` focused 7 m away at f/0.125, in bokeh and
// Gaussian modes. Bevy changes the focus and f-number with the arrow keys
// and the mode with Space; this port captures the scene without depth of
// field, then in bokeh and Gaussian modes, and checks each: the object in
// focus stays sharp while the near and far objects blur.
// VOLERY_PROBE_MSAA=off renders without MSAA (Bevy's default is 4 samples;
// macOS GL 4.1 cannot sample multisampled depth, so depth of field needs it
// off there).
// Simplified from Bevy: cubes on a floor at known depths stand in for the
// DepthOfFieldExample glTF scene, and there is no help text.
import math as stdmath
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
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

const capture_dir = 'build/depth_of_field'

// Objects 7 meters away are in full focus (Bevy's `AppSettings`).
const focal_distance = f32(7.0)
// A really low f-number, to show the effect (Bevy's).
const aperture_f_stops = f32(1.0 / 8.0)

const camera_position = math.Vec3{0, 4.5, 8.25}

// The cubes' centres: one in focus, one near and one far.
const focused = math.Vec3{0, 0.5, 2}
const near = math.Vec3{-1.2, 2.5, 5.5}
const far = math.Vec3{2.5, 0.5, -6}

struct Probe {
mut:
	camera          ecs.Entity
	clip_from_world math.Mat4
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in ['sharp', 'bokeh', 'gaussian'] {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'Bevy Depth of Field Example'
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
	a.add_plugins(pbr.PbrPlugin{})
		.add_plugins(sdl.SdlPlugin{})
		.insert_resource(Probe{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('depth_of_field exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('depth_of_field: ${err}')
		exit(1)
	}
	println('DEPTH_OF_FIELD_PASS: bokeh and Gaussian blur the near and far cubes, not the focused one')
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

fn depth_of_field(mode post_process.DepthOfFieldMode) post_process.DepthOfField {
	return post_process.DepthOfField{
		mode:             mode
		focal_distance:   focal_distance
		aperture_f_stops: aperture_f_stops
	}
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	probe     ecs.ResMut[Probe]
}

fn (mut s Setup) run() ! {
	// Spawn the camera. Enable HDR and bloom, as that highlights the depth of
	// field effect. Depth of field is added after the sharp capture.
	cam := s.commands.spawn(camera.Camera3d{})
	cam.insert(render.Hdr{})
	cam.insert(transform.from_xyz(camera_position.x, camera_position.y, camera_position.z).looking_at(math.Vec3{},
		math.vec3_y))
	cam.insert(render.Tonemapping.tony_mc_mapface)
	if os.getenv('VOLERY_PROBE_MSAA') == 'off' {
		cam.insert(render.Msaa.off)
	}
	cam.insert(post_process.Bloom{
		enabled: true
	})
	s.probe.get_mut().camera = cam.id()
	mut meshes := s.meshes.get_mut()
	mut materials := s.materials.get_mut()
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{8, 16}
	}, mesh.PlaneMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color: color.srgb(0.4, 0.4, 0.45)
		})})
		.insert(transform.from_xyz(0, 0, -4))
	cube := meshes.add(mesh.cuboid(shape.Cuboid{}))
	// The near cube is small, so that each cube fits in its checked region.
	sizes := [f32(1), 0.3, 1]
	for i, p in [focused, near, far] {
		c := [color.srgb(0.9, 0.2, 0.1), color.srgb(0.1, 0.6, 0.9), color.srgb(0.9, 0.8, 0.1)][i]
		s.commands.spawn(mesh.Mesh3d{cube})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
				base_color: c
			})})
			.insert(transform.from_xyz(p.x, p.y, p.z).with_rotation(math.quat_from_rotation_y(0.6)).with_scale(math.Vec3{
				x: sizes[i]
				y: sizes[i]
				z: sizes[i]
			}))
	}
	s.commands.spawn(light.DirectionalLight{
		illuminance:         15000
		shadow_maps_enabled: true
	})
		.insert(transform.Transform{
			rotation: math.quat_from_euler(.zyx, 0, f32(stdmath.pi) * -0.15, f32(stdmath.pi) * -0.3)
		})
}

// Capture takes the sharp frame, then the bokeh and Gaussian frames (in
// place of Bevy's Space key).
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
	cam := s.probe.get().camera
	match s.frames.get().count {
		10 {
			ctx := render.context()
			v := ctx.views[0]
			s.probe.get_mut().clip_from_world = v.clip_from_view.mul_mat4(v.world_from_view.inverse())
			s.commands.spawn(render.Screenshot{ path: capture_path('sharp') })
		}
		12 {
			s.commands.entity(cam).insert(depth_of_field(.bokeh))
		}
		20 {
			s.commands.spawn(render.Screenshot{ path: capture_path('bokeh') })
		}
		22 {
			s.commands.entity(cam).insert(depth_of_field(.gaussian))
		}
		30 {
			s.commands.spawn(render.Screenshot{ path: capture_path('gaussian') })
		}
		34 {
			s.exit.write(app.AppExit.success())
		}
		else {}
	}
}

fn luma(p [4]u8) f64 {
	return 0.2126 * f64(p[0]) + 0.7152 * f64(p[1]) + 0.0722 * f64(p[2])
}

// sharpness is the edge strength in a square around the projection of `p`:
// the 99.9th percentile of the luma steps between neighbouring pixels, which
// falls as the region's edges blur.
fn sharpness(img &image.Image, m math.Mat4, p math.Vec3, half int) f64 {
	ndc := m.project_point3(p)
	cx := int((ndc.x * 0.5 + 0.5) * f32(img.width))
	cy := int((0.5 - ndc.y * 0.5) * f32(img.height))
	mut steps := []f64{}
	for y in cy - half .. cy + half {
		for x in cx - half .. cx + half {
			if x < 0 || y < 0 || x + 1 >= int(img.width) || y + 1 >= int(img.height) {
				continue
			}
			l := luma(img.pixel_rgba8(u32(x), u32(y)))
			steps << stdmath.abs(l - luma(img.pixel_rgba8(u32(x + 1), u32(y))))
			steps << stdmath.abs(l - luma(img.pixel_rgba8(u32(x), u32(y + 1))))
		}
	}
	if steps.len == 0 {
		return 0
	}
	steps.sort()
	return steps[steps.len * 999 / 1000]
}

fn check(p &Probe) ! {
	m := p.clip_from_world
	sharp := image.decode(os.read_bytes(capture_path('sharp'))!, .png, false)!
	half := int(sharp.height / 6)
	for mode in ['bokeh', 'gaussian'] {
		img := image.decode(os.read_bytes(capture_path(mode))!, .png, false)!
		for name, pos in {
			'focused': focused
			'near':    near
			'far':     far
		} {
			// The far cube's region stays below the floor's horizon.
			h := if name == 'far' { half / 2 } else { half }
			before := sharpness(&sharp, m, pos, h)
			after := sharpness(&img, m, pos, h)
			ratio := after / before
			println('${mode} ${name}: sharpness ${before:.2f} -> ${after:.2f} (${ratio:.2f})')
			if name == 'focused' && ratio < 0.6 {
				return error('${mode}: the focused cube blurred (${ratio:.2f})')
			}
			if name != 'focused' && ratio > 0.45 {
				return error('${mode}: the ${name} cube is not blurred (${ratio:.2f})')
			}
		}
	}
}
