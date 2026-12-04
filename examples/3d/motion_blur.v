// motion_blur (Bevy's `examples/3d/motion_blur.rs`): per-object motion blur
// on a camera chasing a car around a race track, with `MotionBlur`
// (shutter angle 1, 2 samples). Bevy changes the settings and camera mode
// with the keyboard; this port renders the same frame twice, without and
// with motion blur, and checks that the scenery rushing past the camera
// blurs while the chased car, which moves with the camera, stays sharp.
// The scene moves by frame (1/60 s per frame) rather than by wall-clock
// time, so both runs draw the same frame.
// VOLERY_PROBE_MSAA=off turns MSAA off, as Bevy's example does on WebGL2
// (macOS GL 4.1 cannot sample multisampled depth, so it needs it off).
// Simplified from Bevy: the wheels do not spin and carry no logo texture,
// the camera only chases (no Track mode), and there is no help text.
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

const capture_dir = 'build/motion_blur'
const capture_frame = u64(40)
const n_cars = 20
const n_cones = 100
const n_trees = 30

struct Run {
	blur bool
}

// Moves is a car's place in the race (Bevy's `Moves`).
struct Moves {
	offset f32
}

// CameraTracked marks the car the camera chases (Bevy's).
struct CameraTracked {}

// ChaseCamera marks the camera (Bevy's queries select it by `Camera3d`; a
// local marker avoids a pinned-V generic naming bug with that filter).
struct ChaseCamera {}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for blur in [false, true] {
		path := capture_path(blur)
		os.rm(path) or {}
		mut a := app.App.new()
		a.add_plugins(volery.DefaultPlugins{})
			.add_plugins(window.WindowPlugin{
				primary_window: window.Window{
					title:      'motion_blur'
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
			.insert_resource(Run{ blur: blur })
		a.add_systems(app.startup, ecs.system(Setup{}))
			.add_systems(app.update, ecs.system(MoveCars{}))
			.add_systems(app.update, ecs.system(MoveCamera{}).after(ecs.system_set[MoveCars]()))
			.add_systems(app.update, ecs.system(Capture{}))
		if a.run().is_error() {
			eprintln('motion_blur exited with an application error')
			exit(1)
		}
		if sdl.interactive() {
			return
		}
	}
	check() or {
		eprintln('motion_blur: ${err}')
		exit(1)
	}
	println('MOTION_BLUR_PASS: the scenery blurs, the chased car stays sharp')
}

fn capture_path(blur bool) string {
	return os.join_path(capture_dir, if blur { 'blur.png' } else { 'sharp.png' })
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	images    ecs.ResMut[asset.Assets[image.Image]]
	run       ecs.Res[Run]
}

fn (mut s Setup) run() ! {
	// Add the `MotionBlur` component to a camera to enable motion blur.
	// Motion blur requires the motion vector prepass, which it adds.
	cam := s.commands.spawn(camera.Camera3d{})
	cam.insert(ChaseCamera{})
	// MSAA and motion blur together are not compatible on WebGL2 (and macOS
	// GL 4.1).
	if os.getenv('VOLERY_PROBE_MSAA') == 'off' {
		cam.insert(render.Msaa.off)
	}
	if s.run.get().blur {
		cam.insert(post_process.MotionBlur{
			shutter_angle: 1.0
			samples:       2
		})
	}
	s.commands.insert_resource(light.GlobalAmbientLight{
		color:      color.color_white
		brightness: 300.0
	})
	s.commands.spawn(light.DirectionalLight{
		illuminance:         3000.0
		shadow_maps_enabled: true
	})
		.insert(transform.Transform{}.looking_to(math.Vec3{-1.0, -0.7, -1.0}, math.vec3_x))
	mut meshes := s.meshes.get_mut()
	mut materials := s.materials.get_mut()
	// Sky
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.sphere(shape.Sphere{}, mesh.SphereMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			unlit:      true
			base_color: color.linear_rgb(0.1, 0.6, 1.0)
		})})
		.insert(transform.Transform{}.with_scale(math.Vec3{-4000, -4000, -4000}))
	// Ground
	uv_size := f32(4000.0)
	plane := mesh.plane(shape.Plane3d{}, mesh.PlaneMeshOptions{}).with_inserted_attribute(mesh.attribute_uv_0,
		mesh.float32x2([[uv_size, 0]!, [f32(0), 0]!, [f32(0), uv_size]!, [uv_size, uv_size]!]))
	s.commands.spawn(mesh.Mesh3d{meshes.add(plane)})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color:           color.color_white
			perceptual_roughness: 1.0
			base_color_texture:   pbr.MaterialTexture{
				handle: s.images.get_mut().add(uv_debug_texture())
			}
		})})
		.insert(transform.from_xyz(0, -0.65, 0).with_scale(math.Vec3{80, 80, 80}))
	s.spawn_cars()
	s.spawn_trees()
	s.spawn_barriers()
}

fn (mut s Setup) spawn_cars() {
	mut meshes := s.meshes.get_mut()
	mut materials := s.materials.get_mut()
	box_mesh := meshes.add(mesh.cuboid(shape.Cuboid{
		half_size: math.Vec3{0.15, 0.075, 0.275}
	}))
	cylinder := meshes.add(mesh.cylinder(shape.Cylinder{}, mesh.CylinderMeshOptions{}))
	wheel_matl := materials.add(pbr.StandardMaterial{
		base_color: color.color_white
	})
	mut colors := []asset.Handle[pbr.StandardMaterial]{}
	for c in [color.linear_rgb(1.0, 0.0, 0.0), color.linear_rgb(1.0, 1.0, 0.0), color.color_black,
		color.linear_rgb(0.0, 0.0, 1.0), color.linear_rgb(0.0, 1.0, 0.0),
		color.linear_rgb(1.0, 0.0, 1.0), color.linear_rgb(0.5, 0.5, 0.0),
		color.linear_rgb(1.0, 0.5, 0.0)] {
		colors << materials.add(pbr.StandardMaterial{
			base_color: c
		})
	}
	for i in 0 .. n_cars {
		matl := colors[i % colors.len]
		mut children := []ecs.Entity{}
		children << s.commands.spawn(mesh.Mesh3d{box_mesh})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{matl})
			.insert(transform.from_xyz(0.0, 0.08, 0.03).with_scale(math.Vec3{1.0, 1.0, 0.5}))
			.id()
		for wheel in [[f32(1), 1], [f32(1), -1], [f32(-1), 1], [f32(-1), -1]] {
			children << s.commands.spawn(mesh.Mesh3d{cylinder})
				.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{wheel_matl})
				.insert(transform.from_xyz(0.14 * wheel[0], -0.045, 0.15 * wheel[1]).with_scale(math.Vec3{0.15, 0.04, 0.15}).with_rotation(math.quat_from_rotation_z(f32(stdmath.pi / 2))))
				.id()
		}
		car := s.commands.spawn(mesh.Mesh3d{box_mesh})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{matl})
			.insert(transform.Transform{}.with_scale(math.Vec3{0.5, 0.5, 0.5}))
			.insert(Moves{f32(i) * 2.0})
		car.add_children(children)
		if i == 0 {
			car.insert(CameraTracked{})
		}
	}
}

fn (mut s Setup) spawn_barriers() {
	mut meshes := s.meshes.get_mut()
	mut materials := s.materials.get_mut()
	capsule := meshes.add(mesh.capsule3d(shape.Capsule3d{}, mesh.Capsule3dMeshOptions{}))
	matl := materials.add(pbr.StandardMaterial{
		base_color:  color.srgb_u8(255, 87, 51)
		reflectance: 1.0
	})
	for offset in [f32(0.04), -0.04] {
		for i in 0 .. n_cones {
			pos := race_track_pos(offset, f32(i) / f32(n_cones) * f32(stdmath.pi) * 2.0)
			s.commands.spawn(mesh.Mesh3d{capsule})
				.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{matl})
				.insert(transform.from_xyz(pos.x, -0.65, pos.y).with_scale(math.Vec3{0.07, 0.07, 0.07}))
		}
	}
}

fn (mut s Setup) spawn_trees() {
	mut meshes := s.meshes.get_mut()
	mut materials := s.materials.get_mut()
	capsule := meshes.add(mesh.capsule3d(shape.Capsule3d{}, mesh.Capsule3dMeshOptions{}))
	sphere := meshes.add(mesh.sphere(shape.Sphere{}, mesh.SphereMeshOptions{}))
	leaves := materials.add(pbr.StandardMaterial{
		base_color: color.linear_rgb(0.0, 1.0, 0.0)
	})
	trunk := materials.add(pbr.StandardMaterial{
		base_color: color.linear_rgb(0.4, 0.2, 0.2)
	})
	for offset in [f32(0.07), -0.07] {
		for i in 0 .. n_trees {
			pos := race_track_pos(offset, f32(i) / f32(n_trees) * f32(stdmath.pi) * 2.0)
			s.commands.spawn(mesh.Mesh3d{sphere})
				.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{leaves})
				.insert(transform.from_xyz(pos.x, -0.3, pos.y).with_scale(math.Vec3{0.3, 0.3, 0.3}))
			s.commands.spawn(mesh.Mesh3d{capsule})
				.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{trunk})
				.insert(transform.from_xyz(pos.x, -0.5, pos.y).with_scale(math.Vec3{0.05, 0.3, 0.05}))
		}
	}
}

// race_track_pos is Bevy's track: a Lissajous curve, offset sideways.
fn race_track_pos(offset f32, t f32) math.Vec2 {
	x_tweak := f32(2.0)
	y_tweak := f32(3.0)
	scale := f32(8.0)
	x0 := f32(stdmath.sin(x_tweak * t))
	y0 := f32(stdmath.cos(y_tweak * t))
	dx := x_tweak * f32(stdmath.cos(x_tweak * t))
	dy := y_tweak * -f32(stdmath.sin(y_tweak * t))
	dl := f32(stdmath.hypot(dx, dy))
	x := x0 + offset * dy / dl
	y := y0 - offset * dx / dl
	return math.Vec2{x * scale, y * scale}
}

struct CarItem {
	moves &Moves
mut:
	tf &transform.Transform
}

// MoveCars drives the cars round the track (Bevy's `move_cars`, with the
// elapsed time taken from the frame count).
struct MoveCars {
	frames ecs.Res[app.FrameCount]
mut:
	cars ecs.Query[CarItem]
}

fn (mut s MoveCars) run() ! {
	elapsed := f32(s.frames.get().count) / 60.0
	for mut car in s.cars.iter_mut() {
		time := elapsed * 0.25
		mut t := time + 0.5 * car.moves.offset
		dx := f32(stdmath.cos(t))
		dz := -f32(stdmath.sin(3.0 * t))
		speed_variation := f32(stdmath.sqrt(dx * dx + dz * dz)) * 0.15
		t = t + speed_variation
		prev := car.tf.translation
		pos := race_track_pos(0.0, t)
		car.tf.translation = math.Vec3{pos.x, -0.59, pos.y}
		delta := car.tf.translation - prev
		if delta.length() > 0 {
			car.tf.look_to(delta, math.vec3_y)
		}
	}
}

struct CameraItem {
	_  ecs.With[ChaseCamera]
	no ecs.Without[CameraTracked]
mut:
	tf &transform.Transform
}

struct TrackedItem {
	_  ecs.With[CameraTracked]
	no ecs.Without[ChaseCamera]
	tf &transform.Transform
}

// MoveCamera chases the tracked car (Bevy's `move_camera`, Chase mode;
// Bevy's fov there is 1.0).
struct MoveCamera {
mut:
	cameras ecs.Query[CameraItem]
	tracked ecs.Query[TrackedItem]
	proj    ecs.Query[ProjectionItem]
}

struct ProjectionItem {
	_ ecs.With[ChaseCamera]
mut:
	projection &camera.Projection
}

fn (mut s MoveCamera) run() ! {
	car := s.tracked.single() or { return }
	mut cam := s.cameras.single_mut() or { return }
	cam.tf.translation = car.tf.translation + math.Vec3{0.0, 0.15, 0.0} + car.tf.back().mul_scalar(0.6)
	cam.tf.look_to(car.tf.forward(), math.vec3_y)
	mut p := s.proj.single_mut() or { return }
	if p.projection.is_perspective() {
		p.projection.perspective.fov = 1.0
	}
}

// Capture takes the comparison frame and exits.
struct Capture {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	run      ecs.Res[Run]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	n := s.frames.get().count
	if n == capture_frame {
		s.commands.spawn(render.Screenshot{ path: capture_path(s.run.get().blur) })
	} else if n == capture_frame + 4 {
		s.exit.write(app.AppExit.success())
	}
}

// uv_debug_texture is Bevy's 7x7 grey checker, repeating and mirrored.
fn uv_debug_texture() image.Image {
	texture_size := 7
	mut palette := [u8(164), 164, 164, 255, 168, 168, 168, 255, 153, 153, 153, 255, 139, 139, 139,
		255, 153, 153, 153, 255, 177, 177, 177, 255, 159, 159, 159, 255]
	mut img := image.Image.new(u32(texture_size), u32(texture_size), .rgba8_unorm_srgb)
	for y in 0 .. texture_size {
		offset := texture_size * y * 4
		for i, b in palette {
			img.data[offset + i] = b
		}
		// rotate_right(12)
		palette = arrays_rotate_right(palette, 12)
	}
	img.sampler = image.ImageSampler{
		is_default: false
		descriptor: image.ImageSamplerDescriptor{
			address_mode_u: .repeat
			address_mode_v: .mirror_repeat
			mag_filter:     .nearest
			min_filter:     .linear
			mipmap_filter:  .linear
		}
	}
	return img
}

fn arrays_rotate_right(a []u8, k int) []u8 {
	n := a.len
	mut out := []u8{len: n}
	for i in 0 .. n {
		out[(i + k) % n] = a[i]
	}
	return out
}

fn luma(p [4]u8) f64 {
	return 0.2126 * f64(p[0]) + 0.7152 * f64(p[1]) + 0.0722 * f64(p[2])
}

// edge_strength is the 99th percentile of the luma steps between
// neighbouring pixels in the rectangle [x0, x1) x [y0, y1) (fractions of
// the image): it falls as the region blurs.
fn edge_strength(img &image.Image, x0 f32, x1 f32, y0 f32, y1 f32) f64 {
	mut steps := []f64{}
	for y in int(y0 * f32(img.height)) .. int(y1 * f32(img.height)) - 1 {
		for x in int(x0 * f32(img.width)) .. int(x1 * f32(img.width)) - 1 {
			l := luma(img.pixel_rgba8(u32(x), u32(y)))
			steps << stdmath.abs(l - luma(img.pixel_rgba8(u32(x + 1), u32(y))))
			steps << stdmath.abs(l - luma(img.pixel_rgba8(u32(x), u32(y + 1))))
		}
	}
	steps.sort()
	return steps[steps.len * 99 / 100]
}

// mean_difference is the mean absolute luma difference of two images in
// the rectangle [x0, x1) x [y0, y1) (fractions of the image).
fn mean_difference(a &image.Image, b &image.Image, x0 f32, x1 f32, y0 f32, y1 f32) f64 {
	mut sum := f64(0)
	mut n := 0
	for y in int(y0 * f32(a.height)) .. int(y1 * f32(a.height)) {
		for x in int(x0 * f32(a.width)) .. int(x1 * f32(a.width)) {
			sum += stdmath.abs(luma(a.pixel_rgba8(u32(x), u32(y))) - luma(b.pixel_rgba8(u32(x),
				u32(y))))
			n++
		}
	}
	return sum / n
}

fn check() ! {
	sharp := image.decode(os.read_bytes(capture_path(false))!, .png, false)!
	blur := image.decode(os.read_bytes(capture_path(true))!, .png, false)!
	// The chased car, inside its outline below the centre, moves with the
	// camera: its pixels are unchanged.
	car := mean_difference(&sharp, &blur, 0.42, 0.58, 0.65, 0.85)
	// The scenery to the sides rushes past: its edges weaken.
	mut scenery_before := f64(0)
	mut scenery_after := f64(0)
	for r in [[f32(0), 0.25, 0.3, 1.0], [f32(0.75), 1.0, 0.3, 1.0]] {
		scenery_before += edge_strength(&sharp, r[0], r[1], r[2], r[3])
		scenery_after += edge_strength(&blur, r[0], r[1], r[2], r[3])
	}
	scenery := scenery_after / scenery_before
	println('car mean difference ${car:.2f}, scenery edges ${scenery_before:.1f} -> ${scenery_after:.1f} (${scenery:.2f})')
	if car > 2 {
		return error('the chased car changed (mean difference ${car:.2f})')
	}
	if scenery > 0.7 {
		return error('the scenery is not blurred (${scenery:.2f})')
	}
}
