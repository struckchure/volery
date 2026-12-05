// touch_draw (Volery, no Bevy counterpart): a visual touch test for phones.
// Every finger on the screen gets a ring under it and a line back to where
// it started, in a colour of its own (from the touch id); lifted fingers
// leave a ring that fades out over a second. The mouse works as one finger
// on desktop (SDL turns touches into mouse events and back). Scripted runs
// (no VOLERY_INTERACTIVE) drag two fingers across the window and exit.
import volery
import volery.pkg.app
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.gizmos
import volery.pkg.gizmos_render
import volery.pkg.input
import volery.pkg.log as vlog
import volery.pkg.math
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.time as vtime
import volery.pkg.window

const log = vlog.target('touch_draw')

const fade_secs = f32(1.0)

// Fading is a released touch's last position and how long ago it lifted.
struct Fading {
	id  u64
	pos math.Vec2
mut:
	age f32
}

struct Trails {
mut:
	fading []Fading
}

fn main() {
	mut a := app.App.new()
	a.insert_resource(Trails{})
	a.add_plugins(volery.DefaultPlugins{})
	a.add_plugins(window.WindowPlugin{
		primary_window: window.Window{
			title: 'touch_draw'
		}
	})
	a.add_plugins(input.InputPlugin{})
	a.add_plugins(camera.CameraPlugin{})
	a.add_plugins(render.RenderPlugin{})
	a.add_plugins(gizmos_render.GizmoRenderPlugin{})
	a.add_plugins(sdl.SdlPlugin{ script: script() })
	mut w := a.world_mut()
	w.spawn(camera.Camera2d{})
	a.add_systems(app.update, ecs.system(Draw{}))
	a.run()
}

// tint is a bright colour per touch id, spread around the hue circle.
fn tint(id u64, alpha f32) color.Color {
	return color.hsla(f32((id * 67) % 360), 0.9, 0.6, alpha)
}

struct WindowItem {
	w &window.Window
}

struct Draw {
	touches ecs.Res[input.Touches]
	clock   ecs.Res[vtime.Time[vtime.Empty]]
	windows ecs.Query[WindowItem]
mut:
	g      gizmos.Gizmos
	trails ecs.ResMut[Trails]
}

fn (mut s Draw) run() ! {
	win := s.windows.single() or { return }
	size := win.w.size()
	// Touches are logical pixels from the window's top left, y down; the
	// 2D camera's world has its origin in the middle, y up.
	to_world := fn [size] (p math.Vec2) math.Vec2 {
		return math.vec2(p.x - size.x / 2, size.y / 2 - p.y)
	}
	radius := if size.x < size.y { size.x / 10 } else { size.y / 10 }
	touches := s.touches.get()
	mut trails := s.trails.get_mut()
	for t in touches.iter_just_pressed() {
		log.info('touch ${t.id} down at ${t.position}')
	}
	for t in touches.iter_just_released() {
		log.info('touch ${t.id} up at ${t.position}')
		trails.fading << Fading{
			id:  t.id
			pos: t.position
		}
	}
	for t in touches.iter() {
		pos := to_world(t.position)
		c := tint(t.id, 1)
		s.g.circle_2d(pos, radius, c, gizmos.CurveOptions{ segments: 48 })
		s.g.circle_2d(pos, radius * 0.6, c, gizmos.CurveOptions{ segments: 32 })
		s.g.line_2d(to_world(t.start_position), pos, c)
	}
	dt := s.clock.get().delta_secs()
	mut kept := []Fading{}
	for f in trails.fading {
		mut g := f
		g.age += dt
		if g.age >= fade_secs {
			continue
		}
		left := 1 - g.age / fade_secs
		s.g.circle_2d(to_world(g.pos), radius * (1 + g.age), tint(g.id, left), gizmos.CurveOptions{
			segments: 48
		})
		kept << g
	}
	trails.fading = kept
}

fn script() sdl.ScriptedInput {
	mut steps := []sdl.ScriptStep{}
	for i in 0 .. 12 {
		phase := if i == 0 {
			input.TouchPhase.started
		} else if i == 11 {
			input.TouchPhase.ended
		} else {
			input.TouchPhase.moved
		}
		steps << sdl.at(2 + i, sdl.ScriptTouch{
			id:    1
			phase: phase
			x:     0.2 + 0.05 * f32(i)
			y:     0.3
		})
		steps << sdl.at(2 + i, sdl.ScriptTouch{
			id:    2
			phase: phase
			x:     0.2 + 0.05 * f32(i)
			y:     0.7
		})
	}
	return sdl.ScriptedInput{
		steps:      steps
		exit_after: 20
	}
}
