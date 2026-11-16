module input

import volery.pkg.ecs
import volery.pkg.math

// Bevy's `touch.rs` tests.

fn dummy_window_entity() ecs.Entity {
	mut w := ecs.World.new()
	return w.spawn_empty()
}

fn clear_all(mut t Touches) {
	t.just_pressed.clear()
	t.just_released.clear()
	t.just_canceled.clear()
}

fn ev(phase TouchPhase, pos f32, id u64) TouchInput {
	return TouchInput{
		phase:    phase
		position: math.vec2(pos, pos)
		window:   dummy_window_entity()
		id:       id
	}
}

fn test_touch_update() {
	mut touches := Touches{}
	t := Touch{
		id: 4
	}
	touches.just_pressed[4] = t
	touches.just_released[4] = t
	touches.just_canceled[4] = t
	clear_all(mut touches)
	assert touches.just_pressed.len == 0
	assert touches.just_released.len == 0
	assert touches.just_canceled.len == 0
}

fn test_touch_process() {
	mut touches := Touches{}
	started := ev(.started, 4, 4)
	clear_all(mut touches)
	touches.process_touch_event(started)
	assert started.id in touches.pressed
	assert started.id in touches.just_pressed
	moved := ev(.moved, 5, 4)
	clear_all(mut touches)
	touches.process_touch_event(moved)
	assert touches.pressed[moved.id].previous_position == started.position
	cancel := TouchInput{
		phase:    .canceled
		position: math.vec2(1, 1)
		window:   dummy_window_entity()
		id:       4
	}
	clear_all(mut touches)
	touches.process_touch_event(cancel)
	assert 4 in touches.just_canceled
	assert 4 !in touches.pressed
	end := ev(.ended, 4, 4)
	clear_all(mut touches)
	touches.process_touch_event(started)
	touches.process_touch_event(moved)
	touches.process_touch_event(end)
	assert 4 in touches.just_released
	assert 4 !in touches.pressed
	touch := touches.just_released[4]
	assert touch.previous_position != touch.position
}

fn test_touch_process_multi_event() {
	mut touches := Touches{}
	started := ev(.started, 4, 4)
	moved1 := ev(.moved, 5, 4)
	moved2 := ev(.moved, 6, 4)
	touches.begin_frame()
	touches.process_touch_event(started)
	touches.process_touch_event(moved1)
	touches.process_touch_event(moved2)
	t1 := touches.get_pressed(4) or { panic('missing') }
	assert t1.previous_position == started.position
	assert t1.position == moved2.position
	touches.begin_frame()
	touches.process_touch_event(moved1)
	touches.process_touch_event(moved2)
	touches.process_touch_event(moved1)
	t2 := touches.get_pressed(4) or { panic('missing') }
	assert t2.previous_position == moved2.position
	assert t2.position == moved1.position
}

fn test_touch_pressed() {
	mut touches := Touches{}
	e := ev(.started, 4, 4)
	touches.process_touch_event(e)
	touches.get_pressed(e.id) or { panic('missing') }
	assert touches.just_pressed(e.id)
	assert touches.iter().len == 1
	touches.clear_just_pressed(e.id)
	assert !touches.just_pressed(e.id)
}

fn test_touch_released() {
	mut touches := Touches{}
	e := ev(.ended, 4, 4)
	touches.process_touch_event(e)
	touches.get_released(e.id) or { panic('missing') }
	assert touches.just_released(e.id)
	assert touches.iter_just_released().len == 1
	touches.clear_just_released(e.id)
	assert !touches.just_released(e.id)
}

fn test_touch_canceled() {
	mut touches := Touches{}
	e := ev(.canceled, 4, 4)
	touches.process_touch_event(e)
	assert touches.just_canceled(e.id)
	assert touches.iter_just_canceled().len == 1
	touches.clear_just_canceled(e.id)
	assert !touches.just_canceled(e.id)
}

fn test_release_touch() {
	mut touches := Touches{}
	e := ev(.started, 4, 4)
	touches.process_touch_event(e)
	touches.get_pressed(e.id) or { panic('missing') }
	touches.release(e.id)
	if _ := touches.get_pressed(e.id) {
		assert false
	}
	assert touches.just_released(e.id)
}

fn test_release_all_touches() {
	mut touches := Touches{}
	touches.process_touch_event(ev(.started, 4, 4))
	touches.process_touch_event(ev(.moved, 4, 4))
	touches.get_pressed(4) or { panic('missing') }
	touches.release_all()
	if _ := touches.get_pressed(4) {
		assert false
	}
	assert touches.just_released(4)
}

fn test_clear_touches() {
	mut touches := Touches{}
	touches.process_touch_event(ev(.started, 4, 4))
	touches.process_touch_event(ev(.canceled, 4, 5))
	touches.process_touch_event(ev(.ended, 4, 6))
	touches.get_pressed(4) or { panic('missing') }
	assert touches.just_pressed(4)
	assert touches.just_canceled(5)
	assert touches.just_released(6)
	touches.clear()
	touches.get_pressed(4) or { panic('missing') }
	assert !touches.just_pressed(4)
	assert !touches.just_canceled(5)
	assert !touches.just_released(6)
}

fn test_reset_all_touches() {
	mut touches := Touches{}
	touches.process_touch_event(ev(.started, 4, 4))
	touches.process_touch_event(ev(.canceled, 4, 5))
	touches.process_touch_event(ev(.ended, 4, 6))
	touches.reset_all()
	if _ := touches.get_pressed(4) {
		assert false
	}
	assert !touches.just_pressed(4)
	assert !touches.just_canceled(5)
	assert !touches.just_released(6)
}
