module input

import volery.pkg.app
import volery.pkg.ecs

// Bevy's `gamepad.rs` tests.

struct FilterCase {
	new_raw  f32
	old_raw  ?f32
	expected ?f32
}

fn check_button_axis_settings_filter(settings ButtonAxisSettings, c FilterCase) {
	actual := if f := settings.filter(c.new_raw, c.old_raw) { ?f32(f.scaled) } else { ?f32(none) }
	assert '${c.expected}' == '${actual}', 'filtering ${c.new_raw} after ${c.old_raw}'
	if e := c.expected {
		assert actual or { 99.0 } == e
	}
}

fn test_button_axis_settings_default_filter() {
	cases := [
		// clamped
		FilterCase{1.0, none, 1.0},
		FilterCase{0.99, none, 1.0},
		FilterCase{0.96, none, 1.0},
		FilterCase{0.95, none, 1.0},
		// linearly rescaled from 0.05..=0.95 to 0.0..=1.0
		FilterCase{0.9499, none, 0.9998889},
		FilterCase{0.84, none, 0.87777776},
		FilterCase{0.43, none, 0.42222223},
		FilterCase{0.05001, none, 0.000011109644},
		// clamped
		FilterCase{0.05, none, 0.0},
		FilterCase{0.04, none, 0.0},
		FilterCase{0.01, none, 0.0},
		FilterCase{0.0, none, 0.0},
	]
	for c in cases {
		check_button_axis_settings_filter(ButtonAxisSettings{}, c)
	}
}

fn test_button_axis_settings_default_filter_with_old_raw_value() {
	cases := [
		// 0.43 gets rescaled to 0.42222223 (0.05..=0.95 -> 0.0..=1.0)
		FilterCase{0.43, 0.44001, 0.42222223},
		FilterCase{0.43, 0.44, none},
		FilterCase{0.43, 0.43, none},
		FilterCase{0.43, 0.41999, 0.42222223},
		FilterCase{0.43, 0.17, 0.42222223},
		FilterCase{0.43, 0.84, 0.42222223},
		FilterCase{0.05, 0.055, 0.0},
		FilterCase{0.95, 0.945, 1.0},
	]
	for c in cases {
		check_button_axis_settings_filter(ButtonAxisSettings{}, c)
	}
}

fn check_axis_settings_filter(settings AxisSettings, c FilterCase) {
	actual := if f := settings.filter(c.new_raw, c.old_raw) { ?f32(f.scaled) } else { ?f32(none) }
	assert '${c.expected}' == '${actual}', 'filtering ${c.new_raw} after ${c.old_raw}'
	if e := c.expected {
		assert actual or { 99.0 } == e
	}
}

fn test_axis_settings_default_filter() {
	// new (raw), expected (rescaled linearly)
	cases := [
		// high enough to round to 1.0
		FilterCase{1.0, none, 1.0},
		FilterCase{0.99, none, 1.0},
		FilterCase{0.96, none, 1.0},
		FilterCase{0.95, none, 1.0},
		// barely below the high value means barely below 1 after scaling
		FilterCase{0.9499, none, 0.9998889},
		FilterCase{0.84, none, 0.87777776},
		FilterCase{0.43, none, 0.42222223},
		// barely above the low value means barely above 0 after scaling
		FilterCase{0.05001, none, 0.000011109644},
		// low enough to be rounded to 0 (dead zone)
		FilterCase{0.05, none, 0.0},
		FilterCase{0.04, none, 0.0},
		FilterCase{0.01, none, 0.0},
		FilterCase{0.0, none, 0.0},
		// the same below 0: low enough to be rounded to -1
		FilterCase{-1.0, none, -1.0},
		FilterCase{-0.99, none, -1.0},
		FilterCase{-0.96, none, -1.0},
		FilterCase{-0.95, none, -1.0},
		// scaled inputs
		FilterCase{-0.9499, none, -0.9998889},
		FilterCase{-0.84, none, -0.87777776},
		FilterCase{-0.43, none, -0.42222226},
		FilterCase{-0.05001, none, -0.000011146069},
		// high enough to be rounded to 0 (dead zone)
		FilterCase{-0.05, none, 0.0},
		FilterCase{-0.04, none, 0.0},
		FilterCase{-0.01, none, 0.0},
	]
	for c in cases {
		settings := AxisSettings.new(-0.95, -0.05, 0.05, 0.95, 0.01) or { panic(err) }
		check_axis_settings_filter(settings, c)
	}
}

fn test_axis_settings_default_filter_with_old_raw_values() {
	threshold := f32(0.01)
	// expected values are rescaled from 0.05..=0.95 to 0.0..=1.0
	cases := [
		// enough increase to change
		FilterCase{0.43, f32(0.43) + threshold * f32(1.1), 0.42222223},
		// enough decrease to change
		FilterCase{0.43, f32(0.43) - threshold * f32(1.1), 0.42222223},
		// not enough increase to change
		FilterCase{0.43, f32(0.43) + threshold * f32(0.9), none},
		// not enough decrease to change
		FilterCase{0.43, f32(0.43) - threshold * f32(0.9), none},
		// enough increase to change
		FilterCase{-0.43, f32(-0.43) + threshold * f32(1.1), -0.42222226},
		// enough decrease to change
		FilterCase{-0.43, f32(-0.43) - threshold * f32(1.1), -0.42222226},
		// not enough increase to change
		FilterCase{-0.43, f32(-0.43) + threshold * f32(0.9), none},
		// not enough decrease to change
		FilterCase{-0.43, f32(-0.43) - threshold * f32(0.9), none},
		// upper deadzone
		FilterCase{0.05, 0.0, none},
		FilterCase{0.06, 0.0, 0.0111111095},
		// lower deadzone
		FilterCase{-0.05, 0.0, none},
		FilterCase{-0.06, 0.0, -0.011111081},
		// upper livezone
		FilterCase{0.95, 1.0, none},
		FilterCase{0.94, 1.0, 0.9888889},
		// lower livezone
		FilterCase{-0.95, -1.0, none},
		FilterCase{-0.94, -1.0, -0.9888889},
	]
	for c in cases {
		settings := AxisSettings.new(-0.95, -0.05, 0.05, 0.95, threshold) or { panic(err) }
		check_axis_settings_filter(settings, c)
	}
}

struct BoolCase {
	value    f32
	expected bool
}

fn test_button_settings_default_is_pressed() {
	cases := [
		BoolCase{1.0, true},
		BoolCase{0.95, true},
		BoolCase{0.9, true},
		BoolCase{0.8, true},
		BoolCase{0.75, true},
		BoolCase{0.7, false},
		BoolCase{0.65, false},
		BoolCase{0.5, false},
		BoolCase{0.0, false},
	]
	for c in cases {
		settings := ButtonSettings{}
		assert settings.is_pressed(c.value) == c.expected, 'ButtonSettings.is_pressed(${c.value})'
	}
}

fn test_button_settings_default_is_released() {
	cases := [
		BoolCase{1.0, false},
		BoolCase{0.95, false},
		BoolCase{0.9, false},
		BoolCase{0.8, false},
		BoolCase{0.75, false},
		BoolCase{0.7, false},
		BoolCase{0.65, true},
		BoolCase{0.5, true},
		BoolCase{0.0, true},
	]
	for c in cases {
		settings := ButtonSettings{}
		assert settings.is_released(c.value) == c.expected, 'ButtonSettings.is_released(${c.value})'
	}
}

fn test_new_button_settings_given_valid_parameters() {
	cases := [[f32(1.0), 0.0], [f32(1.0), 1.0], [f32(1.0), 0.9], [f32(0.9), 0.9], [f32(0.9), 0.0],
		[f32(0.0), 0.0]]
	for c in cases {
		bs := ButtonSettings.new(c[0], c[1]) or {
			panic('ButtonSettings.new(${c[0]}, ${c[1]}) should be valid')
		}
		assert bs.press_threshold == c[0]
		assert bs.release_threshold == c[1]
	}
}

fn test_new_button_settings_given_invalid_parameters() {
	cases := [[f32(1.1), 0.0], [f32(1.1), 1.0], [f32(1.0), 1.1], [f32(-1.0), 0.9], [f32(-1.0),
		0.0], [f32(-1.0), -0.4], [f32(0.9), 1.0], [f32(0.0), 0.1]]
	for c in cases {
		ButtonSettings.new(c[0], c[1]) or {
			assert err is ButtonSettingsError
			continue
		}
		panic('ButtonSettings.new(${c[0]}, ${c[1]}) should be invalid')
	}
}

fn axis_try(mut s AxisSettings, f fn (mut s AxisSettings) !) AxisSettingsError {
	f(mut s) or { return err as AxisSettingsError }
	assert false, 'expected an AxisSettingsError'
	return AxisSettingsError{}
}

fn test_try_out_of_range_axis_settings() {
	mut axis_settings := AxisSettings{}
	assert AxisSettings.new(-0.95, -0.05, 0.05, 0.95, 0.001)! == AxisSettings{
		livezone_lowerbound: -0.95
		deadzone_lowerbound: -0.05
		deadzone_upperbound: 0.05
		livezone_upperbound: 0.95
		threshold:           0.001
	}
	assert axis_try(mut axis_settings, fn (mut s AxisSettings) ! {
		s.try_set_livezone_lowerbound(-2.0)!
	}) == AxisSettingsError{
		kind:                .livezone_lowerbound_out_of_range
		livezone_lowerbound: -2.0
	}
	assert axis_try(mut axis_settings, fn (mut s AxisSettings) ! {
		s.try_set_livezone_lowerbound(0.1)!
	}) == AxisSettingsError{
		kind:                .livezone_lowerbound_out_of_range
		livezone_lowerbound: 0.1
	}
	assert axis_try(mut axis_settings, fn (mut s AxisSettings) ! {
		s.try_set_deadzone_lowerbound(-2.0)!
	}) == AxisSettingsError{
		kind:                .deadzone_lowerbound_out_of_range
		deadzone_lowerbound: -2.0
	}
	assert axis_try(mut axis_settings, fn (mut s AxisSettings) ! {
		s.try_set_deadzone_lowerbound(0.1)!
	}) == AxisSettingsError{
		kind:                .deadzone_lowerbound_out_of_range
		deadzone_lowerbound: 0.1
	}

	assert axis_try(mut axis_settings, fn (mut s AxisSettings) ! {
		s.try_set_deadzone_upperbound(-0.1)!
	}) == AxisSettingsError{
		kind:                .deadzone_upperbound_out_of_range
		deadzone_upperbound: -0.1
	}
	assert axis_try(mut axis_settings, fn (mut s AxisSettings) ! {
		s.try_set_deadzone_upperbound(1.1)!
	}) == AxisSettingsError{
		kind:                .deadzone_upperbound_out_of_range
		deadzone_upperbound: 1.1
	}
	assert axis_try(mut axis_settings, fn (mut s AxisSettings) ! {
		s.try_set_livezone_upperbound(-0.1)!
	}) == AxisSettingsError{
		kind:                .livezone_upperbound_out_of_range
		livezone_upperbound: -0.1
	}
	assert axis_try(mut axis_settings, fn (mut s AxisSettings) ! {
		s.try_set_livezone_upperbound(1.1)!
	}) == AxisSettingsError{
		kind:                .livezone_upperbound_out_of_range
		livezone_upperbound: 1.1
	}

	axis_settings.set_livezone_lowerbound(-0.7)
	axis_settings.set_deadzone_lowerbound(-0.3)
	assert axis_try(mut axis_settings, fn (mut s AxisSettings) ! {
		s.try_set_livezone_lowerbound(-0.1)!
	}) == AxisSettingsError{
		kind:                .livezone_lowerbound_greater_than_deadzone_lowerbound
		livezone_lowerbound: -0.1
		deadzone_lowerbound: -0.3
	}
	assert axis_try(mut axis_settings, fn (mut s AxisSettings) ! {
		s.try_set_deadzone_lowerbound(-0.9)!
	}) == AxisSettingsError{
		kind:                .livezone_lowerbound_greater_than_deadzone_lowerbound
		livezone_lowerbound: -0.7
		deadzone_lowerbound: -0.9
	}

	axis_settings.set_deadzone_upperbound(0.3)
	axis_settings.set_livezone_upperbound(0.7)
	assert axis_try(mut axis_settings, fn (mut s AxisSettings) ! {
		s.try_set_deadzone_upperbound(0.8)!
	}) == AxisSettingsError{
		kind:                .deadzone_upperbound_greater_than_livezone_upperbound
		deadzone_upperbound: 0.8
		livezone_upperbound: 0.7
	}
	assert axis_try(mut axis_settings, fn (mut s AxisSettings) ! {
		s.try_set_livezone_upperbound(0.1)!
	}) == AxisSettingsError{
		kind:                .deadzone_upperbound_greater_than_livezone_upperbound
		deadzone_upperbound: 0.3
		livezone_upperbound: 0.1
	}
}

// TestContext is Bevy's: an app with only the gamepad systems and
// messages.
struct TestContext {
mut:
	app &app.App
}

fn TestContext.new() TestContext {
	mut a := app.App.new()
	a.add_systems(app.pre_update, ecs.system(GamepadConnectionSystem{}), ecs.system(GamepadEventProcessingSystem{}).after(ecs.system_set[GamepadConnectionSystem]()))
	a.add_message[GamepadEvent]()
	a.add_message[GamepadConnectionEvent]()
	a.add_message[RawGamepadButtonChangedEvent]()
	a.add_message[GamepadButtonChangedEvent]()
	a.add_message[GamepadButtonStateChangedEvent]()
	a.add_message[GamepadAxisChangedEvent]()
	a.add_message[RawGamepadAxisChangedEvent]()
	a.add_message[RawGamepadEvent]()
	return TestContext{
		app: a
	}
}

fn (mut c TestContext) update() {
	c.app.update()
}

fn (mut c TestContext) world() &ecs.World {
	return c.app.world_mut()
}

fn (mut c TestContext) send_gamepad_connection_event(gamepad ?ecs.Entity) ecs.Entity {
	mut w := c.world()
	e := gamepad or { w.spawn_empty() }
	w.write_message(GamepadConnectionEvent.new(e, GamepadConnected{
		name: 'Test gamepad'
	}))
	return e
}

fn (mut c TestContext) send_gamepad_disconnection_event(gamepad ecs.Entity) {
	mut w := c.world()
	w.write_message(GamepadConnectionEvent.new(gamepad, GamepadDisconnected{}))
}

fn (mut c TestContext) send_raw_gamepad_event(event RawGamepadEvent) {
	mut w := c.world()
	w.write_message(event)
}

fn (mut c TestContext) send_raw_gamepad_event_batch(events []RawGamepadEvent) {
	mut w := c.world()
	mut m := w.resource_mut[ecs.Messages[RawGamepadEvent]]()
	m.get_mut().write_batch(events)
}

fn (mut c TestContext) gamepad_count() int {
	return c.count[GamepadOnly]()
}

fn (mut c TestContext) count[Q]() int {
	w := c.world()
	mut q := w.query[Q]().query(w)
	return q.count()
}

fn (mut c TestContext) gamepad(e ecs.Entity) ?&Gamepad {
	mut w := c.world()
	return w.get[Gamepad](e)
}

fn (mut c TestContext) has_settings(e ecs.Entity) bool {
	mut w := c.world()
	return w.get[GamepadSettings](e) != none
}

fn (mut c TestContext) len[M]() int {
	mut w := c.world()
	return w.resource[ecs.Messages[M]]().len()
}

fn (mut c TestContext) messages[M]() []M {
	mut w := c.world()
	return w.resource[ecs.Messages[M]]().iter_current_update_messages()
}

fn (mut c TestContext) clear[M]() {
	mut w := c.world()
	mut m := w.resource_mut[ecs.Messages[M]]()
	m.get_mut().clear()
}

struct GamepadOnly {
	gamepad &Gamepad
}

struct GamepadAndSettings {
	gamepad  &Gamepad
	settings &GamepadSettings
}

fn test_connection_event() {
	mut ctx := TestContext.new()
	assert ctx.gamepad_count() == 0
	ctx.send_gamepad_connection_event(none)
	ctx.update()
	assert ctx.count[GamepadAndSettings]() == 1
}

fn test_disconnection_event() {
	mut ctx := TestContext.new()
	assert ctx.gamepad_count() == 0
	entity := ctx.send_gamepad_connection_event(none)
	ctx.update()
	assert ctx.count[GamepadAndSettings]() == 1
	ctx.send_gamepad_disconnection_event(entity)
	ctx.update()
	// Gamepad component should be removed
	assert ctx.gamepad(entity) == none
	// Settings should be kept
	assert ctx.has_settings(entity)

	// Mistakenly sending a second disconnection event shouldn't break anything
	ctx.send_gamepad_disconnection_event(entity)
	ctx.update()
	assert ctx.gamepad(entity) == none
	assert ctx.has_settings(entity)
}

fn test_connection_disconnection_frame_event() {
	mut ctx := TestContext.new()
	assert ctx.gamepad_count() == 0
	entity := ctx.send_gamepad_connection_event(none)
	ctx.send_gamepad_disconnection_event(entity)
	ctx.update()
	// Gamepad component should be removed
	assert ctx.gamepad(entity) == none
	// Settings should be kept
	assert ctx.has_settings(entity)
}

fn test_reconnection_event() {
	button_settings := ButtonSettings.new(0.7, 0.2) or { panic('correct parameters') }
	mut ctx := TestContext.new()
	assert ctx.gamepad_count() == 0
	entity := ctx.send_gamepad_connection_event(none)
	ctx.update()
	mut w := ctx.world()
	mut settings := w.get_mut[GamepadSettings](entity) or { panic('be alive') }
	assert settings.get().default_button_settings != button_settings
	settings.get_mut().default_button_settings = button_settings
	ctx.send_gamepad_disconnection_event(entity)
	ctx.update()
	assert ctx.gamepad_count() == 0
	ctx.send_gamepad_connection_event(entity)
	ctx.update()
	w = ctx.world()
	s := w.get[GamepadSettings](entity) or { panic('be alive') }
	assert s.default_button_settings == button_settings
}

fn test_reconnection_same_frame_event() {
	mut ctx := TestContext.new()
	assert ctx.gamepad_count() == 0
	entity := ctx.send_gamepad_connection_event(none)
	ctx.send_gamepad_disconnection_event(entity)
	ctx.update()
	assert ctx.gamepad_count() == 0
	assert ctx.has_settings(entity)
}

fn raw_axis(e ecs.Entity, axis GamepadAxis, value f32) RawGamepadEvent {
	return RawGamepadAxisChangedEvent.new(e, axis, value)
}

fn raw_button(e ecs.Entity, button GamepadButton, value f32) RawGamepadEvent {
	return RawGamepadButtonChangedEvent.new(e, button, value)
}

fn test_gamepad_axis_valid() {
	mut ctx := TestContext.new()
	// Create test gamepad
	entity := ctx.send_gamepad_connection_event(none)
	ctx.send_raw_gamepad_event_batch([
		raw_axis(entity, .left_stick_y, 0.5),
		raw_axis(entity, .right_stick_x, 0.6),
		raw_axis(entity, .right_z, -0.4),
		raw_axis(entity, .right_stick_y, -0.8),
	])
	ctx.update()
	assert ctx.len[GamepadAxisChangedEvent]() == 4
}

fn test_gamepad_axis_threshold_filter() {
	mut ctx := TestContext.new()
	// Create test gamepad
	entity := ctx.send_gamepad_connection_event(none)
	settings := GamepadSettings{}.default_axis_settings
	// Set of events to ensure they are being properly filtered
	base_value := f32(0.5)
	ctx.send_raw_gamepad_event_batch([
		// Event above threshold
		raw_axis(entity, .left_stick_x, base_value),
		// Event below threshold, should be filtered
		raw_axis(entity, .left_stick_x, base_value + settings.threshold() - 0.01),
		// Event above threshold
		raw_axis(entity, .left_stick_x, base_value + settings.threshold() + 0.01),
	])
	ctx.update()
	assert ctx.len[GamepadAxisChangedEvent]() == 2
}

fn test_gamepad_axis_deadzone_filter() {
	mut ctx := TestContext.new()
	// Create test gamepad
	entity := ctx.send_gamepad_connection_event(none)
	settings := GamepadSettings{}.default_axis_settings
	ctx.send_raw_gamepad_event_batch([
		// Event below deadzone upperbound should be filtered
		raw_axis(entity, .left_stick_x, settings.deadzone_upperbound() - 0.01),
		// Event above deadzone lowerbound should be filtered
		raw_axis(entity, .left_stick_x, settings.deadzone_lowerbound() + 0.01),
	])
	ctx.update()
	assert ctx.len[GamepadAxisChangedEvent]() == 0
}

fn test_gamepad_axis_deadzone_rounded() {
	mut ctx := TestContext.new()
	// Create test gamepad
	entity := ctx.send_gamepad_connection_event(none)
	settings := GamepadSettings{}.default_axis_settings
	ctx.send_raw_gamepad_event_batch([
		raw_axis(entity, .left_stick_x, 1.0),
		// Event below deadzone upperbound should be rounded to 0
		raw_axis(entity, .left_stick_x, settings.deadzone_upperbound() - 0.01),
		raw_axis(entity, .left_stick_x, 1.0),
		// Event above deadzone lowerbound should be rounded to 0
		raw_axis(entity, .left_stick_x, settings.deadzone_lowerbound() + 0.01),
	])
	results := [f32(1.0), 0.0, 1.0, 0.0]
	ctx.update()
	events := ctx.messages[GamepadAxisChangedEvent]()
	for i, ev in events {
		assert ev.value == results[i]
	}
	assert ctx.len[GamepadAxisChangedEvent]() == 4
}

fn test_gamepad_axis_livezone_filter() {
	mut ctx := TestContext.new()
	// Create test gamepad
	entity := ctx.send_gamepad_connection_event(none)
	settings := GamepadSettings{}.default_axis_settings
	ctx.send_raw_gamepad_event_batch([
		raw_axis(entity, .left_stick_x, 1.0),
		// Event above livezone upperbound should be filtered
		raw_axis(entity, .left_stick_x, settings.livezone_upperbound() + 0.01),
		raw_axis(entity, .left_stick_x, -1.0),
		// Event below livezone lowerbound should be filtered
		raw_axis(entity, .left_stick_x, settings.livezone_lowerbound() - 0.01),
	])
	ctx.update()
	assert ctx.len[GamepadAxisChangedEvent]() == 2
}

fn test_gamepad_axis_livezone_rounded() {
	mut ctx := TestContext.new()
	// Create test gamepad
	entity := ctx.send_gamepad_connection_event(none)
	settings := GamepadSettings{}.default_axis_settings
	ctx.send_raw_gamepad_event_batch([
		// Event above livezone upperbound should be rounded to 1
		raw_axis(entity, .left_stick_x, settings.livezone_upperbound() + 0.01),
		// Event below livezone lowerbound should be rounded to -1
		raw_axis(entity, .left_stick_x, settings.livezone_lowerbound() - 0.01),
	])
	results := [f32(1.0), -1.0]
	ctx.update()
	events := ctx.messages[GamepadAxisChangedEvent]()
	for i, ev in events {
		assert ev.value == results[i]
	}
	assert ctx.len[GamepadAxisChangedEvent]() == 2
}

fn test_gamepad_buttons_pressed() {
	mut ctx := TestContext.new()
	// Create test gamepad
	entity := ctx.send_gamepad_connection_event(none)
	digital_settings := GamepadSettings{}.default_button_settings
	ctx.send_raw_gamepad_event_batch([
		raw_button(entity, .d_pad_down, digital_settings.press_threshold()),
	])
	ctx.update()
	assert ctx.len[GamepadButtonStateChangedEvent]() == 1
	for ev in ctx.messages[GamepadButtonStateChangedEvent]() {
		assert ev.button == .d_pad_down
		assert ev.state == .pressed
	}
	assert (ctx.gamepad(entity) or { panic('no gamepad') }).pressed(.d_pad_down)

	ctx.clear[GamepadButtonStateChangedEvent]()
	ctx.update()
	assert ctx.len[GamepadButtonStateChangedEvent]() == 0
	assert (ctx.gamepad(entity) or { panic('no gamepad') }).pressed(.d_pad_down)
}

fn test_gamepad_buttons_just_pressed() {
	mut ctx := TestContext.new()
	// Create test gamepad
	entity := ctx.send_gamepad_connection_event(none)
	digital_settings := GamepadSettings{}.default_button_settings
	ctx.send_raw_gamepad_event(raw_button(entity, .d_pad_down, digital_settings.press_threshold()))
	ctx.update()
	// Check it is flagged for this frame
	assert (ctx.gamepad(entity) or { panic('no gamepad') }).just_pressed(.d_pad_down)
	ctx.update()
	// Check it clears next frame
	assert !(ctx.gamepad(entity) or { panic('no gamepad') }).just_pressed(.d_pad_down)
}

fn test_gamepad_buttons_released() {
	mut ctx := TestContext.new()
	// Create test gamepad
	entity := ctx.send_gamepad_connection_event(none)
	digital_settings := GamepadSettings{}.default_button_settings
	ctx.send_raw_gamepad_event(raw_button(entity, .d_pad_down, digital_settings.press_threshold()))
	ctx.update()

	ctx.clear[GamepadButtonStateChangedEvent]()
	ctx.send_raw_gamepad_event(raw_button(entity, .d_pad_down, digital_settings.release_threshold() - 0.01))
	ctx.update()
	assert ctx.len[GamepadButtonStateChangedEvent]() == 1
	for ev in ctx.messages[GamepadButtonStateChangedEvent]() {
		assert ev.button == .d_pad_down
		assert ev.state == .released
	}
	assert !(ctx.gamepad(entity) or { panic('no gamepad') }).pressed(.d_pad_down)
	ctx.clear[GamepadButtonStateChangedEvent]()
	ctx.update()
	assert ctx.len[GamepadButtonStateChangedEvent]() == 0
}

fn test_gamepad_buttons_just_released() {
	mut ctx := TestContext.new()
	// Create test gamepad
	entity := ctx.send_gamepad_connection_event(none)
	digital_settings := GamepadSettings{}.default_button_settings
	ctx.send_raw_gamepad_event_batch([
		raw_button(entity, .d_pad_down, digital_settings.press_threshold()),
		raw_button(entity, .d_pad_down, digital_settings.release_threshold() - 0.01),
	])
	ctx.update()
	// Check it is flagged for this frame
	assert (ctx.gamepad(entity) or { panic('no gamepad') }).just_released(.d_pad_down)
	ctx.update()
	// Check it clears next frame
	assert !(ctx.gamepad(entity) or { panic('no gamepad') }).just_released(.d_pad_down)
}

fn test_gamepad_buttons_axis() {
	mut ctx := TestContext.new()
	// Create test gamepad
	entity := ctx.send_gamepad_connection_event(none)
	digital_settings := GamepadSettings{}.default_button_settings
	analog_settings := GamepadSettings{}.default_button_axis_settings
	release := digital_settings.release_threshold()
	ctx.send_raw_gamepad_event_batch([
		// Should trigger event
		raw_button(entity, .d_pad_down, digital_settings.press_threshold()),
		// Should trigger event
		raw_button(entity, .d_pad_down, release),
		// Shouldn't trigger a state changed event
		raw_button(entity, .d_pad_down, release - analog_settings.threshold * 1.01),
		// Shouldn't trigger any event
		raw_button(entity, .d_pad_down, release - (analog_settings.threshold * 1.5)),
		// Shouldn't trigger a state changed event
		raw_button(entity, .d_pad_down, release - (analog_settings.threshold * 2.02)),
	])
	ctx.update()
	assert ctx.len[GamepadButtonStateChangedEvent]() == 2
	assert ctx.len[GamepadButtonChangedEvent]() == 4
}
