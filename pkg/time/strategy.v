module time

import time
import volery.pkg.platform

// TimeUpdateStrategy chooses how the real clock advances each frame
// (lib.rs:113). The zero value of the sum type's first variant,
// `TimeUpdateStrategy(Automatic{})`, is Bevy's default.
pub type TimeUpdateStrategy = Automatic | FixedTimesteps | ManualDuration | ManualInstant

// Automatic reads the monotonic clock, or the instant the render world
// sent, if any.
pub struct Automatic {}

// ManualInstant sets the real clock to `instant` each frame; time only moves
// if the instant does.
pub struct ManualInstant {
pub:
	instant platform.Instant
}

// ManualDuration advances the real clock by `duration` each frame.
pub struct ManualDuration {
pub:
	duration time.Duration
}

// FixedTimesteps advances the real clock by `n` fixed timesteps each frame,
// so each frame runs the fixed loop exactly `n` times.
pub struct FixedTimesteps {
pub:
	n u32
}

// update_time is the update logic of Bevy's `time_system` (lib.rs:152-193)
// without the ECS: it advances `real` per `strategy` (using `sent_time`,
// the instant received from the render world, when there is one), then
// `virt` from the real delta, and publishes the result to `current`.
pub fn update_time(mut current Time[Empty], mut real Time[Real], mut virt Time[Virtual], fixed Time[Fixed], strategy TimeUpdateStrategy, sent_time ?platform.Instant) {
	match strategy {
		Automatic {
			real.update_with_instant(sent_time or { platform.instant_now() })
		}
		ManualInstant {
			real.update_with_instant(strategy.instant)
		}
		ManualDuration {
			real.update_with_duration(strategy.duration)
		}
		FixedTimesteps {
			real.update_with_duration(fixed.timestep() * strategy.n)
		}
	}
	update_virtual_time(mut current, mut virt, real)
}

// run_fixed_steps is the clock side of Bevy's `run_fixed_main_schedule`
// (fixed.rs:243-258): it accumulates the virtual delta into `fixed`, then
// calls `step` once per whole timestep with `current` set to fixed time,
// and finally restores `current` to virtual time. There is no iteration
// cap: catch-up is bounded by the virtual clock's `max_delta`.
pub fn run_fixed_steps(mut current Time[Empty], mut fixed Time[Fixed], virt Time[Virtual], step fn (Time[Empty])) {
	fixed.accumulate_overstep(virt.delta())
	for fixed.expend() {
		current = fixed.as_generic()
		step(current)
	}
	current = virt.as_generic()
}
