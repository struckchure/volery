module platform

// Its own file: the getter is process-wide and cannot be unset.
struct TestClock {
mut:
	ns u64
}

const test_clock = &TestClock{}

fn step_clock() u64 {
	mut c := unsafe { test_clock }
	c.ns += 250
	return c.ns
}

// set_elapsed replaces the OS clock (Bevy's `Instant::set_elapsed`).
fn test_set_elapsed_drives_instant_now() {
	set_elapsed(step_clock)
	a := instant_now()
	b := instant_now()
	assert b.duration_since(a) == 250
	assert a.duration_since(b) == 0
}
