// rotation: rotating entities in 2D with quaternions (Bevy's 2d/rotation). A
// ship is turned with the left and right arrow keys and flies forward with
// the up arrow; two enemies snap to face it and two turn towards it at a
// limited speed. Bevy's ship images are not in this repository, so the three
// images are generated: a 64-pixel arrowhead pointing up, in three colours.
// Bounded run: a system sends the key presses (turn left, fly forward into
// the level's edge); it checks the ship's turn, path and stop at the edge,
// that the snapping enemies always face it, that the others never turn
// faster than their speed and face it in the end, and that a capture shows
// all five arrowheads where and as the systems left them.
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
import volery.pkg.text
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.ui
import volery.pkg.ui_render
import volery.pkg.window

const bounds = math.Vec2{1200, 640}
const win_w = 1280
const win_h = 720
const capture = 'build/rotation.png'

// The bounded run's key presses, in app frames (one fixed step each).
const left_from = 5
const left_until = 20
const up_from = 30
const up_until = 60
const up_again_from = 70
const up_again_until = 150
const capture_frame = 300

// The generated images' colours: the ship and the two kinds of enemy.
const ship_color = [u8(230), 230, 250, 255]!
const enemy_a_color = [u8(230), 70, 60, 255]!
const enemy_b_color = [u8(70), 200, 90, 255]!

// Player is the ship the keys steer.
struct Player {
	// Linear speed in meters per second
	movement_speed f32
	// Rotation speed in radians per second
	rotation_speed f32
}

// SnapToPlayer marks an enemy that faces the ship at once.
struct SnapToPlayer {}

// RotateToPlayer marks an enemy that turns to face the ship.
struct RotateToPlayer {
	// Rotation speed in radians per second
	rotation_speed f32
}

// Ship is what the bounded run records of one sprite at the capture.
struct Ship {
	color   [4]u8
	at      math.Vec2
	forward math.Vec2
}

struct Probe {
mut:
	angle_after_turn f32 = -1 // the ship's heading after the left key, radians
	after_flight     math.Vec2 // its position after the first flight
	after_edge       math.Vec2 // and after flying into the edge
	worst_snap       f32 = 1 // the least alignment of a snapping enemy with the ship
	last_heading     map[u64]f32 // each turning enemy's heading the frame before
	fastest_turn     map[u64]f32 // each turning enemy's largest turn in one frame over its limit
	final_alignment  []f32       // each turning enemy's alignment with the ship at the capture
	ships            []Ship
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'rotation'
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
		.add_plugins(text.TextPlugin{})
		.add_plugins(ui.UiPlugin{})
		.add_plugins(ui_render.UiRenderPlugin{})
	a.add_plugins(sdl.SdlPlugin{})
		.insert_resource(vtime.new_fixed_time_from_hz(60.0))
		.insert_resource(Probe{})
	if !sdl.interactive() {
		// One frame is one fixed step, so the ship's path is exact.
		a.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{time.second / 60}))
		a.add_systems(app.first, ecs.system(PressKeys{}))
	}
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.fixed_update, ecs.chain([ecs.system(PlayerMovement{}),
			ecs.system(SnapToPlayerSystem{}), ecs.system(RotateToPlayerSystem{})]))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('rotation exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('rotation: ${err}')
		exit(1)
	}
	println('ROTATION_PASS: the ship turns, flies and stops at the edge; two enemies snap to face it, two turn at their speed; all five drawn as left')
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

// run adds the game's entities and a 2D camera. X points right, Y up, and
// the origin is at the centre of the screen.
fn (mut s Setup) run() ! {
	mut images := s.images.get_mut()
	ship_handle := images.add(arrowhead(ship_color))
	enemy_a_handle := images.add(arrowhead(enemy_a_color))
	enemy_b_handle := images.add(arrowhead(enemy_b_color))

	s.commands.spawn(camera.Camera2d{}).insert(render.Tonemapping.none)

	// A minimal UI explaining how to interact with the example
	s.commands.spawn(ui.Text{'Up Arrow: Move Forward\nLeft / Right Arrow: Turn'})
		.insert(ui.Node{
			position_type: .absolute
			top:           ui.px(12)
			left:          ui.px(12)
		})

	horizontal_margin := bounds.x / 4.0
	vertical_margin := bounds.y / 4.0

	// Player controlled ship
	s.commands.spawn(sprite.Sprite.from_image(ship_handle))
		.insert(transform.Transform{})
		.insert(Player{
			movement_speed: 500.0                    // Meters per second
			rotation_speed: f32(math.radians(360.0)) // Degrees per second
		})

	// Enemies that snap to face the player, on the left and at the bottom
	s.commands.spawn(sprite.Sprite.from_image(enemy_a_handle))
		.insert(transform.Transform{ translation: math.Vec3{-horizontal_margin, 0, 0} })
		.insert(SnapToPlayer{})
	s.commands.spawn(sprite.Sprite.from_image(enemy_a_handle))
		.insert(transform.Transform{ translation: math.Vec3{0, -vertical_margin, 0} })
		.insert(SnapToPlayer{})

	// Enemies that rotate to face the player, on the right and at the top
	s.commands.spawn(sprite.Sprite.from_image(enemy_b_handle))
		.insert(transform.Transform{ translation: math.Vec3{horizontal_margin, 0, 0} })
		.insert(RotateToPlayer{
			rotation_speed: f32(math.radians(45.0)) // Degrees per second
		})
	s.commands.spawn(sprite.Sprite.from_image(enemy_b_handle))
		.insert(transform.Transform{ translation: math.Vec3{0, vertical_margin, 0} })
		.insert(RotateToPlayer{
			rotation_speed: f32(math.radians(90.0)) // Degrees per second
		})
}

// PressKeys is the bounded run's keyboard: it sends the key messages a
// person's presses would.
struct PressKeys {
	frames ecs.Res[app.FrameCount]
mut:
	keys ecs.MessageWriter[input.KeyboardInput]
}

fn (mut s PressKeys) run() ! {
	n := int(s.frames.get().count)
	for hold in [[left_from, left_until], [up_from, up_until], [up_again_from, up_again_until]] {
		if n == hold[0] || n == hold[1] {
			s.keys.write(input.KeyboardInput{
				key_code: if hold[0] == left_from {
					input.KeyCode.arrow_left
				} else {
					input.KeyCode.arrow_up
				}
				state:    if n == hold[0] { .pressed } else { .released }
			})
		}
	}
}

struct PlayerItem {
	ship &Player
mut:
	pose &transform.Transform
}

struct PlayerPose {
	is_player ecs.With[Player]
	pose      &transform.Transform
}

struct PlayerMovement {
	t              ecs.Res[vtime.Time[vtime.Empty]]
	keyboard_input ecs.Res[input.ButtonInput[input.KeyCode]]
mut:
	query ecs.Query[PlayerItem]
}

// run applies rotation and movement from the keyboard.
fn (mut s PlayerMovement) run() ! {
	keyboard_input := s.keyboard_input.get()
	dt := s.t.get().delta_secs()
	for mut p in s.query.iter_mut() {
		mut rotation_factor := f32(0.0)
		mut movement_factor := f32(0.0)

		if keyboard_input.pressed(.arrow_left) {
			rotation_factor += 1.0
		}

		if keyboard_input.pressed(.arrow_right) {
			rotation_factor -= 1.0
		}

		if keyboard_input.pressed(.arrow_up) {
			movement_factor += 1.0
		}

		// Turn the ship around the Z axis (perpendicular to the screen)
		p.pose.rotate_z(rotation_factor * p.ship.rotation_speed * dt)

		// The ship's forward vector: its rotation applied to its initial facing
		movement_direction := p.pose.rotation.mul_vec3(math.Vec3{0, 1, 0})
		// The distance the ship moves this step
		movement_distance := movement_factor * p.ship.movement_speed * dt
		p.pose.translation.x += movement_direction.x * movement_distance
		p.pose.translation.y += movement_direction.y * movement_distance

		// Keep the ship within the invisible level bounds
		p.pose.translation.x = clamp(p.pose.translation.x, bounds.x / 2)
		p.pose.translation.y = clamp(p.pose.translation.y, bounds.y / 2)
	}
}

fn clamp(v f32, extent f32) f32 {
	return if v > extent {
		extent
	} else if v < -extent {
		-extent
	} else {
		v
	}
}

// towards is the unit vector from `from` to `to` in the XY plane.
fn towards(from math.Vec3, to math.Vec3) math.Vec2 {
	dx := to.x - from.x
	dy := to.y - from.y
	len := stdmath.sqrtf(dx * dx + dy * dy)
	return math.Vec2{dx / len, dy / len}
}

struct SnapItem {
	is_snap    ecs.With[SnapToPlayer]
	not_player ecs.Without[Player]
mut:
	pose &transform.Transform
}

struct SnapToPlayerSystem {
mut:
	query  ecs.Query[SnapItem]
	player ecs.Query[PlayerPose]
}

// run turns each snapping enemy to face the player at once.
fn (mut s SnapToPlayerSystem) run() ! {
	for p in s.player.iter() {
		for mut enemy in s.query.iter_mut() {
			// The direction from the enemy to the player, unit length
			to_player := towards(enemy.pose.translation, p.pose.translation)

			// The rotation from the enemy's initial facing to that direction
			enemy.pose.rotation = math.quat_from_rotation_arc(math.Vec3{0, 1, 0}, math.Vec3{to_player.x, to_player.y, 0})
		}
	}
}

struct RotateItem {
	config     &RotateToPlayer
	not_player ecs.Without[Player]
mut:
	pose &transform.Transform
}

struct RotateToPlayerSystem {
	t ecs.Res[vtime.Time[vtime.Empty]]
mut:
	query  ecs.Query[RotateItem]
	player ecs.Query[PlayerPose]
}

// run turns each enemy towards the player at its rotation speed.
//
// It uses the dot product to tell whether the enemy faces the player and,
// if not, which way to turn. For two unit vectors the dot product is 1 when
// they point the same way, 0 when they are perpendicular and -1 when they
// point opposite ways. Its arc cosine is the angle between them; clamp the
// dot product first, because rounding can take it just outside [-1, 1],
// where `acos` returns NaN.
fn (mut s RotateToPlayerSystem) run() ! {
	dt := s.t.get().delta_secs()
	for p in s.player.iter() {
		for mut enemy in s.query.iter_mut() {
			// The enemy's forward vector (already unit length)
			forward := enemy.pose.rotation.mul_vec3(math.Vec3{0, 1, 0})

			// The direction from the enemy to the player, unit length
			to_player := towards(enemy.pose.translation, p.pose.translation)

			forward_dot_player := forward.x * to_player.x + forward.y * to_player.y

			// About 1: the enemy already faces the player.
			if stdmath.abs(forward_dot_player - 1.0) < 1.1920929e-7 {
				continue
			}

			// The enemy's right vector (already unit length)
			right := enemy.pose.rotation.mul_vec3(math.Vec3{1, 0, 0})

			// Negative: the player is on the left, turn counter clockwise;
			// positive: turn clockwise. Zero (the player is straight behind)
			// counts as positive.
			right_dot_player := right.x * to_player.x + right.y * to_player.y

			// Negated because a positive rotation around +Z, which points out
			// of the screen, is counter clockwise.
			rotation_sign := if right_dot_player < 0 { f32(1.0) } else { f32(-1.0) }

			// Do not overshoot: the angle left to turn limits the step.
			max_angle := f32(stdmath.acos(clamp(forward_dot_player, 1.0)))

			mut step := enemy.config.rotation_speed * dt
			if step > max_angle {
				step = max_angle
			}

			// Rotate the enemy to face the player
			enemy.pose.rotate_z(rotation_sign * step)
		}
	}
}

struct Drawn {
	id       ecs.Entity
	pose     &transform.Transform
	sprite   &sprite.Sprite
	snaps    ecs.Has[SnapToPlayer]
	turns    ?&RotateToPlayer
	is_enemy ecs.Without[Player]
}

struct Capture {
	frames ecs.Res[app.FrameCount]
mut:
	commands ecs.Commands
	player   ecs.Query[PlayerPose]
	enemies  ecs.Query[Drawn]
	probe    ecs.ResMut[Probe]
	exit     ecs.MessageWriter[app.AppExit]
}

fn forward_of(pose &transform.Transform) math.Vec2 {
	f := pose.rotation.mul_vec3(math.Vec3{0, 1, 0})
	return math.Vec2{f.x, f.y}
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	n := int(s.frames.get().count)
	mut probe := s.probe.get_mut()
	for p in s.player.iter() {
		at := math.Vec2{p.pose.translation.x, p.pose.translation.y}
		f := forward_of(p.pose)
		if n == left_until + 5 {
			probe.angle_after_turn = f32(stdmath.atan2(-f.x, f.y))
		}
		if n == up_until + 5 {
			probe.after_flight = at
		}
		if n == up_again_until + 5 {
			probe.after_edge = at
		}
		if n == capture_frame {
			probe.ships << Ship{ship_color, at, f}
		}
		for e in s.enemies.iter() {
			ef := forward_of(e.pose)
			to_player := towards(e.pose.translation, p.pose.translation)
			alignment := ef.x * to_player.x + ef.y * to_player.y
			if e.snaps.value {
				if n > 2 && alignment < probe.worst_snap {
					probe.worst_snap = alignment
				}
			} else if config := e.turns {
				key := e.id.to_bits()
				heading := f32(stdmath.atan2(-ef.x, ef.y))
				if key in probe.last_heading {
					mut turn := stdmath.abs(heading - probe.last_heading[key])
					if turn > stdmath.pi {
						turn = f32(2 * stdmath.pi) - turn
					}
					// How far past one fixed step's limit this frame's turn went.
					over := turn - config.rotation_speed / 60
					if key !in probe.fastest_turn || over > probe.fastest_turn[key] {
						probe.fastest_turn[key] = over
					}
				}
				probe.last_heading[key] = heading
				if n == capture_frame {
					probe.final_alignment << alignment
				}
			}
			if n == capture_frame {
				probe.ships << Ship{
					color:   if e.snaps.value { enemy_a_color } else { enemy_b_color }
					at:      math.Vec2{e.pose.translation.x, e.pose.translation.y}
					forward: ef
				}
			}
		}
	}
	if n == capture_frame {
		s.commands.spawn(render.Screenshot{ path: capture })
	}
	if n >= capture_frame + 6 {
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
	// The left key is down for 15 frames at 6 degrees a step; a press can
	// take a frame to reach a fixed step.
	step := f32(math.radians(6.0))
	turn := p.angle_after_turn
	steps := turn / step
	if steps < 13.9 || steps > 16.1 || stdmath.abs(steps - stdmath.round(steps)) > 0.01 {
		return error('the ship turned ${math.degrees(turn)} degrees left, want about 90 in 6 degree steps')
	}
	// Then it flies 30 frames at 500 / 60 a step along its heading.
	want_x := -stdmath.sinf(turn)
	want_y := stdmath.cosf(turn)
	flown := stdmath.sqrtf(p.after_flight.x * p.after_flight.x + p.after_flight.y * p.after_flight.y)
	if flown < 230 || flown > 270 {
		return error('the ship flew ${flown}, want about 250 (to ${p.after_flight})')
	}
	off := p.after_flight.x * want_y - p.after_flight.y * want_x
	if stdmath.abs(off) > 0.5 {
		return error('the ship is ${off} off its heading at ${p.after_flight}')
	}
	// 80 more frames would take it past the level's left edge.
	if p.after_edge.x != -bounds.x / 2 || stdmath.abs(p.after_edge.y) > bounds.y / 2 {
		return error('the ship should stop at the left edge (x = ${-bounds.x / 2}); it is at ${p.after_edge}')
	}
	if p.worst_snap < 0.9999 {
		return error('a snapping enemy was not facing the ship (alignment ${p.worst_snap})')
	}
	if p.fastest_turn.len != 2 || p.final_alignment.len != 2 {
		return error('${p.fastest_turn.len} turning enemies, want 2')
	}
	for key, over in p.fastest_turn {
		if over > 0.001 {
			return error('turning enemy ${key} turned ${math.degrees(over)} degrees more than its speed allows in one step')
		}
		// It reached its full speed while the ship was away.
		if over < -0.001 {
			return error('turning enemy ${key} never turned at its full speed')
		}
	}
	for alignment in p.final_alignment {
		if alignment < 0.9999 {
			return error('a turning enemy does not face the ship in the end (alignment ${alignment})')
		}
	}
	if p.ships.len != 5 {
		return error('${p.ships.len} ships at the capture, want 5')
	}
	shot := image.decode(os.read_bytes(capture)!, .png, false)!
	bg := sample(shot, 620, -350)
	for i, ship in p.ships {
		f := ship.forward
		r := math.Vec2{f.y, -f.x}
		// On the arrowhead's axis, near the point and near the base.
		for along in [f32(18), 0, -20] {
			got := sample(shot, ship.at.x + f.x * along, ship.at.y + f.y * along)
			if distance(got, ship.color) > 24 {
				return error('ship ${i} at ${ship.at}: ${got} on its axis (${along}), want ${ship.color}')
			}
		}
		for side in [f32(-16), 16] {
			// Beside the point there is nothing; beside the base, the arrowhead.
			tip := sample(shot, ship.at.x + f.x * 18 + r.x * side, ship.at.y + f.y * 18 + r.y * side)
			if distance(tip, bg) > 24 {
				return error('ship ${i} at ${ship.at}: ${tip} beside its point, want the background: it does not point along ${f}')
			}
			base := sample(shot, ship.at.x - f.x * 20 + r.x * side, ship.at.y - f.y * 20 + r.y * side)
			if distance(base, ship.color) > 24 {
				return error('ship ${i} at ${ship.at}: ${base} at its base, want ${ship.color}')
			}
		}
	}
	// The help text is white on the background, in the top left corner.
	mut lit := 0
	for y in 12 .. 70 {
		for x in 12 .. 330 {
			px := shot.pixel_rgba8(u32(x * int(shot.width) / win_w), u32(y * int(shot.height) / win_h))
			if distance(px, bg) > 200 {
				lit++
			}
		}
	}
	if lit < 300 {
		return error('the help text did not draw (${lit} bright pixels in the top left corner)')
	}
}
