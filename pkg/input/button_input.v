module input

// ButtonInput is the state of a set of buttons (Bevy's `ButtonInput<T>`):
// which are pressed, and which were pressed or released since the last
// `clear` (once a frame, by the input systems in `PreUpdate`). `T` is
// `KeyCode`, `Key`, `MouseButton` or any type with `==`.
//
// The sets are small arrays: a frame rarely holds more than a handful of
// buttons, and a linear scan over them beats hashing. Bevy keeps hash sets.
pub struct ButtonInput[T] {
mut:
	pressed       []T
	just_pressed  []T
	just_released []T
}

fn index_of[T](items []T, x T) int {
	for i, it in items {
		if it == x {
			return i
		}
	}
	return -1
}

fn insert[T](mut items []T, x T) bool {
	if index_of(items, x) >= 0 {
		return false
	}
	items << x
	return true
}

fn remove[T](mut items []T, x T) bool {
	i := index_of(items, x)
	if i < 0 {
		return false
	}
	items.delete(i)
	return true
}

// press registers a press of `x`; it is just pressed if it was not
// pressed already.
pub fn (mut b ButtonInput[T]) press(x T) {
	if insert(mut b.pressed, x) {
		b.just_pressed << x
	}
}

// pressed reports whether `x` is held down.
pub fn (b &ButtonInput[T]) pressed(x T) bool {
	return index_of(b.pressed, x) >= 0
}

// any_pressed reports whether any of `xs` is held down.
pub fn (b &ButtonInput[T]) any_pressed(xs []T) bool {
	for x in xs {
		if b.pressed(x) {
			return true
		}
	}
	return false
}

// all_pressed reports whether every one of `xs` is held down.
pub fn (b &ButtonInput[T]) all_pressed(xs []T) bool {
	for x in xs {
		if !b.pressed(x) {
			return false
		}
	}
	return true
}

// release registers a release of `x`; it is just released if it was
// pressed.
pub fn (mut b ButtonInput[T]) release(x T) {
	if remove(mut b.pressed, x) {
		insert(mut b.just_released, x)
	}
}

// release_all releases every pressed button.
pub fn (mut b ButtonInput[T]) release_all() {
	for x in b.pressed {
		insert(mut b.just_released, x)
	}
	b.pressed.clear()
}

// just_pressed reports whether `x` was pressed since the last `clear`.
pub fn (b &ButtonInput[T]) just_pressed(x T) bool {
	return index_of(b.just_pressed, x) >= 0
}

// any_just_pressed reports whether any of `xs` was just pressed.
pub fn (b &ButtonInput[T]) any_just_pressed(xs []T) bool {
	for x in xs {
		if b.just_pressed(x) {
			return true
		}
	}
	return false
}

// all_just_pressed reports whether every one of `xs` was just pressed.
pub fn (b &ButtonInput[T]) all_just_pressed(xs []T) bool {
	for x in xs {
		if !b.just_pressed(x) {
			return false
		}
	}
	return true
}

// clear_just_pressed forgets that `x` was just pressed; true if it was.
pub fn (mut b ButtonInput[T]) clear_just_pressed(x T) bool {
	return remove(mut b.just_pressed, x)
}

// just_released reports whether `x` was released since the last `clear`.
pub fn (b &ButtonInput[T]) just_released(x T) bool {
	return index_of(b.just_released, x) >= 0
}

// any_just_released reports whether any of `xs` was just released.
pub fn (b &ButtonInput[T]) any_just_released(xs []T) bool {
	for x in xs {
		if b.just_released(x) {
			return true
		}
	}
	return false
}

// all_just_released reports whether every one of `xs` was just released.
pub fn (b &ButtonInput[T]) all_just_released(xs []T) bool {
	for x in xs {
		if !b.just_released(x) {
			return false
		}
	}
	return true
}

// clear_just_released forgets that `x` was just released; true if it was.
pub fn (mut b ButtonInput[T]) clear_just_released(x T) bool {
	return remove(mut b.just_released, x)
}

// reset forgets every state of `x`: pressed, just pressed and just
// released.
pub fn (mut b ButtonInput[T]) reset(x T) {
	remove(mut b.pressed, x)
	remove(mut b.just_pressed, x)
	remove(mut b.just_released, x)
}

// reset_all forgets every state of every button.
pub fn (mut b ButtonInput[T]) reset_all() {
	b.pressed.clear()
	b.just_pressed.clear()
	b.just_released.clear()
}

// clear forgets what was just pressed and just released (once a frame);
// held buttons stay pressed.
pub fn (mut b ButtonInput[T]) clear() {
	b.just_pressed.clear()
	b.just_released.clear()
}

// get_pressed returns the held buttons, in press order.
pub fn (b &ButtonInput[T]) get_pressed() []T {
	return b.pressed.clone()
}

// get_just_pressed returns the buttons pressed since the last `clear`.
pub fn (b &ButtonInput[T]) get_just_pressed() []T {
	return b.just_pressed.clone()
}

// get_just_released returns the buttons released since the last `clear`.
pub fn (b &ButtonInput[T]) get_just_released() []T {
	return b.just_released.clone()
}
