module sdl

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.math
import volery.pkg.window

// Gestures through the runner with scripted input on the dummy driver.

struct GestureLog {
mut:
	pinch    []f32
	rotation []f32
	taps     int
	pan      []math.Vec2
}

struct GestureWatch {
mut:
	log      ecs.ResMut[GestureLog]
	pinch    ecs.MessageReader[input.PinchGesture]
	rotation ecs.MessageReader[input.RotationGesture]
	taps     ecs.MessageReader[input.DoubleTapGesture]
	pan      ecs.MessageReader[input.PanGesture]
}

fn (mut s GestureWatch) run() ! {
	mut l := s.log.get_mut()
	for g in s.pinch.read() {
		l.pinch << g.value
	}
	for g in s.rotation.read() {
		l.rotation << g.value
	}
	l.taps += s.taps.read().len
	for g in s.pan.read() {
		l.pan << g.value
	}
}

fn test_gestures_reach_messages() {
	mut a := app.App.new()
	a.add_plugins(window.WindowPlugin{})
	a.add_plugins(input.InputPlugin{})
	a.add_plugins(SdlPlugin{
		script: ScriptedInput{
			steps:      [
				at(2, ScriptPinch{ scale: 1.25 }),
				at(3, ScriptPinch{ scale: 0.5 }),
				at(4, ScriptRotation{ degrees: 30 }),
				at(5, ScriptDoubleTap{}),
				at(6, ScriptPan{ delta: math.vec2(5, -3) }),
			]
			exit_after: 9
		}
	})
	a.init_resource[GestureLog]()
	a.add_systems(app.update, ecs.system(GestureWatch{}))
	assert a.run().is_success()
	l := a.world().resource[GestureLog]()
	assert l.pinch == [f32(0.25), -0.5]
	assert l.rotation == [f32(30)]
	assert l.taps == 1
	assert l.pan == [math.vec2(5, -3)]
}
