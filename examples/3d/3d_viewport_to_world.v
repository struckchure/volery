// 3d_viewport_to_world: `Camera.viewport_to_world` (Bevy's
// 3d/3d_viewport_to_world). The cursor is turned into a ray from the
// camera; where the ray meets the ground plane a white circle is drawn.
// Bounded run: it puts the cursor at two places on the ground and one in
// the sky, capturing each. It checks that each ground point lies on the
// plane and projects back to the cursor, that the sky gives no point, and
// that the captures show the circle around the cursor only on the ground.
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
import volery.pkg.gizmos
import volery.pkg.gizmos_render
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

const win_w = 1280
const win_h = 720
// The bounded run's cursor positions (window coordinates, y down), from
// which frame each holds, and when each is captured.
const cursors = [math.Vec2{640, 420}, math.Vec2{480, 480}, math.Vec2{640, 30}]
const cursor_frames = [5, 25, 45]
const capture_frames = [20, 40, 60]

fn capture_path(i int) string {
	return 'build/3d_viewport_to_world_${i}.png'
}

// Hit is where the cursor's ray met the ground, and where that point
// projects back to.
struct Hit {
	point math.Vec3
	back  math.Vec2
}

struct Probe {
mut:
	current ?Hit
	hits    []?Hit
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
				title:      '3d_viewport_to_world'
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
		.add_plugins(gizmos_render.GizmoRenderPlugin{})
		.add_plugins(sdl.SdlPlugin{})
		.insert_resource(Probe{})
	if !sdl.interactive() {
		a.add_systems(app.first, ecs.system(MoveCursor{}))
	}
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(FindGround{}))
		.add_systems(app.update, ecs.system(DrawCursor{}).after(ecs.system_set[FindGround]()))
		.add_systems(app.update, ecs.system(Capture{}).after(ecs.system_set[FindGround]()))
	if a.run().is_error() {
		eprintln('3d_viewport_to_world exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('3d_viewport_to_world: ${err}')
		exit(1)
	}
	println('3D_VIEWPORT_TO_WORLD_PASS: cursor rays meet the ground where the circle is drawn; the sky gives no point')
}

// Ground marks the plane the cursor's ray is cast against.
struct Ground {}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
}

fn (mut s Setup) run() ! {
	// plane
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{10, 10}
	}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.srgb(0.3, 0.5, 0.3)
		})})
		.insert(transform.Transform{})
		.insert(Ground{})
	// light
	s.commands.spawn(light.DirectionalLight{})
		.insert(transform.from_translation(math.Vec3{1, 1, 1}).looking_at(math.Vec3{}, math.vec3_y))
	// camera
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(15, 5, 15).looking_at(math.Vec3{}, math.vec3_y))
}

struct Win {
mut:
	win &window.Window
}

struct CameraItem {
	cam &camera.Camera
	gt  &transform.GlobalTransform
}

struct GroundItem {
	is_ground ecs.With[Ground]
	gt        &transform.GlobalTransform
}

// FindGround is the first half of Bevy's `draw_cursor`: the cursor's ray
// and where it meets the ground.
struct FindGround {
mut:
	cameras ecs.Query[CameraItem]
	ground  ecs.Query[GroundItem]
	windows ecs.Query[Win]
	probe   ecs.ResMut[Probe]
}

fn (mut s FindGround) run() ! {
	c := s.cameras.single()!
	ground := s.ground.single()!.gt
	mut probe := s.probe.get_mut()
	probe.current = none
	cursor_position := s.windows.single()!.win.cursor_position() or { return }
	// Calculate a ray pointing from the camera into the world based on the cursor's position.
	ray := c.cam.viewport_to_world(c.gt, cursor_position) or { return }
	// Calculate if and where the ray is hitting the ground plane.
	point := ray.plane_intersection_point(ground.translation(), shape.infinite_plane3d(ground.up())) or {
		return
	}
	probe.current = Hit{
		point: point
		back:  c.cam.world_to_viewport(c.gt, point) or { math.Vec2{-1, -1} }
	}
}

// DrawCursor draws a circle just above the ground plane at the point. It
// takes the gizmos from the world, as examples/3d/mesh_ray_cast.v does.
struct DrawCursor {
mut:
	world ecs.WorldAccess
}

fn (mut s DrawCursor) run() ! {
	mut w := s.world.get_mut()
	hit := w.resource[Probe]().current or { return }
	up := math.vec3_y
	mut frame_access := w.resource_mut[gizmos.GizmoFrame]()
	mut frame := frame_access.get_mut()
	mut g := gizmos.new(mut frame, w.resource[gizmos.GizmoConfigStore]())
	// Bevy's `gizmos.circle` with an isometry: the XY circle turned to face
	// the ground's up direction.
	rotation := math.quat_from_rotation_arc(math.vec3_z, up)
	centre := hit.point + up.mul_scalar(0.01)
	mut points := []math.Vec3{cap: 32}
	for k in 0 .. 32 {
		angle := f32(2 * stdmath.pi) * f32(k) / 32
		points << centre + rotation.mul_vec3(math.Vec3{f32(stdmath.cos(angle)) * 0.2, f32(stdmath.sin(angle)) * 0.2, 0})
	}
	g.linestrip(points, color.color_white, true)
}

// MoveCursor is the bounded run's mouse: it sets the window's cursor
// position, as the window backend does when a person moves the mouse.
struct MoveCursor {
	frames ecs.Res[app.FrameCount]
mut:
	windows ecs.Query[Win]
}

fn (mut s MoveCursor) run() ! {
	n := int(s.frames.get().count)
	for mut w in s.windows.iter_mut() {
		mut at := ?math.Vec2(none)
		for i, from in cursor_frames {
			if n >= from {
				at = cursors[i]
			}
		}
		w.win.set_cursor_position(at)
	}
}

struct Capture {
	frames ecs.Res[app.FrameCount]
mut:
	commands ecs.Commands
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
		mut probe := s.probe.get_mut()
		probe.hits << probe.current
		s.commands.spawn(render.Screenshot{ path: capture_path(i) })
	}
	if n >= capture_frames.last() + 6 {
		s.exit.write(app.AppExit.success())
	}
}

// white_near counts the white pixels within `r` logical pixels of a window
// position, and reports whether the position itself is white.
fn white_near(img &image.Image, at math.Vec2, r f32) (int, bool) {
	sf := f32(img.width) / win_w
	is_white := fn (p [4]u8) bool {
		return p[0] > 150 && p[1] > 150 && p[2] > 150
	}
	mut n := 0
	for y := at.y - r; y <= at.y + r; y += 0.5 {
		for x := at.x - r; x <= at.x + r; x += 0.5 {
			if is_white(img.pixel_rgba8(u32(x * sf), u32(y * sf))) {
				n++
			}
		}
	}
	return n, is_white(img.pixel_rgba8(u32(at.x * sf), u32(at.y * sf)))
}

fn check(p &Probe) ! {
	if p.hits.len != cursors.len {
		return error('${p.hits.len} captures, want ${cursors.len}')
	}
	for i, maybe in p.hits {
		img := image.decode(os.read_bytes(capture_path(i))!, .png, false)!
		whites, centre := white_near(img, cursors[i], 24)
		if i == 2 {
			// The ray through the top of the window points above the horizon.
			if hit := maybe {
				return error('cursor ${i} in the sky hit the ground at ${hit.point}')
			}
			if whites > 0 {
				return error('capture ${i}: ${whites} white pixels near the cursor in the sky, want no circle')
			}
			continue
		}
		hit := maybe or { return error('cursor ${i} at ${cursors[i]} did not hit the ground') }
		if stdmath.abs(hit.point.y) > 1e-3 || stdmath.abs(hit.point.x) > 10
			|| stdmath.abs(hit.point.z) > 10 {
			return error('cursor ${i}: ${hit.point} is not on the ground plane')
		}
		if (hit.back - cursors[i]).length() > 0.05 {
			return error('cursor ${i}: the point projects to ${hit.back}, want ${cursors[i]}')
		}
		// A ring around the cursor: white pixels near it, none at it.
		if whites < 20 || centre {
			return error('capture ${i}: ${whites} white pixels near the cursor (white at it: ${centre}), want a circle around it')
		}
	}
}
