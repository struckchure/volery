// move_sprite: a sprite that moves left and right, turning at x = ±200
// (Bevy's 2d/move_sprite). Bounded run: it checks that the sprite turns at
// both ends and that two captures show it where the system put it.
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

enum Direction {
	left
	right
}

// Mover is the moving sprite's state (Bevy's `Direction` component).
struct Mover {
mut:
	dir Direction
}

struct Probe {
mut:
	turns     []string // the directions taken, in order
	positions []f32    // x at each capture
}

const captures = ['build/move_sprite-a.png', 'build/move_sprite-b.png']

const capture_frames = [30, 200]

fn main() {
	os.mkdir_all('build') or { panic(err) }
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:        'move_sprite'
				resolution:   window.WindowResolution.new(640, 480)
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
	a.add_plugins(sprite_render.SpriteRenderPlugin{})
		.add_plugins(sdl.SdlPlugin{})
		.insert_resource(Probe{})
		.insert_resource(
		// One frame is 1/60 s whatever the display does, so the path is exact.
		vtime.TimeUpdateStrategy(vtime.ManualDuration{time.second / 60}))
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.chain([ecs.system(Movement{}), ecs.system(Capture{})]))
	if a.run().is_error() {
		eprintln('move_sprite exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('move_sprite: ${err}')
		exit(1)
	}
}

struct Setup {
mut:
	commands ecs.Commands
	images   ecs.ResMut[asset.Assets[image.Image]]
}

fn (mut s Setup) run() ! {
	// A 32x32 icon: an orange square with a dark diagonal stripe.
	mut img := image.Image.new(32, 32, .rgba8_unorm_srgb)
	for y in 0 .. 32 {
		for x in 0 .. 32 {
			o := (y * 32 + x) * 4
			stripe := (x - y) * (x - y) < 16
			img.data[o] = if stripe { u8(60) } else { u8(240) }
			img.data[o + 1] = if stripe { u8(40) } else { u8(140) }
			img.data[o + 2] = if stripe { u8(30) } else { u8(40) }
			img.data[o + 3] = 255
		}
	}
	icon := s.images.get_mut().add(img)
	s.commands.spawn(camera.Camera2d{}).insert(render.Tonemapping.none)
	s.commands.spawn(sprite.Sprite{
		image:       icon
		custom_size: math.Vec2{64, 64}
	})
		.insert(transform.Transform{})
		.insert(Mover{ dir: .right })
}

struct Moving {
mut:
	mover &Mover
	pose  &transform.Transform
}

struct Movement {
mut:
	t     ecs.Res[vtime.Time[vtime.Empty]]
	q     ecs.Query[Moving]
	probe ecs.ResMut[Probe]
}

// run is Bevy's sprite_movement: 150 px/s, turning beyond ±200.
fn (mut s Movement) run() ! {
	dt := f32(s.t.get().delta_secs_f64())
	for mut m in s.q.iter_mut() {
		match m.mover.dir {
			.right { m.pose.translation.x += 150 * dt }
			.left { m.pose.translation.x -= 150 * dt }
		}
		if m.pose.translation.x > 200 && m.mover.dir == .right {
			m.mover.dir = .left
			s.probe.get_mut().turns << 'left'
		} else if m.pose.translation.x < -200 && m.mover.dir == .left {
			m.mover.dir = .right
			s.probe.get_mut().turns << 'right'
		}
	}
}

struct Capture {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	q        ecs.Query[Moving]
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
		for m in s.q.iter_mut() {
			s.probe.get_mut().positions << m.pose.translation.x
		}
		s.commands.spawn(render.Screenshot{ path: captures[i] })
	}
	// Right to 200 (80 frames), back to -200 (160 more), then right again.
	if n >= 260 {
		s.exit.write(app.AppExit.success())
	}
}

// column returns the x (world units) of the sprite's stripe-free orange
// centre in a capture: the mean of the orange pixels on the middle row.
fn column(path string) !f32 {
	img := image.decode(os.read_bytes(path)!, .png, false)!
	y := img.height / 2
	mut sum := f64(0)
	mut n := 0
	for x in 0 .. img.width {
		p := img.pixel_rgba8(u32(x), u32(y))
		if p[0] > 200 && p[1] > 100 && p[1] < 180 && p[2] < 80 {
			sum += x
			n++
		}
	}
	if n == 0 {
		return error('${path}: no sprite on the middle row')
	}
	return f32(sum / n / f64(img.width) * 640 - 320)
}

fn check(p &Probe) ! {
	if p.turns.len < 2 || p.turns[0] != 'left' || p.turns[1] != 'right' {
		return error('expected to turn left at 200 then right at -200, got ${p.turns}')
	}
	if p.positions.len != captures.len {
		return error('${p.positions.len} captures, want ${captures.len}')
	}
	for i, path in captures {
		got := column(path)!
		if stdmath.abs(got - p.positions[i]) > 3 {
			return error('${path}: sprite at x ${got}, the system put it at ${p.positions[i]}')
		}
	}
	if stdmath.abs(p.positions[0] - p.positions[1]) < 50 {
		return error('the sprite did not move between captures (${p.positions})')
	}
}
