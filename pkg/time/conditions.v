module time

import time
import volery.pkg.ecs

// Run conditions on time (Bevy's `bevy_time::common_conditions`).

struct OnTimerCond {
mut:
	timer Timer
	time  ecs.Res[Time[Empty]]
}

fn (mut c OnTimerCond) run() !bool {
	c.timer.tick(c.time.get().delta())
	return c.timer.just_finished()
}

// on_timer is true once every `duration` of virtual (default) time.
pub fn on_timer(duration time.Duration) ecs.Condition {
	return ecs.condition(OnTimerCond{
		timer: new_timer(duration, .repeating)
	})
}

struct OnRealTimerCond {
mut:
	timer Timer
	time  ecs.Res[Time[Real]]
}

fn (mut c OnRealTimerCond) run() !bool {
	c.timer.tick(c.time.get().delta())
	return c.timer.just_finished()
}

// on_real_timer is `on_timer` on real time.
pub fn on_real_timer(duration time.Duration) ecs.Condition {
	return ecs.condition(OnRealTimerCond{
		timer: new_timer(duration, .repeating)
	})
}

// once_after_delay is true once, after `duration`.
pub fn once_after_delay(duration time.Duration) ecs.Condition {
	return ecs.condition(OnTimerCond{
		timer: new_timer(duration, .once)
	})
}

// once_after_real_delay is `once_after_delay` on real time.
pub fn once_after_real_delay(duration time.Duration) ecs.Condition {
	return ecs.condition(OnRealTimerCond{
		timer: new_timer(duration, .once)
	})
}

struct RepeatAfterCond {
mut:
	timer Timer
	time  ecs.Res[Time[Empty]]
}

fn (mut c RepeatAfterCond) run() !bool {
	c.timer.tick(c.time.get().delta())
	return c.timer.is_finished()
}

// repeating_after_delay is false until `duration` has passed, then true
// every frame.
pub fn repeating_after_delay(duration time.Duration) ecs.Condition {
	return ecs.condition(RepeatAfterCond{
		timer: new_timer(duration, .once)
	})
}

struct RepeatAfterRealCond {
mut:
	timer Timer
	time  ecs.Res[Time[Real]]
}

fn (mut c RepeatAfterRealCond) run() !bool {
	c.timer.tick(c.time.get().delta())
	return c.timer.is_finished()
}

// repeating_after_real_delay is `repeating_after_delay` on real time.
pub fn repeating_after_real_delay(duration time.Duration) ecs.Condition {
	return ecs.condition(RepeatAfterRealCond{
		timer: new_timer(duration, .once)
	})
}

struct PausedCond {
	virt ecs.Res[Time[Virtual]]
}

fn (mut c PausedCond) run() !bool {
	return c.virt.get().is_paused()
}

// paused is true while virtual time is paused.
pub fn paused() ecs.Condition {
	return ecs.condition(PausedCond{})
}

// DelayedCommandQueue holds commands to apply once virtual time reaches
// `submit_at` (Bevy's component of the same name).
pub struct DelayedCommandQueue {
pub mut:
	delay     time.Duration
	started   bool
	submit_at time.Duration
	queue     &ecs.CommandQueue = &ecs.CommandQueue{}
}

// delayed queues commands to run after `delay` of virtual time (Bevy's
// `commands.delayed().duration(d)`). V has no `Drop`, so the delayed
// commands are written inside `f` and submitted when it returns:
//
//	time.delayed(mut s.commands, time.second, fn (mut c ecs.Commands) {
//		c.spawn(Explosion{})
//	})
pub fn delayed(mut c ecs.Commands, delay time.Duration, f fn (mut dc ecs.Commands)) {
	mut q := &ecs.CommandQueue{}
	mut dc := ecs.Commands.new(mut q, c.world_ref())
	f(mut dc)
	// The deadline is set by `CheckDelayedCommandQueues` when it first sees
	// the queue (same frame or the next): reading `Time` from a closure in
	// this module miscompiled on the pinned V (vlib also has `time.Time`).
	c.spawn(DelayedCommandQueue{
		delay: delay
		queue: q
	})
}

// delayed_secs is `delayed` with a delay in seconds (Bevy's `secs`).
pub fn delayed_secs(mut c ecs.Commands, secs f32, f fn (mut dc ecs.Commands)) {
	delayed(mut c, time.Duration(i64(f64(secs) * 1.0e9)), f)
}

// CheckDelayedCommandQueues applies due delayed commands (Bevy's
// `check_delayed_command_queues`, in `PreUpdate`).
pub struct CheckDelayedCommandQueues {
mut:
	world ecs.WorldAccess
}

// run applies every queue whose time has come and despawns its entity.
pub fn (mut s CheckDelayedCommandQueues) run() ! {
	mut w := s.world.get_mut()
	elapsed := w.resource[Time[Empty]]().elapsed()
	mut due := []ecs.Entity{}
	mut queues := []&ecs.CommandQueue{}
	id := w.register_component[DelayedCommandQueue]()
	for e in w.entities_with_id(id) {
		p := w.get_by_id(e, id) or { continue }
		mut dq := unsafe { &DelayedCommandQueue(p) }
		if !dq.started {
			dq.started = true
			dq.submit_at = elapsed + dq.delay
		}
		if dq.submit_at <= elapsed {
			due << e
			queues << dq.queue
		}
	}
	for i, e in due {
		w.despawn(e)
		mut q := queues[i]
		q.apply(mut w)
	}
}
