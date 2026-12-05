module input

import time
import volery.pkg.ecs
import volery.pkg.log as vlog
import volery.pkg.math

// Gamepads (Bevy's `gamepad.rs`). A gamepad is an entity: the backend
// writes a `GamepadConnectionEvent` for it, `GamepadConnectionSystem` gives
// it a `Gamepad` (and, through the required component, `GamepadSettings`),
// and `GamepadEventProcessingSystem` filters the backend's `RawGamepadEvent`s
// through the settings into `Gamepad` state and processed messages.

const gamepad_log = vlog.target('volery.input.gamepad')

// GamepadButton is a gamepad button, mapped to [0, 1] (Bevy's
// `GamepadButton`). Bevy's `Other(u32)` is `GamepadButton.other(n)`: the
// enum is backed by a u32 and the codes after `d_pad_right` hold the
// non-standard buttons, so the type stays a plain value that fits
// `ButtonInput`, `Axis` and map keys, as `MouseButton.other` does. `str()`
// gives Bevy's `Debug` name (`South`, `Other(3)`).
pub enum GamepadButton as u32 {
	south // bottom action button (PS: Cross, Xbox: A)
	east  // right action button (PS: Circle, Xbox: B)
	north // upper action button (PS: Triangle, Xbox: Y)
	west  // left action button (PS: Square, Xbox: X)
	c
	z
	left_trigger
	left_trigger2
	right_trigger
	right_trigger2
	@select
	start
	mode
	left_thumb
	right_thumb
	d_pad_up
	d_pad_down
	d_pad_left
	d_pad_right
}

const gamepad_button_names = ['South', 'East', 'North', 'West', 'C', 'Z', 'LeftTrigger', 'LeftTrigger2',
	'RightTrigger', 'RightTrigger2', 'Select', 'Start', 'Mode', 'LeftThumb', 'RightThumb', 'DPadUp',
	'DPadDown', 'DPadLeft', 'DPadRight']

// GamepadButton.other returns the non-standard button `n` (Bevy's
// `GamepadButton::Other(n)`); `n` may not be stable across platforms.
pub fn GamepadButton.other(n u32) GamepadButton {
	return unsafe { GamepadButton(u32(GamepadButton.d_pad_right) + 1 + n) }
}

// GamepadButton.all returns the 19 standard buttons (Bevy's
// `GamepadButton::all`).
pub fn GamepadButton.all() []GamepadButton {
	return [.south, .east, .north, .west, .c, .z, .left_trigger, .left_trigger2, .right_trigger,
		.right_trigger2, .@select, .start, .mode, .left_thumb, .right_thumb, .d_pad_up, .d_pad_down,
		.d_pad_left, .d_pad_right]
}

// other_code returns `n` for `GamepadButton.other(n)`, none for a standard
// button.
pub fn (b GamepadButton) other_code() ?u32 {
	i := u32(b)
	if i < u32(gamepad_button_names.len) {
		return none
	}
	return i - u32(gamepad_button_names.len)
}

// str gives Bevy's variant name.
pub fn (b GamepadButton) str() string {
	i := u32(b)
	return if i < u32(gamepad_button_names.len) {
		gamepad_button_names[i]
	} else {
		'Other(${i - u32(gamepad_button_names.len)})'
	}
}

// GamepadAxis is a gamepad axis, mapped to [-1, 1] (Bevy's
// `GamepadAxis`). Bevy's `Other(u32)` is `GamepadAxis.other(n)`, as for
// `GamepadButton`.
pub enum GamepadAxis as u32 {
	left_stick_x
	left_stick_y
	left_z // left trigger on most controllers
	right_stick_x
	right_stick_y
	right_z // right trigger on most controllers
}

const gamepad_axis_names = ['LeftStickX', 'LeftStickY', 'LeftZ', 'RightStickX', 'RightStickY',
	'RightZ']

// GamepadAxis.other returns the non-standard axis `n` (Bevy's
// `GamepadAxis::Other(n)`).
pub fn GamepadAxis.other(n u32) GamepadAxis {
	return unsafe { GamepadAxis(u32(GamepadAxis.right_z) + 1 + n) }
}

// GamepadAxis.all returns the 6 standard axes (Bevy's `GamepadAxis::all`).
pub fn GamepadAxis.all() []GamepadAxis {
	return [.left_stick_x, .left_stick_y, .left_z, .right_stick_x, .right_stick_y, .right_z]
}

// other_code returns `n` for `GamepadAxis.other(n)`, none for a standard
// axis.
pub fn (a GamepadAxis) other_code() ?u32 {
	i := u32(a)
	if i < u32(gamepad_axis_names.len) {
		return none
	}
	return i - u32(gamepad_axis_names.len)
}

// str gives Bevy's variant name.
pub fn (a GamepadAxis) str() string {
	i := u32(a)
	return if i < u32(gamepad_axis_names.len) {
		gamepad_axis_names[i]
	} else {
		'Other(${i - u32(gamepad_axis_names.len)})'
	}
}

// GamepadInput is an axis or a button, so `Gamepad` keeps one `Axis` for
// both (Bevy's `GamepadInput`). A `GamepadAxis` or `GamepadButton` value
// converts to it implicitly, as Bevy's `From` impls do.
pub type GamepadInput = GamepadAxis | GamepadButton

// debug_gamepad_input prints like Bevy's `Debug`: `Axis(LeftStickX)`,
// `Button(South)`.
pub fn debug_gamepad_input(i GamepadInput) string {
	return match i {
		GamepadAxis { 'Axis(${i})' }
		GamepadButton { 'Button(${i})' }
	}
}

// Gamepad is a connected gamepad's state (Bevy's `Gamepad`): its USB ids,
// the digital state of its buttons and the analog state of its buttons
// and axes. `GamepadConnectionSystem` inserts it on the gamepad entity;
// it requires `GamepadSettings`.
pub struct Gamepad {
mut:
	vendor_id  ?u16
	product_id ?u16
	digital    ButtonInput[GamepadButton]
	analog     Axis[GamepadInput] = default_gamepad_analog()
}

// default_gamepad_analog sets every standard button and axis to 0, as
// Bevy's `Default for Gamepad` does.
fn default_gamepad_analog() Axis[GamepadInput] {
	mut analog := Axis[GamepadInput]{}
	for b in GamepadButton.all() {
		analog.set(b, 0.0)
	}
	for a in GamepadAxis.all() {
		analog.set(a, 0.0)
	}
	return analog
}

// required inserts the default `GamepadSettings` with a `Gamepad`
// (Bevy's `#[require(GamepadSettings)]`).
pub fn (g Gamepad) required() []ecs.Required {
	return [ecs.require(GamepadSettings{})]
}

// vendor_id returns the USB vendor id as assigned by the USB-IF, if known.
pub fn (g &Gamepad) vendor_id() ?u16 {
	return g.vendor_id
}

// product_id returns the USB product id as assigned by the vendor, if
// known.
pub fn (g &Gamepad) product_id() ?u16 {
	return g.product_id
}

// get returns the analog value of an axis or button, clamped to [-1, 1].
pub fn (g &Gamepad) get(input GamepadInput) ?f32 {
	return g.analog.get(input)
}

// get_unclamped returns the analog value of an axis or button as stored.
pub fn (g &Gamepad) get_unclamped(input GamepadInput) ?f32 {
	return g.analog.get_unclamped(input)
}

// left_stick returns the left stick as a vector.
pub fn (g &Gamepad) left_stick() math.Vec2 {
	return math.vec2(g.get(GamepadAxis.left_stick_x) or { 0.0 }, g.get(GamepadAxis.left_stick_y) or {
		0.0
	})
}

// right_stick returns the right stick as a vector.
pub fn (g &Gamepad) right_stick() math.Vec2 {
	return math.vec2(g.get(GamepadAxis.right_stick_x) or { 0.0 }, g.get(GamepadAxis.right_stick_y) or {
		0.0
	})
}

// dpad returns the directional pad as a vector.
pub fn (g &Gamepad) dpad() math.Vec2 {
	x := (g.get(GamepadButton.d_pad_right) or { 0.0 }) - (g.get(GamepadButton.d_pad_left) or {
		0.0
	})
	y := (g.get(GamepadButton.d_pad_up) or { 0.0 }) - (g.get(GamepadButton.d_pad_down) or {
		0.0
	})
	return math.vec2(x, y)
}

// pressed reports whether `button` is held down.
pub fn (g &Gamepad) pressed(button GamepadButton) bool {
	return g.digital.pressed(button)
}

// any_pressed reports whether any of `buttons` is held down.
pub fn (g &Gamepad) any_pressed(buttons []GamepadButton) bool {
	return g.digital.any_pressed(buttons)
}

// all_pressed reports whether every one of `buttons` is held down.
pub fn (g &Gamepad) all_pressed(buttons []GamepadButton) bool {
	return g.digital.all_pressed(buttons)
}

// just_pressed reports whether `button` was pressed this frame.
pub fn (g &Gamepad) just_pressed(button GamepadButton) bool {
	return g.digital.just_pressed(button)
}

// any_just_pressed reports whether any of `buttons` was pressed this frame.
pub fn (g &Gamepad) any_just_pressed(buttons []GamepadButton) bool {
	return g.digital.any_just_pressed(buttons)
}

// all_just_pressed reports whether every one of `buttons` was pressed this
// frame.
pub fn (g &Gamepad) all_just_pressed(buttons []GamepadButton) bool {
	return g.digital.all_just_pressed(buttons)
}

// just_released reports whether `button` was released this frame.
pub fn (g &Gamepad) just_released(button GamepadButton) bool {
	return g.digital.just_released(button)
}

// any_just_released reports whether any of `buttons` was released this
// frame.
pub fn (g &Gamepad) any_just_released(buttons []GamepadButton) bool {
	return g.digital.any_just_released(buttons)
}

// all_just_released reports whether every one of `buttons` was released
// this frame.
pub fn (g &Gamepad) all_just_released(buttons []GamepadButton) bool {
	return g.digital.all_just_released(buttons)
}

// get_pressed returns the held buttons.
pub fn (g &Gamepad) get_pressed() []GamepadButton {
	return g.digital.get_pressed()
}

// get_just_pressed returns the buttons pressed this frame.
pub fn (g &Gamepad) get_just_pressed() []GamepadButton {
	return g.digital.get_just_pressed()
}

// get_just_released returns the buttons released this frame.
pub fn (g &Gamepad) get_just_released() []GamepadButton {
	return g.digital.get_just_released()
}

// get_analog_axes returns every axis and button with an analog value.
pub fn (g &Gamepad) get_analog_axes() []GamepadInput {
	return g.analog.all_axes()
}

// digital returns the digital button state.
pub fn (g &Gamepad) digital() &ButtonInput[GamepadButton] {
	return &g.digital
}

// digital_mut returns the digital button state for writing (to mock
// input).
pub fn (mut g Gamepad) digital_mut() &ButtonInput[GamepadButton] {
	return &g.digital
}

// analog returns the analog state of buttons and axes.
pub fn (g &Gamepad) analog() &Axis[GamepadInput] {
	return &g.analog
}

// analog_mut returns the analog state for writing (to mock input).
pub fn (mut g Gamepad) analog_mut() &Axis[GamepadInput] {
	return &g.analog
}

// GamepadSettings is a gamepad's input filtering (Bevy's
// `GamepadSettings`): defaults plus per-button and per-axis overrides.
pub struct GamepadSettings {
pub mut:
	default_button_settings      ButtonSettings
	default_axis_settings        AxisSettings
	default_button_axis_settings ButtonAxisSettings
	button_settings              map[GamepadButton]ButtonSettings
	axis_settings                map[GamepadAxis]AxisSettings
	button_axis_settings         map[GamepadButton]ButtonAxisSettings
}

// get_button_settings returns the press thresholds for `button`.
pub fn (s &GamepadSettings) get_button_settings(button GamepadButton) ButtonSettings {
	return s.button_settings[button] or { s.default_button_settings }
}

// get_axis_settings returns the filtering for `axis`.
pub fn (s &GamepadSettings) get_axis_settings(axis GamepadAxis) AxisSettings {
	return s.axis_settings[axis] or { s.default_axis_settings }
}

// get_button_axis_settings returns the analog filtering for `button`.
pub fn (s &GamepadSettings) get_button_axis_settings(button GamepadButton) ButtonAxisSettings {
	return s.button_axis_settings[button] or { s.default_button_axis_settings }
}

// display_f32 prints a float like Rust's `Display`: `-2`, `0.1`.
fn display_f32(x f32) string {
	s := '${x}'
	return if s.ends_with('.0') { s[..s.len - 2] } else { s }
}

// ButtonSettingsErrorKind is which `ButtonSettings` check failed (the
// variants of Bevy's `ButtonSettingsError`).
pub enum ButtonSettingsErrorKind {
	release_threshold_out_of_range
	press_threshold_out_of_range
	release_threshold_greater_than_press_threshold
}

// ButtonSettingsError is an invalid `ButtonSettings` (Bevy's
// `ButtonSettingsError`). The value of an out-of-range error is in the
// field it names.
pub struct ButtonSettingsError {
	Error
pub:
	kind              ButtonSettingsErrorKind
	press_threshold   f32
	release_threshold f32
}

// msg returns Bevy's message.
pub fn (e ButtonSettingsError) msg() string {
	return match e.kind {
		.release_threshold_out_of_range {
			'invalid release_threshold ${display_f32(e.release_threshold)}, expected value [0.0..=1.0]'
		}
		.press_threshold_out_of_range {
			'invalid press_threshold ${display_f32(e.press_threshold)}, expected [0.0..=1.0]'
		}
		.release_threshold_greater_than_press_threshold {
			'invalid parameter values release_threshold ${display_f32(e.release_threshold)} press_threshold ${display_f32(e.press_threshold)}, expected release_threshold <= press_threshold'
		}
	}
}

// AxisSettingsErrorKind is which `AxisSettings` check failed (the variants
// of Bevy's `AxisSettingsError`).
pub enum AxisSettingsErrorKind {
	livezone_lowerbound_out_of_range
	deadzone_lowerbound_out_of_range
	deadzone_upperbound_out_of_range
	livezone_upperbound_out_of_range
	livezone_lowerbound_greater_than_deadzone_lowerbound
	deadzone_upperbound_greater_than_livezone_upperbound
	threshold
}

// AxisSettingsError is an invalid `AxisSettings` (Bevy's
// `AxisSettingsError`). The value of an out-of-range error is in the field
// it names.
pub struct AxisSettingsError {
	Error
pub:
	kind                AxisSettingsErrorKind
	livezone_lowerbound f32
	deadzone_lowerbound f32
	deadzone_upperbound f32
	livezone_upperbound f32
	threshold           f32
}

// msg returns Bevy's message.
pub fn (e AxisSettingsError) msg() string {
	return match e.kind {
		.livezone_lowerbound_out_of_range {
			'invalid livezone_lowerbound ${display_f32(e.livezone_lowerbound)}, expected value [-1.0..=0.0]'
		}
		.deadzone_lowerbound_out_of_range {
			'invalid deadzone_lowerbound ${display_f32(e.deadzone_lowerbound)}, expected value [-1.0..=0.0]'
		}
		.deadzone_upperbound_out_of_range {
			'invalid deadzone_upperbound ${display_f32(e.deadzone_upperbound)}, expected value [0.0..=1.0]'
		}
		.livezone_upperbound_out_of_range {
			'invalid livezone_upperbound ${display_f32(e.livezone_upperbound)}, expected value [0.0..=1.0]'
		}
		.livezone_lowerbound_greater_than_deadzone_lowerbound {
			'invalid parameter values livezone_lowerbound ${display_f32(e.livezone_lowerbound)} deadzone_lowerbound ${display_f32(e.deadzone_lowerbound)}, expected livezone_lowerbound <= deadzone_lowerbound'
		}
		.deadzone_upperbound_greater_than_livezone_upperbound {
			'invalid parameter values livezone_upperbound ${display_f32(e.livezone_upperbound)} deadzone_upperbound ${display_f32(e.deadzone_upperbound)}, expected deadzone_upperbound <= livezone_upperbound'
		}
		.threshold {
			'invalid threshold ${display_f32(e.threshold)}, expected 0.0 <= threshold <= 2.0'
		}
	}
}

fn in_range(v f32, lo f32, hi f32) bool {
	return lo <= v && v <= hi
}

// ButtonSettings is when a button counts as pressed or released (Bevy's
// `ButtonSettings`): pressed at or above `press_threshold`, released at
// or below `release_threshold`, unchanged in between. The zero value is
// Bevy's default (0.75, 0.65).
pub struct ButtonSettings {
mut:
	press_threshold   f32 = 0.75
	release_threshold f32 = 0.65
}

// ButtonSettings.new checks and returns button settings (Bevy's
// `ButtonSettings::new`): both thresholds in [0, 1], release <= press.
pub fn ButtonSettings.new(press_threshold f32, release_threshold f32) !ButtonSettings {
	if !in_range(release_threshold, 0.0, 1.0) {
		return ButtonSettingsError{
			kind:              .release_threshold_out_of_range
			release_threshold: release_threshold
		}
	}
	if !in_range(press_threshold, 0.0, 1.0) {
		return ButtonSettingsError{
			kind:            .press_threshold_out_of_range
			press_threshold: press_threshold
		}
	}
	if release_threshold > press_threshold {
		return ButtonSettingsError{
			kind:              .release_threshold_greater_than_press_threshold
			press_threshold:   press_threshold
			release_threshold: release_threshold
		}
	}
	return ButtonSettings{
		press_threshold:   press_threshold
		release_threshold: release_threshold
	}
}

// is_pressed reports whether `value` is at or above the press threshold.
pub fn (s &ButtonSettings) is_pressed(value f32) bool {
	return value >= s.press_threshold
}

// is_released reports whether `value` is at or below the release
// threshold.
pub fn (s &ButtonSettings) is_released(value f32) bool {
	return value <= s.release_threshold
}

// press_threshold returns the press threshold.
pub fn (s &ButtonSettings) press_threshold() f32 {
	return s.press_threshold
}

// try_set_press_threshold sets the press threshold, which must be in
// [release_threshold, 1].
pub fn (mut s ButtonSettings) try_set_press_threshold(value f32) ! {
	if in_range(value, s.release_threshold, 1.0) {
		s.press_threshold = value
		return
	}
	if !(0.0 <= value && value < 1.0) {
		return ButtonSettingsError{
			kind:            .press_threshold_out_of_range
			press_threshold: value
		}
	}
	return ButtonSettingsError{
		kind:              .release_threshold_greater_than_press_threshold
		press_threshold:   value
		release_threshold: s.release_threshold
	}
}

// set_press_threshold sets the press threshold if valid and returns the
// threshold now in effect.
pub fn (mut s ButtonSettings) set_press_threshold(value f32) f32 {
	s.try_set_press_threshold(value) or {}
	return s.press_threshold
}

// release_threshold returns the release threshold.
pub fn (s &ButtonSettings) release_threshold() f32 {
	return s.release_threshold
}

// try_set_release_threshold sets the release threshold, which must be in
// [0, press_threshold].
pub fn (mut s ButtonSettings) try_set_release_threshold(value f32) ! {
	if in_range(value, 0.0, s.press_threshold) {
		s.release_threshold = value
		return
	}
	if !(0.0 <= value && value < 1.0) {
		return ButtonSettingsError{
			kind:              .release_threshold_out_of_range
			release_threshold: value
		}
	}
	return ButtonSettingsError{
		kind:              .release_threshold_greater_than_press_threshold
		press_threshold:   s.press_threshold
		release_threshold: value
	}
}

// set_release_threshold sets the release threshold if valid and returns
// the threshold now in effect.
pub fn (mut s ButtonSettings) set_release_threshold(value f32) f32 {
	s.try_set_release_threshold(value) or {}
	return s.release_threshold
}

// AxisSettings is how an axis is filtered (Bevy's `AxisSettings`): values
// in the dead zone [deadzone_lowerbound, deadzone_upperbound] read 0,
// values past the live zone bounds read -1 or 1, values between are
// rescaled, and a change smaller than `threshold` is ignored. The zero
// value is Bevy's default.
pub struct AxisSettings {
mut:
	livezone_upperbound f32 = 1.0
	deadzone_upperbound f32 = 0.05
	deadzone_lowerbound f32 = -0.05
	livezone_lowerbound f32 = -1.0
	threshold           f32 = 0.01
}

// AxisSettings.new checks and returns axis settings (Bevy's
// `AxisSettings::new`).
pub fn AxisSettings.new(livezone_lowerbound f32, deadzone_lowerbound f32, deadzone_upperbound f32, livezone_upperbound f32, threshold f32) !AxisSettings {
	if !in_range(livezone_lowerbound, -1.0, 0.0) {
		return AxisSettingsError{
			kind:                .livezone_lowerbound_out_of_range
			livezone_lowerbound: livezone_lowerbound
		}
	}
	if !in_range(deadzone_lowerbound, -1.0, 0.0) {
		return AxisSettingsError{
			kind:                .deadzone_lowerbound_out_of_range
			deadzone_lowerbound: deadzone_lowerbound
		}
	}
	if !in_range(deadzone_upperbound, 0.0, 1.0) {
		return AxisSettingsError{
			kind:                .deadzone_upperbound_out_of_range
			deadzone_upperbound: deadzone_upperbound
		}
	}
	if !in_range(livezone_upperbound, 0.0, 1.0) {
		return AxisSettingsError{
			kind:                .livezone_upperbound_out_of_range
			livezone_upperbound: livezone_upperbound
		}
	}
	if livezone_lowerbound > deadzone_lowerbound {
		return AxisSettingsError{
			kind:                .livezone_lowerbound_greater_than_deadzone_lowerbound
			livezone_lowerbound: livezone_lowerbound
			deadzone_lowerbound: deadzone_lowerbound
		}
	}
	if deadzone_upperbound > livezone_upperbound {
		return AxisSettingsError{
			kind:                .deadzone_upperbound_greater_than_livezone_upperbound
			livezone_upperbound: livezone_upperbound
			deadzone_upperbound: deadzone_upperbound
		}
	}
	if !in_range(threshold, 0.0, 2.0) {
		return AxisSettingsError{
			kind:      .threshold
			threshold: threshold
		}
	}
	return AxisSettings{
		livezone_lowerbound: livezone_lowerbound
		deadzone_lowerbound: deadzone_lowerbound
		deadzone_upperbound: deadzone_upperbound
		livezone_upperbound: livezone_upperbound
		threshold:           threshold
	}
}

// livezone_upperbound returns the value above which the axis reads 1.
pub fn (s &AxisSettings) livezone_upperbound() f32 {
	return s.livezone_upperbound
}

// try_set_livezone_upperbound sets it; it must be in [0, 1] and not below
// the dead zone's upper bound.
pub fn (mut s AxisSettings) try_set_livezone_upperbound(value f32) ! {
	if !in_range(value, 0.0, 1.0) {
		return AxisSettingsError{
			kind:                .livezone_upperbound_out_of_range
			livezone_upperbound: value
		}
	}
	if value < s.deadzone_upperbound {
		return AxisSettingsError{
			kind:                .deadzone_upperbound_greater_than_livezone_upperbound
			livezone_upperbound: value
			deadzone_upperbound: s.deadzone_upperbound
		}
	}
	s.livezone_upperbound = value
}

// set_livezone_upperbound sets it if valid and returns the value in
// effect.
pub fn (mut s AxisSettings) set_livezone_upperbound(value f32) f32 {
	s.try_set_livezone_upperbound(value) or {}
	return s.livezone_upperbound
}

// deadzone_upperbound returns the upper bound of the dead zone.
pub fn (s &AxisSettings) deadzone_upperbound() f32 {
	return s.deadzone_upperbound
}

// try_set_deadzone_upperbound sets it; it must be in [0, 1] and not above
// the live zone's upper bound.
pub fn (mut s AxisSettings) try_set_deadzone_upperbound(value f32) ! {
	if !in_range(value, 0.0, 1.0) {
		return AxisSettingsError{
			kind:                .deadzone_upperbound_out_of_range
			deadzone_upperbound: value
		}
	}
	if s.livezone_upperbound < value {
		return AxisSettingsError{
			kind:                .deadzone_upperbound_greater_than_livezone_upperbound
			livezone_upperbound: s.livezone_upperbound
			deadzone_upperbound: value
		}
	}
	s.deadzone_upperbound = value
}

// set_deadzone_upperbound sets it if valid and returns the value in
// effect.
pub fn (mut s AxisSettings) set_deadzone_upperbound(value f32) f32 {
	s.try_set_deadzone_upperbound(value) or {}
	return s.deadzone_upperbound
}

// livezone_lowerbound returns the value below which the axis reads -1.
pub fn (s &AxisSettings) livezone_lowerbound() f32 {
	return s.livezone_lowerbound
}

// try_set_livezone_lowerbound sets it; it must be in [-1, 0] and not above
// the dead zone's lower bound.
pub fn (mut s AxisSettings) try_set_livezone_lowerbound(value f32) ! {
	if !in_range(value, -1.0, 0.0) {
		return AxisSettingsError{
			kind:                .livezone_lowerbound_out_of_range
			livezone_lowerbound: value
		}
	}
	if value > s.deadzone_lowerbound {
		return AxisSettingsError{
			kind:                .livezone_lowerbound_greater_than_deadzone_lowerbound
			livezone_lowerbound: value
			deadzone_lowerbound: s.deadzone_lowerbound
		}
	}
	s.livezone_lowerbound = value
}

// set_livezone_lowerbound sets it if valid and returns the value in
// effect.
pub fn (mut s AxisSettings) set_livezone_lowerbound(value f32) f32 {
	s.try_set_livezone_lowerbound(value) or {}
	return s.livezone_lowerbound
}

// deadzone_lowerbound returns the lower bound of the dead zone.
pub fn (s &AxisSettings) deadzone_lowerbound() f32 {
	return s.deadzone_lowerbound
}

// try_set_deadzone_lowerbound sets it; it must be in [-1, 0] and not below
// the live zone's lower bound.
pub fn (mut s AxisSettings) try_set_deadzone_lowerbound(value f32) ! {
	if !in_range(value, -1.0, 0.0) {
		return AxisSettingsError{
			kind:                .deadzone_lowerbound_out_of_range
			deadzone_lowerbound: value
		}
	}
	if s.livezone_lowerbound > value {
		return AxisSettingsError{
			kind:                .livezone_lowerbound_greater_than_deadzone_lowerbound
			livezone_lowerbound: s.livezone_lowerbound
			deadzone_lowerbound: value
		}
	}
	s.deadzone_lowerbound = value
}

// set_deadzone_lowerbound sets it if valid and returns the value in
// effect.
pub fn (mut s AxisSettings) set_deadzone_lowerbound(value f32) f32 {
	s.try_set_deadzone_lowerbound(value) or {}
	return s.deadzone_lowerbound
}

// threshold returns the smallest change that is registered.
pub fn (s &AxisSettings) threshold() f32 {
	return s.threshold
}

// try_set_threshold sets it; it must be in [0, 2].
pub fn (mut s AxisSettings) try_set_threshold(value f32) ! {
	if !in_range(value, 0.0, 2.0) {
		return AxisSettingsError{
			kind:      .threshold
			threshold: value
		}
	}
	s.threshold = value
}

// set_threshold sets it if valid and returns the value in effect.
pub fn (mut s AxisSettings) set_threshold(value f32) f32 {
	s.try_set_threshold(value) or {}
	return s.threshold
}

// clamp returns 0 in the dead zone, 1 or -1 past the live zone bounds,
// and `raw_value` otherwise.
pub fn (s &AxisSettings) clamp(raw_value f32) f32 {
	return if s.deadzone_lowerbound <= raw_value && raw_value <= s.deadzone_upperbound {
		0.0
	} else if raw_value >= s.livezone_upperbound {
		1.0
	} else if raw_value <= s.livezone_lowerbound {
		-1.0
	} else {
		raw_value
	}
}

fn should_register_change(threshold f32, new_raw_value f32, old_raw_value ?f32) bool {
	old := old_raw_value or { return true }
	d := new_raw_value - old
	return (if d < 0 { -d } else { d }) >= threshold
}

// FilteredAxisPosition is a filtered value: the rescaled position and the
// raw value it came from (Bevy's `FilteredAxisPosition` and
// `FilteredButtonAxisPosition`; Bevy's `ScaledAxis*Position` enums only
// ever become an `f32`, so `scaled` is that `f32`).
struct FilteredAxisPosition {
	scaled f32
	raw    f32
}

// filter clamps `new_raw_value` and returns it rescaled, or none when it
// moved less than the threshold from `old_raw_value`.
fn (s &AxisSettings) filter(new_raw_value f32, old_raw_value ?f32) ?FilteredAxisPosition {
	clamped_unscaled := s.clamp(new_raw_value)
	if !should_register_change(s.threshold, clamped_unscaled, old_raw_value) {
		return none
	}
	return FilteredAxisPosition{
		scaled: s.axis_position_from_value(clamped_unscaled)
		raw:    new_raw_value
	}
}

// axis_position_from_value is Bevy's `get_axis_position_from_value`
// followed by `ScaledAxisWithDeadZonePosition::to_f32`.
fn (s &AxisSettings) axis_position_from_value(value f32) f32 {
	return if value < s.deadzone_upperbound && value > s.deadzone_lowerbound {
		0.0
	} else if value > s.livezone_upperbound {
		1.0
	} else if value < s.livezone_lowerbound {
		-1.0
	} else if value >= s.deadzone_upperbound {
		linear_remapping(value, s.deadzone_upperbound, s.livezone_upperbound, 0.0, 1.0)
	} else {
		linear_remapping(value, s.livezone_lowerbound, s.deadzone_lowerbound, -1.0, 0.0)
	}
}

fn linear_remapping(value f32, old_start f32, old_end f32, new_start f32, new_end f32) f32 {
	return ((value - old_start) / (old_end - old_start)) * (new_end - new_start) + new_start
}

// ButtonAxisSettings is how a button's analog value is filtered (Bevy's
// `ButtonAxisSettings`): at or below `low` it reads 0, at or above `high`
// 1, between it is rescaled, and a change smaller than `threshold` is
// ignored. The zero value is Bevy's default.
pub struct ButtonAxisSettings {
pub mut:
	high      f32 = 0.95
	low       f32 = 0.05
	threshold f32 = 0.01
}

fn (s &ButtonAxisSettings) clamp(raw_value f32) f32 {
	if raw_value <= s.low {
		return 0.0
	}
	if raw_value >= s.high {
		return 1.0
	}
	return raw_value
}

fn (s &ButtonAxisSettings) filter(new_raw_value f32, old_raw_value ?f32) ?FilteredAxisPosition {
	clamped_unscaled := s.clamp(new_raw_value)
	if !should_register_change(s.threshold, clamped_unscaled, old_raw_value) {
		return none
	}
	return FilteredAxisPosition{
		scaled: s.axis_position_from_value(clamped_unscaled)
		raw:    new_raw_value
	}
}

fn (s &ButtonAxisSettings) axis_position_from_value(value f32) f32 {
	return if value <= s.low {
		0.0
	} else if value >= s.high {
		1.0
	} else {
		linear_remapping(value, s.low, s.high, 0.0, 1.0)
	}
}

fn debug_opt_u16(v ?u16) string {
	return if x := v { 'Some(${x})' } else { 'None' }
}

// GamepadConnected is a connection with the gamepad's name and USB ids
// (Bevy's `GamepadConnection::Connected`).
pub struct GamepadConnected {
pub:
	name       string
	vendor_id  ?u16
	product_id ?u16
}

// GamepadDisconnected is a disconnection (Bevy's
// `GamepadConnection::Disconnected`).
pub struct GamepadDisconnected {}

// GamepadConnection is a change in a gamepad's connection (Bevy's
// `GamepadConnection`).
pub type GamepadConnection = GamepadConnected | GamepadDisconnected

// debug_gamepad_connection prints like Bevy's `Debug`.
pub fn debug_gamepad_connection(c GamepadConnection) string {
	return match c {
		GamepadConnected {
			'Connected { name: "${c.name}", vendor_id: ${debug_opt_u16(c.vendor_id)}, product_id: ${debug_opt_u16(c.product_id)} }'
		}
		GamepadDisconnected {
			'Disconnected'
		}
	}
}

// GamepadConnectionEvent is a gamepad connecting or disconnecting (Bevy's
// `GamepadConnectionEvent`).
pub struct GamepadConnectionEvent {
pub:
	gamepad    ecs.Entity
	connection GamepadConnection
}

// GamepadConnectionEvent.new returns a connection event.
pub fn GamepadConnectionEvent.new(gamepad ecs.Entity, connection GamepadConnection) GamepadConnectionEvent {
	return GamepadConnectionEvent{
		gamepad:    gamepad
		connection: connection
	}
}

// connected reports whether the gamepad connected.
pub fn (e &GamepadConnectionEvent) connected() bool {
	return e.connection is GamepadConnected
}

// disconnected reports whether the gamepad disconnected.
pub fn (e &GamepadConnectionEvent) disconnected() bool {
	return !e.connected()
}

// str prints like Bevy's `Debug`.
pub fn (e GamepadConnectionEvent) str() string {
	return 'GamepadConnectionEvent { gamepad: ${e.gamepad}, connection: ${debug_gamepad_connection(e.connection)} }'
}

// RawGamepadButtonChangedEvent is a button's value from the backend,
// before `GamepadSettings` filtering (Bevy's
// `RawGamepadButtonChangedEvent`).
pub struct RawGamepadButtonChangedEvent {
pub:
	gamepad ecs.Entity
	button  GamepadButton
	value   f32
}

// RawGamepadButtonChangedEvent.new returns a raw button event.
pub fn RawGamepadButtonChangedEvent.new(gamepad ecs.Entity, button GamepadButton, value f32) RawGamepadButtonChangedEvent {
	return RawGamepadButtonChangedEvent{
		gamepad: gamepad
		button:  button
		value:   value
	}
}

// str prints like Bevy's `Debug`.
pub fn (e RawGamepadButtonChangedEvent) str() string {
	return 'RawGamepadButtonChangedEvent { gamepad: ${e.gamepad}, button: ${e.button}, value: ${debug_f32(e.value)} }'
}

// RawGamepadAxisChangedEvent is an axis's value from the backend, before
// `GamepadSettings` filtering (Bevy's `RawGamepadAxisChangedEvent`).
pub struct RawGamepadAxisChangedEvent {
pub:
	gamepad ecs.Entity
	axis    GamepadAxis
	value   f32
}

// RawGamepadAxisChangedEvent.new returns a raw axis event.
pub fn RawGamepadAxisChangedEvent.new(gamepad ecs.Entity, axis GamepadAxis, value f32) RawGamepadAxisChangedEvent {
	return RawGamepadAxisChangedEvent{
		gamepad: gamepad
		axis:    axis
		value:   value
	}
}

// str prints like Bevy's `Debug`.
pub fn (e RawGamepadAxisChangedEvent) str() string {
	return 'RawGamepadAxisChangedEvent { gamepad: ${e.gamepad}, axis: ${e.axis}, value: ${debug_f32(e.value)} }'
}

// RawGamepadEvent is any raw gamepad event, in the order the backend saw
// them (Bevy's `RawGamepadEvent`). The backend writes these;
// `GamepadEventProcessingSystem` reads them.
pub type RawGamepadEvent = GamepadConnectionEvent
	| RawGamepadAxisChangedEvent
	| RawGamepadButtonChangedEvent

// debug_raw_gamepad_event prints like Bevy's `Debug`.
pub fn debug_raw_gamepad_event(e RawGamepadEvent) string {
	return match e {
		GamepadConnectionEvent { 'Connection(${e})' }
		RawGamepadButtonChangedEvent { 'Button(${e})' }
		RawGamepadAxisChangedEvent { 'Axis(${e})' }
	}
}

// GamepadButtonStateChangedEvent is a button's digital state changing
// (Bevy's `GamepadButtonStateChangedEvent`).
pub struct GamepadButtonStateChangedEvent {
pub:
	entity ecs.Entity
	button GamepadButton
	state  ButtonState
}

// GamepadButtonStateChangedEvent.new returns a button state event.
pub fn GamepadButtonStateChangedEvent.new(entity ecs.Entity, button GamepadButton, state ButtonState) GamepadButtonStateChangedEvent {
	return GamepadButtonStateChangedEvent{
		entity: entity
		button: button
		state:  state
	}
}

// str prints like Bevy's `Debug`.
pub fn (e GamepadButtonStateChangedEvent) str() string {
	return 'GamepadButtonStateChangedEvent { entity: ${e.entity}, button: ${e.button}, state: ${e.state} }'
}

// GamepadButtonChangedEvent is a button's filtered analog value changing,
// rescaled to [0, 1] (Bevy's `GamepadButtonChangedEvent`).
pub struct GamepadButtonChangedEvent {
pub:
	entity ecs.Entity
	button GamepadButton
	state  ButtonState
	value  f32
}

// GamepadButtonChangedEvent.new returns a button value event.
pub fn GamepadButtonChangedEvent.new(entity ecs.Entity, button GamepadButton, state ButtonState, value f32) GamepadButtonChangedEvent {
	return GamepadButtonChangedEvent{
		entity: entity
		button: button
		state:  state
		value:  value
	}
}

// str prints like Bevy's `Debug`.
pub fn (e GamepadButtonChangedEvent) str() string {
	return 'GamepadButtonChangedEvent { entity: ${e.entity}, button: ${e.button}, state: ${e.state}, value: ${debug_f32(e.value)} }'
}

// GamepadAxisChangedEvent is an axis's filtered value changing, rescaled
// by its `AxisSettings` (Bevy's `GamepadAxisChangedEvent`).
pub struct GamepadAxisChangedEvent {
pub:
	entity ecs.Entity
	axis   GamepadAxis
	value  f32
}

// GamepadAxisChangedEvent.new returns an axis value event.
pub fn GamepadAxisChangedEvent.new(entity ecs.Entity, axis GamepadAxis, value f32) GamepadAxisChangedEvent {
	return GamepadAxisChangedEvent{
		entity: entity
		axis:   axis
		value:  value
	}
}

// str prints like Bevy's `Debug`.
pub fn (e GamepadAxisChangedEvent) str() string {
	return 'GamepadAxisChangedEvent { entity: ${e.entity}, axis: ${e.axis}, value: ${debug_f32(e.value)} }'
}

// GamepadEvent is any processed gamepad event, in frame order (Bevy's
// `GamepadEvent`), for when the relative order of connection, button and
// axis events matters.
pub type GamepadEvent = GamepadAxisChangedEvent
	| GamepadButtonChangedEvent
	| GamepadConnectionEvent

// debug_gamepad_event prints like Bevy's `Debug`.
pub fn debug_gamepad_event(e GamepadEvent) string {
	return match e {
		GamepadConnectionEvent { 'Connection(${e})' }
		GamepadButtonChangedEvent { 'Button(${e})' }
		GamepadAxisChangedEvent { 'Axis(${e})' }
	}
}

// GamepadConnectionSystem gives connected gamepads a `Name` and a
// `Gamepad` (and so `GamepadSettings`), and removes `Gamepad` from
// disconnected ones, keeping the entity and its settings for a reconnect
// (Bevy's `gamepad_connection_system`).
pub struct GamepadConnectionSystem {
mut:
	commands          ecs.Commands
	connection_events ecs.MessageReader[GamepadConnectionEvent]
}

// run applies the frame's connection events.
pub fn (mut s GamepadConnectionSystem) run() ! {
	for ev in s.connection_events.read() {
		id := ev.gamepad
		match ev.connection {
			GamepadConnected {
				if !s.commands.world_ref().contains(id) {
					gamepad_log.warn('Gamepad ${id} removed before handling connection event.')
					continue
				}
				s.commands.entity(id).insert(ecs.Name.new(ev.connection.name)).insert(Gamepad{
					vendor_id:  ev.connection.vendor_id
					product_id: ev.connection.product_id
				})
				gamepad_log.info('Gamepad ${id} connected.')
			}
			GamepadDisconnected {
				if !s.commands.world_ref().contains(id) {
					gamepad_log.warn('Gamepad ${id} removed before handling disconnection event. You can ignore this if you manually removed it.')
					continue
				}
				s.commands.entity(id).remove[Gamepad]()
				gamepad_log.info('Gamepad ${id} disconnected.')
			}
		}
	}
}

struct GamepadWithSettings {
	settings &GamepadSettings
mut:
	gamepad &Gamepad
}

// GamepadEventProcessingSystem filters the frame's `RawGamepadEvent`s
// through each gamepad's `GamepadSettings`, updates its `Gamepad` and
// writes the processed messages (Bevy's `gamepad_event_processing_system`).
pub struct GamepadEventProcessingSystem {
mut:
	gamepads                 ecs.Query[GamepadWithSettings]
	raw_events               ecs.MessageReader[RawGamepadEvent]
	processed_events         ecs.MessageWriter[GamepadEvent]
	processed_axis_events    ecs.MessageWriter[GamepadAxisChangedEvent]
	processed_digital_events ecs.MessageWriter[GamepadButtonStateChangedEvent]
	processed_analog_events  ecs.MessageWriter[GamepadButtonChangedEvent]
}

// run processes the frame's raw events.
pub fn (mut s GamepadEventProcessingSystem) run() ! {
	// Clear the digital state without marking changes (Bevy's
	// `bypass_change_detection`): `iter` never marks.
	for mut it in s.gamepads.iter() {
		it.gamepad.digital.clear()
	}
	for event in s.raw_events.read() {
		match event {
			// Connections insert and remove components, in
			// `GamepadConnectionSystem`.
			GamepadConnectionEvent {
				s.processed_events.write(GamepadEvent(event))
			}
			RawGamepadAxisChangedEvent {
				mut it := s.gamepads.get_mut(event.gamepad) or { continue }
				mut gamepad := it.gamepad
				filtered := it.settings.get_axis_settings(event.axis).filter(event.value,
					gamepad.get(event.axis)) or { continue }
				gamepad.analog.set(event.axis, filtered.raw)
				send := GamepadAxisChangedEvent.new(event.gamepad, event.axis, filtered.scaled)
				s.processed_axis_events.write(send)
				s.processed_events.write(GamepadEvent(send))
			}
			RawGamepadButtonChangedEvent {
				mut it := s.gamepads.get_mut(event.gamepad) or { continue }
				mut gamepad := it.gamepad
				button := event.button
				filtered := it.settings.get_button_axis_settings(button).filter(event.value,
					gamepad.get(button)) or { continue }
				button_settings := it.settings.get_button_settings(button)
				gamepad.analog.set(button, filtered.raw)
				if button_settings.is_released(filtered.raw) {
					if gamepad.pressed(button) {
						s.processed_digital_events.write(GamepadButtonStateChangedEvent.new(event.gamepad,
							button, .released))
					}
					gamepad.digital.release(button)
				} else if button_settings.is_pressed(filtered.raw) {
					if !gamepad.pressed(button) {
						s.processed_digital_events.write(GamepadButtonStateChangedEvent.new(event.gamepad,
							button, .pressed))
					}
					gamepad.digital.press(button)
				}
				state := if gamepad.digital.pressed(button) {
					ButtonState.pressed
				} else {
					ButtonState.released
				}
				send := GamepadButtonChangedEvent.new(event.gamepad, button, state, filtered.scaled)
				s.processed_analog_events.write(send)
				s.processed_events.write(GamepadEvent(send))
			}
		}
	}
}

// GamepadRumbleIntensity is the strength of a gamepad's two rumble motors,
// each in [0, 1] (Bevy's `GamepadRumbleIntensity`). The strong motor is
// usually the low-frequency one, the weak motor the high-frequency one.
pub struct GamepadRumbleIntensity {
pub:
	strong_motor f32
	weak_motor   f32
}

// gamepad_rumble_max rumbles both motors at full strength (Bevy's
// `GamepadRumbleIntensity::MAX`).
pub const gamepad_rumble_max = GamepadRumbleIntensity{
	strong_motor: 1.0
	weak_motor:   1.0
}

// gamepad_rumble_weak_max rumbles the weak motor at full strength (Bevy's
// `GamepadRumbleIntensity::WEAK_MAX`).
pub const gamepad_rumble_weak_max = GamepadRumbleIntensity{
	strong_motor: 0.0
	weak_motor:   1.0
}

// gamepad_rumble_strong_max rumbles the strong motor at full strength
// (Bevy's `GamepadRumbleIntensity::STRONG_MAX`).
pub const gamepad_rumble_strong_max = GamepadRumbleIntensity{
	strong_motor: 1.0
	weak_motor:   0.0
}

// GamepadRumbleIntensity.weak_motor rumbles only the weak motor.
pub fn GamepadRumbleIntensity.weak_motor(intensity f32) GamepadRumbleIntensity {
	return GamepadRumbleIntensity{
		weak_motor:   intensity
		strong_motor: 0.0
	}
}

// GamepadRumbleIntensity.strong_motor rumbles only the strong motor.
pub fn GamepadRumbleIntensity.strong_motor(intensity f32) GamepadRumbleIntensity {
	return GamepadRumbleIntensity{
		strong_motor: intensity
		weak_motor:   0.0
	}
}

// str prints like Bevy's `Debug`.
pub fn (i GamepadRumbleIntensity) str() string {
	return 'GamepadRumbleIntensity { strong_motor: ${debug_f32(i.strong_motor)}, weak_motor: ${debug_f32(i.weak_motor)} }'
}

// GamepadRumbleAdd adds a rumble to a gamepad for `duration`; rumbles
// stack, summing their intensities (Bevy's `GamepadRumbleRequest::Add`).
pub struct GamepadRumbleAdd {
pub:
	duration  time.Duration
	intensity GamepadRumbleIntensity
	gamepad   ecs.Entity
}

// GamepadRumbleStop stops every rumble of a gamepad (Bevy's
// `GamepadRumbleRequest::Stop`).
pub struct GamepadRumbleStop {
pub:
	gamepad ecs.Entity
}

// GamepadRumbleRequest asks the backend to rumble or stop rumbling a
// gamepad (Bevy's `GamepadRumbleRequest`). Write it as a message; a
// backend without rumble support ignores it.
pub type GamepadRumbleRequest = GamepadRumbleAdd | GamepadRumbleStop

// gamepad returns the gamepad the request is for.
pub fn (r GamepadRumbleRequest) gamepad() ecs.Entity {
	return match r {
		GamepadRumbleAdd { r.gamepad }
		GamepadRumbleStop { r.gamepad }
	}
}
