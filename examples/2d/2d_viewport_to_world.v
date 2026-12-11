// 2d_viewport_to_world: `Camera.viewport_to_world_2d` with a camera that
// draws into a movable, resizable viewport (Bevy's 2d/2d_viewport_to_world).
// A white circle follows the cursor; a red one is drawn at the cursor
// position taken to the viewport and back (`world_to_viewport`), so it
// should sit inside the white one. A green rectangle at the world origin
// shows the camera move, a dark backdrop shows the viewport's bounds.
// Bevy prints the controls in a UI text; here they are printed to stdout.
// Bounded run: it puts the cursor in the window, captures, then holds keys
// that move and zoom the camera and move and shrink the viewport, and
// captures again. It checks the round trip, the world position against the
// camera and viewport, and in both captures the circles at the cursor, the
// rectangle at the origin and the viewport's edges.
import math as stdmath
import os
import time
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.basic
import volery.pkg.color.palettes.css
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.gizmos
import volery.pkg.gizmos_render
import volery.pkg.image
import volery.pkg.input
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.sprite_render
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.window

const win_w = 1280
const win_h = 720
// The bounded run's cursor (window coordinates, y down), the keys it holds
// from the first frame to before the second, and the frames it captures.
const cursor = math.Vec2{820, 300}
const hold_from = 25
const hold_to = 40
const held = [input.KeyCode.arrow_right, .arrow_up, .key_d, .key_s, .period, .key_j]
const capture_frames = [20, 55]

fn capture_path(i int) string {
	return 'build/2d_viewport_to_world_${i}.png'
}

// Look is what the cursor system saw, kept for the check.
struct Look {
mut:
	world_pos   math.Vec2
	world_check math.Vec2
	camera      math.Vec2 // the camera's translation
	scale       f32       // its orthographic scale
	vp_pos      math.UVec2
	vp_size     math.UVec2
}

struct Probe {
mut:
	current ?Look
	looks   []Look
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
				title:      '2d_viewport_to_world'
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
	a.add_plugins(sprite_render.ColorMaterialPlugin{})
		.add_plugins(gizmos_render.GizmoRenderPlugin{})
		.add_plugins(sdl.SdlPlugin{})
		.insert_resource(Probe{})
	if !sdl.interactive() {
		a.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{time.second / 60}))
		a.add_systems(app.first, ecs.system(BoundedInput{}))
	}
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.fixed_update, ecs.system(Controls{}))
		.add_systems(app.post_update, ecs.system(FindCursor{}).after(ecs.set(transform.TransformSystems.propagate)))
		.add_systems(app.post_update, ecs.system(DrawCursor{}).after(ecs.system_set[FindCursor]())
			.before(ecs.set(gizmos_render.GizmoRenderSystems.capture)))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('2d_viewport_to_world exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('2d_viewport_to_world: ${err}')
		exit(1)
	}
	println('2D_VIEWPORT_TO_WORLD_PASS: the cursor maps to the world and back through a moved, zoomed camera and a moved, resized viewport')
}

struct Win {
mut:
	win &window.Window
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[sprite_render.ColorMaterial]]
	windows   ecs.Query[Win]
}

fn (mut s Setup) run() ! {
	window_size := s.windows.single()!.win.resolution.physical_size()

	// Initialize centered, non-window-filling viewport
	s.commands.spawn(camera.Camera2d{}).insert(camera.Camera{
		viewport: camera.Viewport{
			physical_position: math.UVec2{window_size.x / 8, window_size.y / 8}
			physical_size:     math.UVec2{window_size.x * 3 / 4, window_size.y * 3 / 4}
		}
	})

	// Explain how to interact with the example (Bevy shows this as UI text)
	println('Move the mouse to see the circle follow your cursor.')
	println('Use the arrow keys to move the camera.')
	println('Use the comma and period keys to zoom in and out.')
	println('Use the WASD keys to move the viewport.')
	println('Use the IJKL keys to resize the viewport.')

	// Add mesh to make camera movement visible
	s.commands.spawn(mesh.Mesh2d{s.meshes.get_mut().add(mesh.rectangle(shape.rectangle(40,
		20)))})
		.insert(sprite_render.MeshMaterial2d{s.materials.get_mut().add(sprite_render.ColorMaterial.from_color(color.Color(css.green)))})
		.insert(transform.Transform{})

	// Add background to visualize viewport bounds
	s.commands.spawn(mesh.Mesh2d{s.meshes.get_mut().add(mesh.rectangle(shape.rectangle(50000,
		50000)))})
		.insert(sprite_render.MeshMaterial2d{s.materials.get_mut().add(sprite_render.ColorMaterial.from_color(color.linear_rgb(0.01,
			0.01, 0.01)))})
		.insert(transform.from_xyz(0, 0, -200))
}

struct ControlItem {
mut:
	cam        &camera.Camera
	pose       &transform.Transform
	projection &camera.Projection
}

struct Controls {
	input ecs.Res[input.ButtonInput[input.KeyCode]]
	time  ecs.Res[vtime.Time[vtime.Fixed]]
mut:
	cameras ecs.Query[ControlItem]
	windows ecs.Query[Win]
}

fn saturating_sub(a u32, b u32) u32 {
	return if a > b { a - b } else { 0 }
}

fn (mut s Controls) run() ! {
	mut c := s.cameras.single_mut()!
	keys := s.input.get()
	dt := s.time.get().delta_secs()
	fspeed := 600 * dt
	uspeed := u32(fspeed)
	window_size := s.windows.single()!.win.resolution.physical_size()

	// Camera movement controls
	if keys.pressed(.arrow_up) {
		c.pose.translation.y += fspeed
	}
	if keys.pressed(.arrow_down) {
		c.pose.translation.y -= fspeed
	}
	if keys.pressed(.arrow_left) {
		c.pose.translation.x -= fspeed
	}
	if keys.pressed(.arrow_right) {
		c.pose.translation.x += fspeed
	}

	// Camera zoom controls
	if c.projection.kind == .orthographic {
		if keys.pressed(.comma) {
			c.projection.orthographic.scale *= f32(stdmath.pow(4, dt))
		}
		if keys.pressed(.period) {
			c.projection.orthographic.scale *= f32(stdmath.pow(0.25, dt))
		}
	}

	if mut viewport := c.cam.viewport {
		// Reset viewport size on window resize
		if viewport.physical_size.x > window_size.x || viewport.physical_size.y > window_size.y {
			viewport.physical_size = math.UVec2{window_size.x * 3 / 4, window_size.y * 3 / 4}
		}

		// Viewport movement controls
		if keys.pressed(.key_w) {
			viewport.physical_position.y = saturating_sub(viewport.physical_position.y,
				uspeed)
		}
		if keys.pressed(.key_s) {
			viewport.physical_position.y += uspeed
		}
		if keys.pressed(.key_a) {
			viewport.physical_position.x = saturating_sub(viewport.physical_position.x,
				uspeed)
		}
		if keys.pressed(.key_d) {
			viewport.physical_position.x += uspeed
		}

		// Bound viewport position so it doesn't go off-screen
		viewport.physical_position = viewport.physical_position.min(window_size - viewport.physical_size)

		// Viewport size controls
		if keys.pressed(.key_i) {
			viewport.physical_size.y = saturating_sub(viewport.physical_size.y, uspeed)
		}
		if keys.pressed(.key_k) {
			viewport.physical_size.y += uspeed
		}
		if keys.pressed(.key_j) {
			viewport.physical_size.x = saturating_sub(viewport.physical_size.x, uspeed)
		}
		if keys.pressed(.key_l) {
			viewport.physical_size.x += uspeed
		}

		// Bound viewport size so it doesn't go off-screen
		viewport.physical_size = viewport.physical_size.min(window_size - viewport.physical_position).max(math.UVec2{20, 20})
		c.cam.viewport = viewport
	}
}

struct CameraItem {
	cam        &camera.Camera
	gt         &transform.GlobalTransform
	pose       &transform.Transform
	projection &camera.Projection
}

// FindCursor is the first half of Bevy's `draw_cursor`: the cursor's world
// position and its round trip through the viewport.
struct FindCursor {
mut:
	cameras ecs.Query[CameraItem]
	windows ecs.Query[Win]
	probe   ecs.ResMut[Probe]
}

fn (mut s FindCursor) run() ! {
	c := s.cameras.single()!
	mut probe := s.probe.get_mut()
	probe.current = none
	cursor_position := s.windows.single()!.win.cursor_position() or { return }
	// Calculate a world position based on the cursor's position.
	world_pos := c.cam.viewport_to_world_2d(c.gt, cursor_position) or { return }
	// To test Camera::world_to_viewport, convert result back to viewport space and then back to world space.
	viewport_check := c.cam.world_to_viewport(c.gt, world_pos.extend(0)) or { return }
	world_check := c.cam.viewport_to_world_2d(c.gt, viewport_check.xy()) or { return }
	vp := c.cam.viewport or { camera.Viewport{} }
	probe.current = Look{
		world_pos:   world_pos
		world_check: world_check
		camera:      math.Vec2{c.pose.translation.x, c.pose.translation.y}
		scale:       c.projection.orthographic.scale
		vp_pos:      vp.physical_position
		vp_size:     vp.physical_size
	}
}

// DrawCursor is the second half: it draws the circles. It takes the gizmos
// from the world, as examples/3d/mesh_ray_cast.v does.
struct DrawCursor {
mut:
	world ecs.WorldAccess
}

fn (mut s DrawCursor) run() ! {
	mut w := s.world.get_mut()
	look := w.resource[Probe]().current or { return }
	mut frame_access := w.resource_mut[gizmos.GizmoFrame]()
	mut frame := frame_access.get_mut()
	mut g := gizmos.new(mut frame, w.resource[gizmos.GizmoConfigStore]())
	g.circle_2d(look.world_pos, 10, color.Color(basic.white))
	// Should be the same as world_pos
	g.circle_2d(look.world_check, 8, color.Color(css.red))
}

// BoundedInput is the bounded run's mouse and keyboard: it puts the cursor
// in the window and holds the keys, as the window backend does for a person.
struct BoundedInput {
	frames ecs.Res[app.FrameCount]
mut:
	keys    ecs.ResMut[input.ButtonInput[input.KeyCode]]
	windows ecs.Query[Win]
}

fn (mut s BoundedInput) run() ! {
	n := int(s.frames.get().count)
	for mut w in s.windows.iter_mut() {
		w.win.set_cursor_position(cursor)
	}
	mut keys := s.keys.get_mut()
	for key in held {
		if n == hold_from {
			keys.press(key)
		} else if n == hold_to {
			keys.release(key)
		}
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
		look := probe.current or { return error('no cursor position at frame ${n}') }
		probe.looks << look
		s.commands.spawn(render.Screenshot{ path: capture_path(i) })
	}
	if n >= capture_frames.last() + 6 {
		s.exit.write(app.AppExit.success())
	}
}

fn pixel(img &image.Image, x f32, y f32) [4]u8 {
	return img.pixel_rgba8(u32(x), u32(y))
}

fn is_white(p [4]u8) bool {
	return p[0] > 170 && p[1] > 170 && p[2] > 170
}

fn is_red(p [4]u8) bool {
	return p[0] > 150 && p[1] < 80 && p[2] < 80
}

// ring_at reports whether a pixel matching `want` lies on the horizontal
// line through `centre`, within `slack` of `radius` on either side.
fn ring_at(img &image.Image, centre math.Vec2, radius f32, slack f32, want fn ([4]u8) bool) bool {
	for side in [f32(-1), 1] {
		mut found := false
		for d := radius - slack; d <= radius + slack; d += 0.5 {
			if want(pixel(img, centre.x + side * d, centre.y)) {
				found = true
				break
			}
		}
		if !found {
			return false
		}
	}
	return true
}

fn check(p &Probe) ! {
	if p.looks.len != capture_frames.len {
		return error('${p.looks.len} looks, want ${capture_frames.len}')
	}
	first, second := p.looks[0], p.looks[1]
	// The held keys moved the camera right and up, zoomed in, moved the
	// viewport right and down and made it narrower.
	if second.camera.x <= first.camera.x || second.camera.y <= first.camera.y
		|| second.scale >= first.scale || second.vp_pos.x <= first.vp_pos.x
		|| second.vp_pos.y <= first.vp_pos.y || second.vp_size.x >= first.vp_size.x {
		return error('the held keys did not move the camera and viewport: ${first} then ${second}')
	}
	for i, l in p.looks {
		img := image.decode(os.read_bytes(capture_path(i))!, .png, false)!
		sf := f32(img.width) / win_w
		// The round trip lands where it started.
		if (l.world_check - l.world_pos).length() > 0.01 {
			return error('capture ${i}: the round trip moved ${l.world_pos} to ${l.world_check}')
		}
		// One world unit is one logical pixel of the viewport times the
		// scale, centred on the camera.
		pos := math.Vec2{f32(l.vp_pos.x), f32(l.vp_pos.y)}
		size := math.Vec2{f32(l.vp_size.x), f32(l.vp_size.y)}
		centre := pos + size.mul_scalar(0.5) // physical pixels
		want := l.camera + math.Vec2{cursor.x - centre.x / sf, centre.y / sf - cursor.y}.mul_scalar(l.scale)
		if (want - l.world_pos).length() > 0.5 {
			return error('capture ${i}: the cursor is at ${l.world_pos} in the world, want ${want} (${l})')
		}
		// The circles are around the cursor.
		at := cursor.mul_scalar(sf)
		if !ring_at(img, at, 10 / l.scale * sf, 1.5 * sf, is_white) {
			return error('capture ${i}: no white circle of radius ${10 / l.scale} around the cursor')
		}
		if !ring_at(img, at, 8 / l.scale * sf, 1.5 * sf, is_red) {
			return error('capture ${i}: no red circle of radius ${8 / l.scale} around the cursor')
		}
		// The rectangle is at the world origin.
		origin := centre + math.Vec2{-l.camera.x, l.camera.y}.mul_scalar(sf / l.scale)
		g := pixel(img, origin.x, origin.y)
		if !(g[1] > 100 && g[0] < 40 && g[2] < 40) {
			return error('capture ${i}: ${g} at the world origin (${origin}), want the green rectangle')
		}
		// The backdrop fills the viewport and nothing outside it.
		for e in [math.Vec2{pos.x, centre.y}, math.Vec2{pos.x + size.x, centre.y},
			math.Vec2{centre.x, pos.y}, math.Vec2{centre.x, pos.y + size.y}] {
			out := e + (e - centre).mul_scalar(6 / (e - centre).length())
			inn := e - (e - centre).mul_scalar(6 / (e - centre).length())
			po, pi := pixel(img, out.x, out.y), pixel(img, inn.x, inn.y)
			if pi[0] > 35 || po[0] < 38 {
				return error('capture ${i}: ${pi} inside and ${po} outside the viewport edge at ${e}, want the dark backdrop and the clear colour')
			}
		}
	}
}
