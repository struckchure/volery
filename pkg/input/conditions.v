module input

import volery.pkg.ecs

// Run conditions on buttons (Bevy's `bevy_input::common_conditions`).

struct InputPressedCond[T] {
	input T
mut:
	inputs ecs.Res[ButtonInput[T]]
}

fn (mut c InputPressedCond[T]) run() !bool {
	return c.inputs.get().pressed(c.input)
}

struct InputJustPressedCond[T] {
	input T
mut:
	inputs ecs.Res[ButtonInput[T]]
}

fn (mut c InputJustPressedCond[T]) run() !bool {
	return c.inputs.get().just_pressed(c.input)
}

struct InputJustReleasedCond[T] {
	input T
mut:
	inputs ecs.Res[ButtonInput[T]]
}

fn (mut c InputJustReleasedCond[T]) run() !bool {
	return c.inputs.get().just_released(c.input)
}

struct InputToggleActiveCond[T] {
	input T
mut:
	active bool
	inputs ecs.Res[ButtonInput[T]]
}

fn (mut c InputToggleActiveCond[T]) run() !bool {
	if c.inputs.get().just_pressed(c.input) {
		c.active = !c.active
	}
	return c.active
}

// input_pressed is true while `input` is held down.
pub fn input_pressed[T](input T) ecs.Condition {
	return ecs.condition(InputPressedCond[T]{
		input: input
	})
}

// input_just_pressed is true in the frame `input` is pressed.
pub fn input_just_pressed[T](input T) ecs.Condition {
	return ecs.condition(InputJustPressedCond[T]{
		input: input
	})
}

// input_just_released is true in the frame `input` is released.
pub fn input_just_released[T](input T) ecs.Condition {
	return ecs.condition(InputJustReleasedCond[T]{
		input: input
	})
}

// input_toggle_active starts at `default` and flips each time `input` is
// pressed.
pub fn input_toggle_active[T](default bool, input T) ecs.Condition {
	return ecs.condition(InputToggleActiveCond[T]{
		input:  input
		active: default
	})
}
