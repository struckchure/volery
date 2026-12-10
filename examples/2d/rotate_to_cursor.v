// rotate_to_cursor: a sprite that turns to face the mouse cursor (Bevy's
// 2d/rotate_to_cursor). Bevy's ship image is not in this repository, so the
// sprite is a generated 64-pixel arrowhead pointing up.
// Bounded run: a system puts the window's cursor at three places in turn;
// it checks that the sprite's heading follows the cursor and that three
// captures show the arrowhead pointing at it.
import math as stdmath
import os
import time
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.sprite
import volery.pkg.sprite_render
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.window

const win_w = 1280
const win_h = 720
const ship_color = [u8(230), 230, 250, 255]!

// Where the bounded run puts the cursor (window coordinates, y down), from
// which app frame, and when it looks at the result.
const cursors = [math.Vec2{940, 160}, math.Vec2{240, 560}, math.Vec2{640, 700}]
const cursor_frames = [5, 30, 55]
const look_frames = [25, 50, 75]

// Player marks the sprite that faces the cursor.
struct Player {}

struct Probe {
mut:
	before   math.Vec2   // the sprite's forward vector before any cursor
	forwards []math.Vec2 // and at each look
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'rotate_to_cursor'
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
	a.add_plugins(sprite_render.SpriteRenderPlugin{})
		.add_plugins(sdl.SdlPlugin{})
		.insert_resource(Probe{})
	if !sdl.interactive() {
		a.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{time.second / 60}))
		a.add_systems(app.first, ecs.system(MoveCursor{}))
	}
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.fixed_update, ecs.system(PlayerMovement{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('rotate_to_cursor exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('rotate_to_cursor: ${err}')
		exit(1)
	}
	println('ROTATE_TO_CURSOR_PASS: the sprite faces the cursor at three places; captures show it pointing there')
}

// arrowhead is a 64x64 image of a triangle pointing up (the sprites' forward
// direction), clear around it.
fn arrowhead(c [4]u8) image.Image {
	mut img := image.Image.new(64, 64, .rgba8_unorm_srgb)
	for y in 0 .. 64 {
		for x in 0 .. 64 {
			// The point is at (32, 4); the base, 56 wide, at y = 60.
			half := f32(y - 4) * 0.5
			inside := y >= 4 && y < 60 && stdmath.abs(f32(x) + 0.5 - 32) <= half
			o := (y * 64 + x) * 4
			for k in 0 .. 3 {
				img.data[o + k] = c[k]
			}
			img.data[o + 3] = if inside { u8(255) } else { u8(0) }
		}
	}
	return img
}

struct Setup {
mut:
	commands ecs.Commands
	images   ecs.ResMut[asset.Assets[image.Image]]
}

// run adds the sprite and a 2D camera. X points right, Y up; the world
// origin is at the centre of the screen while the camera stays there.
fn (mut s Setup) run() ! {
	ship_handle := s.images.get_mut().add(arrowhead(ship_color))

	s.commands.spawn(camera.Camera2d{}).insert(render.Tonemapping.none)

	// Player controlled ship
	s.commands.spawn(sprite.Sprite.from_image(ship_handle))
		.insert(transform.Transform{})
		.insert(Player{})
}

struct Win {
mut:
	win &window.Window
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

struct PlayerItem {
	is_player ecs.With[Player]
mut:
	pose &transform.Transform
}

struct CameraItem {
	cam &camera.Camera
	gt  &transform.GlobalTransform
}

struct PlayerMovement {
mut:
	player  ecs.Query[PlayerItem]
	cameras ecs.Query[CameraItem]
	windows ecs.Query[Win]
}

// run turns the sprite towards the cursor.
fn (mut s PlayerMovement) run() ! {
	c := s.cameras.single()!
	win := s.windows.single()!.win
	cursor_position := win.cursor_position() or { return }
	// Calculate a world position based on the cursor's position.
	cursor_world_pos := c.cam.viewport_to_world_2d(c.gt, cursor_position) or { return }
	for mut p in s.player.iter_mut() {
		// The angle an entity needs to rotate to face a point is the angle
		// of the vector between the two points.
		//
		// The sprite faces "up", so it is turned a quarter turn less to
		// face the cursor.
		angle := f32(stdmath.atan2(cursor_world_pos.y - p.pose.translation.y, cursor_world_pos.x - p.pose.translation.x))
		p.pose.rotation = math.quat_from_rotation_z(angle - f32(stdmath.pi / 2))
	}
}

struct Capture {
	frames ecs.Res[app.FrameCount]
mut:
	commands ecs.Commands
	player   ecs.Query[PlayerItem]
	probe    ecs.ResMut[Probe]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	n := int(s.frames.get().count)
	i := look_frames.index(n)
	for p in s.player.iter() {
		f := p.pose.rotation.mul_vec3(math.Vec3{0, 1, 0})
		if n == cursor_frames[0] - 2 {
			s.probe.get_mut().before = math.Vec2{f.x, f.y}
		}
		if i >= 0 {
			s.probe.get_mut().forwards << math.Vec2{f.x, f.y}
		}
	}
	if i >= 0 {
		s.commands.spawn(render.Screenshot{ path: 'build/rotate_to_cursor-${i}.png' })
	}
	if n >= look_frames.last() + 6 {
		s.exit.write(app.AppExit.success())
	}
}

// sample returns the captured pixel at a world position (Camera2d at the
// origin; the capture may be larger than the window on a high-density display).
fn sample(img &image.Image, x f32, y f32) [4]u8 {
	px := u32(f32(img.width) / 2 + x * f32(img.width) / win_w)
	py := u32(f32(img.height) / 2 - y * f32(img.height) / win_h)
	return img.pixel_rgba8(px, py)
}

fn distance(a [4]u8, b [4]u8) int {
	mut d := 0
	for c in 0 .. 3 {
		d += if a[c] > b[c] { int(a[c] - b[c]) } else { int(b[c] - a[c]) }
	}
	return d
}

fn check(p &Probe) ! {
	// Without a cursor in the window the sprite keeps pointing up.
	if p.before.x != 0 || p.before.y != 1 {
		return error('the sprite turned before the cursor entered the window (forward ${p.before})')
	}
	if p.forwards.len != cursors.len {
		return error('${p.forwards.len} looks, want ${cursors.len}')
	}
	for i, f in p.forwards {
		// The cursor in world units: the camera is at the origin, y up.
		wx := cursors[i].x - f32(win_w) / 2
		wy := f32(win_h) / 2 - cursors[i].y
		len := stdmath.sqrtf(wx * wx + wy * wy)
		if f.x * wx / len + f.y * wy / len < 0.9999 {
			return error('cursor ${i} at ${cursors[i]}: the sprite faces ${f}, want (${wx / len}, ${wy / len})')
		}
		shot := image.decode(os.read_bytes('build/rotate_to_cursor-${i}.png')!, .png, false)!
		bg := sample(shot, 620, 350)
		r := math.Vec2{f.y, -f.x}
		// On the arrowhead's axis, near the point and near the base.
		for along in [f32(18), 0, -20] {
			got := sample(shot, f.x * along, f.y * along)
			if distance(got, ship_color) > 24 {
				return error('capture ${i}: ${got} on the axis of the arrowhead (${along}), want ${ship_color}')
			}
		}
		for side in [f32(-16), 16] {
			// Beside the point there is nothing; beside the base, the arrowhead.
			tip := sample(shot, f.x * 18 + r.x * side, f.y * 18 + r.y * side)
			if distance(tip, bg) > 24 {
				return error('capture ${i}: ${tip} beside the point, want the background: the arrowhead does not point along ${f}')
			}
			base := sample(shot, -f.x * 20 + r.x * side, -f.y * 20 + r.y * side)
			if distance(base, ship_color) > 24 {
				return error('capture ${i}: ${base} at the base, want ${ship_color}')
			}
		}
	}
}
