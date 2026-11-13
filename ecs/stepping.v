module ecs

// System stepping (Bevy's `schedule/stepping.rs`): with a `Stepping`
// resource enabled, the systems of the schedules added to it run one at a
// time (`step_frame`) or up to the next breakpoint (`continue_frame`),
// except `always_run` ones; `never_run` systems never run while stepping is
// enabled. The cursor moves across the stepped schedules in the order they
// were added.

enum StepAction {
	run_all
	wait
	step
	continue_
}

// SystemBehavior is a system's stepping behaviour.
pub enum SystemBehavior {
	continue_
	always_run
	never_run
	break_
}

// Stepping controls stepping (Bevy's resource of the same name).
pub struct Stepping {
mut:
	schedules       []string
	enabled         bool
	action          StepAction = .run_all
	pending         ?StepAction
	behaviors       map[string]SystemBehavior
	cursor_schedule int
	cursor_system   int
}

// Stepping.new returns disabled stepping with no schedules.
pub fn Stepping.new() Stepping {
	return Stepping{}
}

// add_schedule adds a schedule to step through.
pub fn (mut s Stepping) add_schedule(label ScheduleLabel) &Stepping {
	if label.name !in s.schedules {
		s.schedules << label.name
	}
	return unsafe { s }
}

// remove_schedule stops stepping a schedule.
pub fn (mut s Stepping) remove_schedule(label ScheduleLabel) &Stepping {
	s.schedules = s.schedules.filter(it != label.name)
	return unsafe { s }
}

// enable turns stepping on from the next frame; systems wait for a step.
pub fn (mut s Stepping) enable() &Stepping {
	s.enabled = true
	s.pending = StepAction.wait
	return unsafe { s }
}

// disable turns stepping off from the next frame.
pub fn (mut s Stepping) disable() &Stepping {
	s.enabled = false
	s.pending = StepAction.run_all
	return unsafe { s }
}

// is_enabled reports whether stepping is on.
pub fn (s &Stepping) is_enabled() bool {
	return s.enabled
}

// step_frame runs the next system in the next frame.
pub fn (mut s Stepping) step_frame() &Stepping {
	s.pending = StepAction.step
	return unsafe { s }
}

// continue_frame runs the rest of the frame, up to the next breakpoint,
// in the next frame.
pub fn (mut s Stepping) continue_frame() &Stepping {
	s.pending = StepAction.continue_
	return unsafe { s }
}

fn stepping_key[S](label ScheduleLabel) string {
	return '${label.name}/${S.name}'
}

// always_run makes system `S` of `label` run every frame while stepping.
pub fn (mut s Stepping) always_run[S](label ScheduleLabel) &Stepping {
	s.behaviors[stepping_key[S](label)] = .always_run
	return unsafe { s }
}

// never_run makes system `S` of `label` never run while stepping.
pub fn (mut s Stepping) never_run[S](label ScheduleLabel) &Stepping {
	s.behaviors[stepping_key[S](label)] = .never_run
	return unsafe { s }
}

// set_breakpoint stops `continue_frame` before system `S` of `label`.
pub fn (mut s Stepping) set_breakpoint[S](label ScheduleLabel) &Stepping {
	s.behaviors[stepping_key[S](label)] = .break_
	return unsafe { s }
}

// clear_breakpoint removes a breakpoint.
pub fn (mut s Stepping) clear_breakpoint[S](label ScheduleLabel) &Stepping {
	key := stepping_key[S](label)
	if s.behaviors[key] or { SystemBehavior.continue_ } == .break_ {
		s.behaviors.delete(key)
	}
	return unsafe { s }
}

// clear_system removes every behaviour of system `S` of `label`.
pub fn (mut s Stepping) clear_system[S](label ScheduleLabel) &Stepping {
	s.behaviors.delete(stepping_key[S](label))
	return unsafe { s }
}

// cursor returns the schedule and system index the next step runs.
pub fn (s &Stepping) cursor() (string, int) {
	if s.schedules.len == 0 {
		return '', 0
	}
	return s.schedules[s.cursor_schedule], s.cursor_system
}

// begin_frame applies the action requested since the last frame (Bevy's
// `Stepping::begin_frame`, run at the start of `Main`).
pub fn (mut s Stepping) begin_frame() {
	if p := s.pending {
		s.action = p
		s.pending = none
	} else if s.enabled {
		s.action = .wait
	} else {
		s.action = .run_all
	}
}

// skipped returns, for the systems of a schedule in run order, which ones
// stepping skips this frame; none when stepping does not apply.
fn (mut s Stepping) skipped(label ScheduleLabel, names []string, sync_points []bool) ?[]bool {
	if !s.enabled || s.action == .run_all {
		return none
	}
	si := s.schedules.index(label.name)
	if si < 0 {
		return none
	}
	mut skip := []bool{len: names.len, init: true}
	for i, n in names {
		if sync_points[i] {
			skip[i] = false
			continue
		}
		b := s.behaviors['${label.name}/${n}'] or { SystemBehavior.continue_ }
		if b == .always_run {
			skip[i] = false
		}
	}
	match s.action {
		.step {
			if si == s.cursor_schedule {
				mut i := s.cursor_system
				for i < names.len && (sync_points[i]
					|| (s.behaviors['${label.name}/${names[i]}'] or { SystemBehavior.continue_ }) in [
						.always_run,
						.never_run,
					]) {
					i++
				}
				if i < names.len {
					skip[i] = false
					s.advance(i + 1, names.len)
				} else {
					s.advance(names.len, names.len)
				}
				s.action = .wait
			}
		}
		.continue_ {
			if si < s.cursor_schedule {
				return skip
			}
			start := if si == s.cursor_schedule { s.cursor_system } else { 0 }
			for i in start .. names.len {
				b := s.behaviors['${label.name}/${names[i]}'] or { SystemBehavior.continue_ }
				if b == .break_ && i != start {
					s.cursor_schedule = si
					s.cursor_system = i
					s.action = .wait
					return skip
				}
				if b != .never_run {
					skip[i] = false
				}
			}
			s.advance(names.len, names.len)
			if s.cursor_schedule == 0 && s.cursor_system == 0 {
				s.action = .wait
			}
		}
		else {}
	}
	return skip
}

fn (mut s Stepping) advance(next int, len int) {
	if next < len {
		s.cursor_system = next
		return
	}
	s.cursor_system = 0
	s.cursor_schedule++
	if s.cursor_schedule >= s.schedules.len {
		s.cursor_schedule = 0
	}
}

// stepping_skips asks the world's `Stepping` (if any) which systems of `s`
// to skip this run.
fn (mut s Schedule) stepping_skips(mut w World) ?[]bool {
	if w.stepping_state == unsafe { nil } {
		return none
	}
	names := s.executable.map(it.meta.name)
	sync := s.executable.map(is_apply_deferred(it))
	mut sp := w.stepping_state
	return sp.skipped(s.label, names, sync)
}

// stepping_begin_frame runs `Stepping.begin_frame` when the world has a
// `Stepping` resource (Bevy runs it in `Main` before `run_main`).
pub fn stepping_begin_frame(mut w World) {
	if w.stepping_state != unsafe { nil } {
		mut sp := w.stepping_state
		sp.begin_frame()
	}
}

// set_stepping installs stepping on the world (Bevy inserts a `Stepping`
// resource). Volery keeps it in a world field: looking the resource up by
// type from schedules mixed up type ids on the pinned V.
pub fn (mut w World) set_stepping(s Stepping) {
	w.stepping_state = &Stepping{
		...s
	}
}

// remove_stepping removes stepping from the world.
pub fn (mut w World) remove_stepping() {
	w.stepping_state = unsafe { nil }
}

// stepping returns the world's stepping for changes; it panics when
// `set_stepping` was not called.
pub fn (mut w World) stepping() &Stepping {
	if w.stepping_state == unsafe { nil } {
		panic('ecs: no stepping; call World.set_stepping first')
	}
	return w.stepping_state
}
