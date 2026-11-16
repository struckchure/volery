module input

// axis_min and axis_max bound the values `Axis.get` returns.
pub const axis_min = f32(-1.0)
pub const axis_max = f32(1.0)

// Axis holds the position of a set of analog inputs (Bevy's `Axis<T>`),
// such as gamepad sticks; positions are clamped to [-1, 1] on read.
pub struct Axis[T] {
mut:
	keys   []T
	values []f32
}

// set stores the position of `device`, returning the previous one.
pub fn (mut a Axis[T]) set(device T, value f32) ?f32 {
	i := index_of(a.keys, device)
	if i >= 0 {
		old := a.values[i]
		a.values[i] = value
		return old
	}
	a.keys << device
	a.values << value
	return none
}

// get returns the position of `device`, clamped to [-1, 1].
pub fn (a &Axis[T]) get(device T) ?f32 {
	v := a.get_unclamped(device)?
	return if v < axis_min {
		axis_min
	} else if v > axis_max {
		axis_max
	} else {
		v
	}
}

// get_unclamped returns the position of `device` as stored.
pub fn (a &Axis[T]) get_unclamped(device T) ?f32 {
	i := index_of(a.keys, device)
	if i < 0 {
		return none
	}
	return a.values[i]
}

// remove forgets `device`, returning its last position.
pub fn (mut a Axis[T]) remove(device T) ?f32 {
	i := index_of(a.keys, device)
	if i < 0 {
		return none
	}
	v := a.values[i]
	a.keys.delete(i)
	a.values.delete(i)
	return v
}

// all_axes returns the devices with a position.
pub fn (a &Axis[T]) all_axes() []T {
	return a.keys.clone()
}

// all_values returns the stored positions, in `all_axes` order.
pub fn (a &Axis[T]) all_values() []f32 {
	return a.values.clone()
}
