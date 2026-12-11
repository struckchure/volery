// generate_custom_mesh: a cube built vertex by vertex, with a custom UV
// mapping into a texture, and the UVs changed at run time (Bevy's
// 3d/generate_custom_mesh). The texture has four bands, red, green, blue
// and yellow from the top; the cube's top face maps into the red band and
// its sides into the green, and Space moves every UV half the texture down
// (blue top, yellow sides) and back. X, Y and Z rotate the cube, R resets
// it. Bevy shows the controls in a UI text; here they are printed.
// Bounded run: it captures the cube, presses Space and captures, holds X
// and captures, presses R and captures; it checks the face colours where
// the face centres project, the rotation, and that R restores the view.
import math as stdmath
import os
import time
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
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.window

const win_w = 1280
const win_h = 720
// The bounded run: keys pressed on a frame (released on the next), a key
// held over frames, and the frames captured.
const presses = {
	25: input.KeyCode.space
	80: input.KeyCode.key_r
}
const hold_x_from = 40
const hold_x_to = 70 // exclusive: X is down for 30 frames
const capture_frames = [20, 35, 75, 90]

fn capture_path(i int) string {
	return 'build/generate_custom_mesh_${i}.png'
}

// Shot is one capture: where the visible face centres were on screen and
// the cube's rotation.
struct Shot {
	top      math.Vec2
	right    math.Vec2
	back     math.Vec2
	rotation math.Quat
}

struct Probe {
mut:
	shots []Shot
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	for i in 0 .. capture_frames.len {
		os.rm(capture_path(i)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'generate_custom_mesh'
				resolution: window.WindowResolution.new(win_w, win_h)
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
	if !sdl.interactive() {
		a.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{time.second / 60}))
		a.add_systems(app.pre_update, ecs.system(PressKeys{}))
	}
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(InputHandler{}))
		.add_systems(app.update, ecs.system(Capture{}).after(ecs.system_set[InputHandler]()))
	if a.run().is_error() {
		eprintln('generate_custom_mesh exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('generate_custom_mesh: ${err}')
		exit(1)
	}
	println('GENERATE_CUSTOM_MESH_PASS: the custom cube shows its UV bands, Space swaps them, X rotates and R resets')
}

// CustomUV is a "marker" component for the custom mesh. Marker components
// are often used for filtering entities in queries with `With`; they carry
// no data.
struct CustomUV {}

struct Setup {
	server ecs.Res[asset.AssetServer]
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
}

fn (mut s Setup) run() ! {
	// Import the custom texture.
	custom_texture_handle := s.server.get().load[image.Image]('textures/array_texture.png')
	// Create and save a handle to the mesh.
	cube_mesh_handle := s.meshes.get_mut().add(create_cube_mesh())

	// Render the mesh with the custom texture, and add the marker.
	s.commands.spawn(mesh.Mesh3d{cube_mesh_handle})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color_texture: pbr.MaterialTexture{
				handle: custom_texture_handle
			}
		})})
		.insert(transform.Transform{})
		.insert(CustomUV{})

	// Transform for the camera and lighting, looking at (0,0,0) (the position of the mesh).
	camera_and_light_transform := transform.from_xyz(1.8, 1.8, 1.8).looking_at(math.Vec3{},
		math.vec3_y)

	// Camera in 3D space.
	s.commands.spawn(camera.Camera3d{}).insert(camera_and_light_transform)

	// Light up the scene.
	s.commands.spawn(light.PointLight{}).insert(camera_and_light_transform)

	// Describe the controls (Bevy shows this as UI text).
	println('Controls:\nSpace: Change UVs\nX/Y/Z: Rotate\nR: Reset orientation')
}

struct MeshItem {
	is_custom ecs.With[CustomUV]
	mesh      &mesh.Mesh3d
mut:
	pose &transform.Transform
}

// InputHandler receives input from the user; see examples/input/ for more
// about user input.
struct InputHandler {
	keyboard_input ecs.Res[input.ButtonInput[input.KeyCode]]
	time           ecs.Res[vtime.Time[vtime.Virtual]]
mut:
	meshes ecs.ResMut[asset.Assets[mesh.Mesh]]
	query  ecs.Query[MeshItem]
}

fn (mut s InputHandler) run() ! {
	keys := s.keyboard_input.get()
	dt := s.time.get().delta_secs()
	for mut item in s.query.iter_mut() {
		if keys.just_pressed(.space) {
			mut m := s.meshes.get_mut().get_mut(item.mesh.handle.id) or { continue }
			toggle_texture(mut m)
		}
		if keys.pressed(.key_x) {
			item.pose.rotate_x(dt / 1.2)
		}
		if keys.pressed(.key_y) {
			item.pose.rotate_y(dt / 1.2)
		}
		if keys.pressed(.key_z) {
			item.pose.rotate_z(dt / 1.2)
		}
		if keys.pressed(.key_r) {
			item.pose.look_to(math.vec3_neg_z, math.vec3_y)
		}
	}
}

fn create_cube_mesh() mesh.Mesh {
	// Keep the mesh data accessible in future frames to be able to mutate it in toggle_texture.
	return mesh.Mesh.new(.triangle_list, image.RenderAssetUsages{
		main_world:   true
		render_world: true
	})
		.with_inserted_attribute(
		// Each array is an [x, y, z] coordinate in local space.
		// The camera coordinate space is right-handed x-right, y-up, z-back. This means "forward" is -Z.
		// Meshes always rotate around their local [0, 0, 0] when a rotation is applied to their Transform.
		// By centering our mesh around the origin, rotating the mesh preserves its center of mass.
		mesh.attribute_position, mesh.float32x3([
			// top (facing towards +y)
			[f32(-0.5), 0.5, -0.5]!, // vertex with index 0
			[f32(0.5), 0.5, -0.5]!, // vertex with index 1
			[f32(0.5), 0.5, 0.5]!, // etc. until 23
			[f32(-0.5), 0.5, 0.5]!,
			// bottom   (-y)
			[f32(-0.5), -0.5, -0.5]!,
			[f32(0.5), -0.5, -0.5]!,
			[f32(0.5), -0.5, 0.5]!,
			[f32(-0.5), -0.5, 0.5]!,
			// right    (+x)
			[f32(0.5), -0.5, -0.5]!,
			[f32(0.5), -0.5, 0.5]!,
			[f32(0.5), 0.5, 0.5]!, // This vertex is at the same position as vertex with index 2, but they'll have different UV and normal
			[f32(0.5), 0.5, -0.5]!,
			// left     (-x)
			[f32(-0.5), -0.5, -0.5]!,
			[f32(-0.5), -0.5, 0.5]!,
			[f32(-0.5), 0.5, 0.5]!,
			[f32(-0.5), 0.5, -0.5]!,
			// back     (+z)
			[f32(-0.5), -0.5, 0.5]!,
			[f32(-0.5), 0.5, 0.5]!,
			[f32(0.5), 0.5, 0.5]!,
			[f32(0.5), -0.5, 0.5]!,
			// forward  (-z)
			[f32(-0.5), -0.5, -0.5]!,
			[f32(-0.5), 0.5, -0.5]!,
			[f32(0.5), 0.5, -0.5]!,
			[f32(0.5), -0.5, -0.5]!,
		]))
		.with_inserted_attribute(
		// Set-up UV coordinates to point to the upper (V < 0.5) part of the texture.
		// Take a look at the custom image (assets/textures/array_texture.png)
		// so the UV coords will make more sense
		// Note: (0.0, 0.0) = Top-Left in UV mapping, (1.0, 1.0) = Bottom-Right in UV mapping
		mesh.attribute_uv_0, mesh.float32x2([
			// Assigning the UV coords for the top side.
			[f32(0.0), 0.2]!,
			[f32(0.0), 0.0]!,
			[f32(1.0), 0.0]!,
			[f32(1.0), 0.2]!,
			// Assigning the UV coords for the bottom side.
			[f32(0.0), 0.45]!,
			[f32(0.0), 0.25]!,
			[f32(1.0), 0.25]!,
			[f32(1.0), 0.45]!,
			// Assigning the UV coords for the right side.
			[f32(1.0), 0.45]!,
			[f32(0.0), 0.45]!,
			[f32(0.0), 0.2]!,
			[f32(1.0), 0.2]!,
			// Assigning the UV coords for the left side.
			[f32(1.0), 0.45]!,
			[f32(0.0), 0.45]!,
			[f32(0.0), 0.2]!,
			[f32(1.0), 0.2]!,
			// Assigning the UV coords for the back side.
			[f32(0.0), 0.45]!,
			[f32(0.0), 0.2]!,
			[f32(1.0), 0.2]!,
			[f32(1.0), 0.45]!,
			// Assigning the UV coords for the forward side.
			[f32(0.0), 0.45]!,
			[f32(0.0), 0.2]!,
			[f32(1.0), 0.2]!,
			[f32(1.0), 0.45]!,
		]))
		.with_inserted_attribute(
		// For meshes with flat shading, normals are orthogonal (pointing out) from the direction of
		// the surface.
		// Normals are required for correct lighting calculations.
		// Each array represents a normalized vector, which length should be equal to 1.0.
		mesh.attribute_normal, mesh.float32x3(face_normals()))
		.with_inserted_indices(
		// Create the triangles out of the 24 vertices we created.
		// To construct a square, we need 2 triangles, therefore 12 triangles in total.
		// To construct a triangle, we need the indices of its 3 defined vertices, adding them one
		// by one, in a counter-clockwise order (relative to the position of the viewer, the order
		// should appear counter-clockwise from the front of the triangle, in this case from outside the cube).
		//
		// The first two defined triangles look like this (marked with the vertex indices,
		// and the axis), when looking down at the top (+y) of the cube:
		//   -Z
		//   ^
		// 0---1
		// |  /|
		// | / | -> +X
		// |/  |
		// 3---2
		//
		// The right face's (+x) triangles look like this, seen from the outside of the cube.
		//   +Y
		//   ^
		// 10--11
		// |  /|
		// | / | -> -Z
		// |/  |
		// 9---8
		//
		// The back face's (+z) triangles look like this, seen from the outside of the cube.
		//   +Y
		//   ^
		// 17--18
		// |\  |
		// | \ | -> +X
		// |  \|
		// 16--19
		mesh.indices_u32([
			u32(0),
			3,
			1,
			1,
			3,
			2, // triangles making up the top (+y) facing side.
			4,
			5,
			7,
			5,
			6,
			7, // bottom (-y)
			8,
			11,
			9,
			9,
			11,
			10, // right (+x)
			12,
			13,
			15,
			13,
			14,
			15, // left (-x)
			16,
			19,
			17,
			17,
			19,
			18, // back (+z)
			20,
			21,
			23,
			21,
			22,
			23, // forward (-z)
		]))
}

// face_normals gives each face's four vertices its outward normal: top
// (+y), bottom (-y), right (+x), left (-x), back (+z), forward (-z).
fn face_normals() [][3]f32 {
	faces := [[f32(0), 1, 0]!, [f32(0), -1, 0]!, [f32(1), 0, 0]!, [f32(-1), 0, 0]!, [f32(0), 0,
		1]!, [f32(0), 0, -1]!]
	mut out := [][3]f32{cap: 24}
	for n in faces {
		for _ in 0 .. 4 {
			out << n
		}
	}
	return out
}

// toggle_texture changes the UV mapping of the mesh, to apply the other
// half of the texture. Volery has no `attribute_mut`, so the UVs are read,
// changed and inserted again.
fn toggle_texture(mut mesh_to_change mesh.Mesh) {
	values := mesh_to_change.attribute(mesh.attribute_uv_0) or { return }
	// The format of the UV coordinates should be Float32x2.
	mut uvs := values.as_float2() or { panic('Unexpected vertex format, expected Float32x2.') }
	// Iterate over the UV coordinates, and change them as we want.
	for mut uv_coord in uvs {
		// If the UV coordinate points to the upper part of the texture...
		if uv_coord[1] + 0.5 < 1.0 {
			// ... point to the equivalent lower part instead,
			uv_coord[1] += 0.5
		} else {
			// else, point back to the upper part.
			uv_coord[1] -= 0.5
		}
	}
	mesh_to_change.insert_attribute(mesh.attribute_uv_0, mesh.float32x2(uvs))
}

// PressKeys is the bounded run's keyboard.
struct PressKeys {
	frames ecs.Res[app.FrameCount]
mut:
	keys ecs.ResMut[input.ButtonInput[input.KeyCode]]
}

fn (mut s PressKeys) run() ! {
	n := int(s.frames.get().count)
	mut keys := s.keys.get_mut()
	if key := presses[n] {
		keys.press(key)
	}
	if key := presses[n - 1] {
		keys.release(key)
	}
	if n == hold_x_from {
		keys.press(.key_x)
	} else if n == hold_x_to {
		keys.release(.key_x)
	}
}

struct CameraItem {
	cam &camera.Camera
	gt  &transform.GlobalTransform
}

struct Capture {
	frames ecs.Res[app.FrameCount]
mut:
	commands ecs.Commands
	cameras  ecs.Query[CameraItem]
	cube     ecs.Query[MeshItem]
	probe    ecs.ResMut[Probe]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	n := int(s.frames.get().count)
	i := capture_frames.index(n)
	if i >= 0 {
		c := s.cameras.single()!
		pose := s.cube.single()!.pose
		at := fn [c, pose] (local math.Vec3) !math.Vec2 {
			return c.cam.world_to_viewport(c.gt, pose.transform_point(local))
		}
		s.probe.get_mut().shots << Shot{
			top:      at(math.Vec3{0.25, 0.5, 0.25})!
			right:    at(math.Vec3{0.5, 0, 0})!
			back:     at(math.Vec3{0, 0, 0.5})!
			rotation: pose.rotation
		}
		s.commands.spawn(render.Screenshot{ path: capture_path(i) })
	}
	if n >= capture_frames.last() + 6 {
		s.exit.write(app.AppExit.success())
	}
}

enum Band {
	red
	green
	blue
	yellow
}

// band names the dominant colour of the 17x17 logical-pixel patch around a
// window position, leaving out white, if one band's colour dominates.
fn band(img &image.Image, at math.Vec2) ?Band {
	sf := f32(img.width) / win_w
	mut sum := [3]f32{}
	mut n := 0
	for dy := -8; dy <= 8; dy++ {
		for dx := -8; dx <= 8; dx++ {
			p := img.pixel_rgba8(u32((at.x + dx) * sf), u32((at.y + dy) * sf))
			// Skip the texture's white stripes.
			lo := stdmath.min(p[0], stdmath.min(p[1], p[2]))
			hi := stdmath.max(p[0], stdmath.max(p[1], p[2]))
			if lo > 150 && hi - lo < 40 {
				continue
			}
			for k in 0 .. 3 {
				sum[k] += p[k]
			}
			n++
		}
	}
	if n < 50 {
		return none
	}
	r, g, b := sum[0] / n, sum[1] / n, sum[2] / n
	return if r > g + 30 && r > b + 30 {
		Band.red
	} else if g > r + 30 && g > b + 30 {
		Band.green
	} else if b > r + 30 && b > g + 30 {
		Band.blue
	} else if r > b + 40 && g > b + 40 {
		Band.yellow
	} else {
		none
	}
}

fn mean_difference(a &image.Image, b &image.Image) f64 {
	mut total := u64(0)
	for i in 0 .. a.data.len {
		total += u64(if a.data[i] > b.data[i] {
			a.data[i] - b.data[i]
		} else {
			b.data[i] - a.data[i]
		})
	}
	return f64(total) / a.data.len
}

fn check(p &Probe) ! {
	if p.shots.len != capture_frames.len {
		return error('${p.shots.len} captures, want ${capture_frames.len}')
	}
	mut images := []image.Image{}
	for i in 0 .. capture_frames.len {
		images << image.decode(os.read_bytes(capture_path(i))!, .png, false)!
	}
	// Before Space: a red top and green sides; after it: blue and yellow.
	want := [[Band.red, .green, .green], [Band.blue, .yellow, .yellow]]
	for i in 0 .. 2 {
		shot := p.shots[i]
		for k, at in [shot.top, shot.right, shot.back] {
			got := band(images[i], at) or {
				return error('capture ${i}: no band colour on face ${k} at ${at}')
			}
			if got != want[i][k] {
				return error('capture ${i}: face ${k} at ${at} is ${got}, want ${want[i][k]}')
			}
		}
	}
	// Holding X for 30 frames of 1/60 s turns the cube by 0.5 s / 1.2
	// about X. The top face's normal shows it.
	angle := f32(30) / 60 / 1.2
	up := p.shots[2].rotation.mul_vec3(math.vec3_y)
	if stdmath.abs(up.y - f32(stdmath.cos(angle))) > 0.01
		|| stdmath.abs(up.z - f32(stdmath.sin(angle))) > 0.01 {
		return error('after holding X the top faces ${up}, want a turn of ${angle} about X')
	}
	if mean_difference(images[1], images[2]) < 2 {
		return error('the rotated cube looks the same as before')
	}
	// R put it back: the same picture as before X.
	d := mean_difference(images[1], images[3])
	if d > 0.5 {
		return error('after R the capture differs from before X by ${d} on average')
	}
}
