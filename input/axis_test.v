module input

// Bevy's `axis.rs` tests, with a local device type (gamepads arrive in
// Phase 12).

enum DummyAxis {
	right_trigger
}

fn test_axis_set() {
	cases := [[f32(-1.5), -1.0], [f32(-1.1), -1.0], [f32(-1.0), -1.0], [f32(-0.9), -0.9],
		[f32(-0.1), -0.1], [f32(0.0), 0.0], [f32(0.1), 0.1], [f32(0.9), 0.9], [f32(1.0), 1.0],
		[f32(1.1), 1.0], [f32(1.6), 1.0]]
	for c in cases {
		mut axis := Axis[DummyAxis]{}
		axis.set(.right_trigger, c[0])
		got := axis.get(.right_trigger) or { panic('missing') }
		assert got == c[1]
	}
}

fn test_axis_remove() {
	cases := [f32(-1.0), -0.9, -0.1, 0.0, 0.1, 0.9, 1.0]
	for v in cases {
		mut axis := Axis[DummyAxis]{}
		axis.set(.right_trigger, v)
		axis.get(.right_trigger) or { panic('missing') }
		axis.remove(.right_trigger)
		if _ := axis.get(.right_trigger) {
			assert false
		}
	}
}
