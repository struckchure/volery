module time

import time
import volery.pkg.platform

// Real is the context of real (wall-clock, monotonic) time: unaffected by
// pausing or speed changes (real.rs:45). Its zero value records startup
// as now, as Bevy's `Default` does.
pub struct Real {
mut:
	startup      platform.Instant = platform.instant_now()
	first_update ?platform.Instant
	last_update  ?platform.Instant
}

// new_real_time creates a real clock that started at `startup`
// (`Time::<Real>::new`).
pub fn new_real_time(startup platform.Instant) Time[Real] {
	return new_time_with(Real{
		startup: startup
	})
}

// update reads the clock and advances to now. The first update only
// records the instant: its delta is 0 (real.rs:99).
pub fn (mut t Time[Real]) update() {
	t.update_with_instant(platform.instant_now())
}

// update_with_duration advances by `duration` from the last update (or
// from startup before the first one).
pub fn (mut t Time[Real]) update_with_duration(duration time.Duration) {
	last := t.context.last_update or { t.context.startup }
	t.update_with_instant(last.add(duration))
}

// update_with_instant advances to `instant`. The first call only records
// it; an instant earlier than the last update gives delta 0.
pub fn (mut t Time[Real]) update_with_instant(instant platform.Instant) {
	last := t.context.last_update or {
		t.context.first_update = instant
		t.context.last_update = instant
		return
	}
	t.advance_by(instant.saturating_duration_since(last))
	t.context.last_update = instant
}

// startup returns when the clock started.
pub fn (t &Time[Real]) startup() platform.Instant {
	return t.context.startup
}

// first_update returns the instant of the first update, if any.
pub fn (t &Time[Real]) first_update() ?platform.Instant {
	return t.context.first_update
}

// last_update returns the instant of the last update, if any.
pub fn (t &Time[Real]) last_update() ?platform.Instant {
	return t.context.last_update
}
