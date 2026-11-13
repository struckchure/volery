module input

// Bevy's `button_input.rs` tests.

enum DummyInput {
	input1
	input2
}

fn test_press() {
	mut input := ButtonInput[DummyInput]{}
	assert !input.pressed.contains(.input1)
	assert !input.just_pressed.contains(.input1)
	input.press(.input1)
	assert input.just_pressed.contains(.input1)
	assert input.pressed.contains(.input1)
}

fn test_pressed() {
	mut input := ButtonInput[DummyInput]{}
	assert !input.pressed(.input1)
	input.press(.input1)
	assert input.pressed(.input1)
}

fn test_any_pressed() {
	mut input := ButtonInput[DummyInput]{}
	assert !input.any_pressed([DummyInput.input1])
	assert !input.any_pressed([DummyInput.input2])
	assert !input.any_pressed([DummyInput.input1, .input2])
	input.press(.input1)
	assert input.any_pressed([DummyInput.input1])
	assert !input.any_pressed([DummyInput.input2])
	assert input.any_pressed([DummyInput.input1, .input2])
}

fn test_all_pressed() {
	mut input := ButtonInput[DummyInput]{}
	assert !input.all_pressed([DummyInput.input1])
	assert !input.all_pressed([DummyInput.input2])
	assert !input.all_pressed([DummyInput.input1, .input2])
	input.press(.input1)
	assert input.all_pressed([DummyInput.input1])
	assert !input.all_pressed([DummyInput.input1, .input2])
	input.press(.input2)
	assert input.all_pressed([DummyInput.input1, .input2])
}

fn test_release() {
	mut input := ButtonInput[DummyInput]{}
	input.press(.input1)
	assert input.pressed.contains(.input1)
	assert !input.just_released.contains(.input1)
	input.release(.input1)
	assert !input.pressed.contains(.input1)
	assert input.just_released.contains(.input1)
}

fn test_release_all() {
	mut input := ButtonInput[DummyInput]{}
	input.press(.input1)
	input.press(.input2)
	input.release_all()
	assert input.pressed.len == 0
	assert input.just_released.contains(.input1)
	assert input.just_released.contains(.input2)
}

fn test_just_pressed() {
	mut input := ButtonInput[DummyInput]{}
	assert !input.just_pressed(.input1)
	input.press(.input1)
	assert input.just_pressed(.input1)
}

fn test_any_just_pressed() {
	mut input := ButtonInput[DummyInput]{}
	assert !input.any_just_pressed([DummyInput.input1])
	assert !input.any_just_pressed([DummyInput.input2])
	assert !input.any_just_pressed([DummyInput.input1, .input2])
	input.press(.input1)
	assert input.any_just_pressed([DummyInput.input1])
	assert !input.any_just_pressed([DummyInput.input2])
	assert input.any_just_pressed([DummyInput.input1, .input2])
}

fn test_clear_just_pressed() {
	mut input := ButtonInput[DummyInput]{}
	input.press(.input1)
	assert input.just_pressed(.input1)
	input.clear_just_pressed(.input1)
	assert !input.just_pressed(.input1)
}

fn test_just_released() {
	mut input := ButtonInput[DummyInput]{}
	input.press(.input1)
	assert !input.just_released(.input1)
	input.release(.input1)
	assert input.just_released(.input1)
}

fn test_any_just_released() {
	mut input := ButtonInput[DummyInput]{}
	input.press(.input1)
	assert !input.any_just_released([DummyInput.input1])
	assert !input.any_just_released([DummyInput.input2])
	assert !input.any_just_released([DummyInput.input1, .input2])
	input.release(.input1)
	assert input.any_just_released([DummyInput.input1])
	assert !input.any_just_released([DummyInput.input2])
	assert input.any_just_released([DummyInput.input1, .input2])
}

fn test_clear_just_released() {
	mut input := ButtonInput[DummyInput]{}
	input.press(.input1)
	input.release(.input1)
	assert input.just_released(.input1)
	input.clear_just_released(.input1)
	assert !input.just_released(.input1)
}

fn test_reset() {
	mut input := ButtonInput[DummyInput]{}
	input.press(.input1)
	assert input.pressed(.input1)
	assert input.just_pressed(.input1)
	assert !input.just_released(.input1)
	input.reset(.input1)
	assert !input.pressed(.input1)
	assert !input.just_pressed(.input1)
	assert !input.just_released(.input1)
	input.press(.input1)
	input.release(.input1)
	assert !input.pressed(.input1)
	assert input.just_pressed(.input1)
	assert input.just_released(.input1)
	input.reset(.input1)
	assert !input.pressed(.input1)
	assert !input.just_pressed(.input1)
	assert !input.just_released(.input1)
}

fn test_reset_all() {
	mut input := ButtonInput[DummyInput]{}
	input.press(.input1)
	input.press(.input2)
	input.release(.input2)
	assert input.pressed.contains(.input1)
	assert input.just_pressed.contains(.input1)
	assert input.just_released.contains(.input2)
	input.reset_all()
	assert input.pressed.len == 0
	assert input.just_pressed.len == 0
	assert input.just_released.len == 0
}

fn test_clear() {
	mut input := ButtonInput[DummyInput]{}
	input.press(.input1)
	assert input.pressed(.input1)
	assert input.just_pressed(.input1)
	assert !input.just_released(.input1)
	input.clear()
	assert input.pressed(.input1)
	assert !input.just_pressed(.input1)
	assert !input.just_released(.input1)
	input.press(.input1)
	input.release(.input1)
	assert !input.pressed(.input1)
	assert !input.just_pressed(.input1)
	assert input.just_released(.input1)
	input.clear()
	assert !input.pressed(.input1)
	assert !input.just_pressed(.input1)
	assert !input.just_released(.input1)
}

fn test_get_pressed() {
	mut input := ButtonInput[DummyInput]{}
	input.press(.input1)
	input.press(.input2)
	pressed := input.get_pressed()
	assert pressed.len == 2
	for p in pressed {
		assert input.pressed.contains(p)
	}
}

fn test_get_just_pressed() {
	mut input := ButtonInput[DummyInput]{}
	input.press(.input1)
	input.press(.input2)
	jp := input.get_just_pressed()
	assert jp.len == 2
	for p in jp {
		assert input.just_pressed.contains(p)
	}
}

fn test_get_just_released() {
	mut input := ButtonInput[DummyInput]{}
	input.press(.input1)
	input.press(.input2)
	input.release(.input1)
	input.release(.input2)
	jr := input.get_just_released()
	assert jr.len == 2
	for p in jr {
		assert input.just_released.contains(p)
	}
}

fn test_general_input_handling() {
	mut input := ButtonInput[DummyInput]{}
	input.press(.input1)
	input.press(.input2)
	assert input.just_pressed(.input1)
	assert input.just_pressed(.input2)
	assert input.pressed(.input1)
	assert input.pressed(.input2)
	input.clear()
	assert !input.just_pressed(.input1)
	assert !input.just_pressed(.input2)
	assert input.pressed(.input1)
	assert input.pressed(.input2)
	input.release(.input1)
	input.release(.input2)
	assert input.just_released(.input1)
	assert input.just_released(.input2)
	assert !input.pressed(.input1)
	assert !input.pressed(.input2)
	input.clear()
	assert !input.just_released(.input1)
	assert !input.just_released(.input2)
	mut input2 := ButtonInput[DummyInput]{}
	input2.press(.input1)
	input2.release(.input2)
	input2.reset(.input1)
	input2.reset(.input2)
	assert !input2.just_pressed(.input1)
	assert !input2.pressed(.input1)
	assert !input2.just_released(.input2)
}

// Logical keys with text compare by value.
fn test_key_button_input() {
	mut input := ButtonInput[Key]{}
	input.press(Key.character('?'))
	assert input.pressed(Key.character('?'))
	assert !input.pressed(Key.character('/'))
	input.press(Key.named(.enter))
	input.release(Key.character('?'))
	assert input.just_released(Key.character('?'))
	assert input.pressed(Key.named(.enter))
}
