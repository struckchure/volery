module diagnostic

import time
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.time as vtime

// Paths of the frame-time diagnostics (Bevy's
// `FrameTimeDiagnosticsPlugin::{FPS, FRAME_TIME, FRAME_COUNT}`).
pub const fps = DiagnosticPath{'fps'}
pub const frame_time = DiagnosticPath{'frame_time'}
pub const frame_count = DiagnosticPath{'frame_count'}

// entity_count is the path of the entity-count diagnostic (Bevy's
// `EntityCountDiagnosticsPlugin::ENTITY_COUNT`).
pub const entity_count = DiagnosticPath{'entity_count'}

// FrameTimeDiagnosticsPlugin measures FPS, frame time (ms) and the frame
// count (Bevy's plugin of the same name). Its smoothing factor defaults to
// 2 / (history + 1) seconds, as `FrameTimeDiagnosticsPlugin::new` sets it.
pub struct FrameTimeDiagnosticsPlugin {
pub:
	max_history_length int = default_max_history_length
	smoothing_factor   f64 = 2.0 / f64(default_max_history_length + 1)
}

// FrameTimeDiagnosticsPlugin.new returns the plugin with `n` values of
// history and Bevy's matching smoothing factor.
pub fn FrameTimeDiagnosticsPlugin.new(n int) FrameTimeDiagnosticsPlugin {
	return FrameTimeDiagnosticsPlugin{
		max_history_length: n
		smoothing_factor:   2.0 / f64(n + 1)
	}
}

// build registers the diagnostics and the measuring system.
pub fn (p FrameTimeDiagnosticsPlugin) build(mut a app.App) {
	register_diagnostic(mut a, Diagnostic.new(frame_time).with_suffix('ms').with_max_history_length(p.max_history_length).with_smoothing_factor(p.smoothing_factor))
	register_diagnostic(mut a, Diagnostic.new(fps).with_max_history_length(p.max_history_length).with_smoothing_factor(p.smoothing_factor))
	// An average frame count would be meaningless: no history, no smoothing.
	register_diagnostic(mut a, Diagnostic.new(frame_count).with_smoothing_factor(0).with_max_history_length(0))
	a.add_systems(app.update, ecs.system(FrameTimeDiagnosticsSystem{}))
}

struct FrameTimeDiagnosticsSystem {
mut:
	diagnostics Diagnostics
	time        ecs.Res[vtime.Time[vtime.Real]]
	count       ecs.Res[app.FrameCount] @[optional]
}

fn (mut s FrameTimeDiagnosticsSystem) run() ! {
	if c := s.count.opt() {
		s.diagnostics.add_measurement(frame_count, f64(c.count))
	}
	delta := s.time.get().delta_secs_f64()
	if delta == 0 {
		return
	}
	s.diagnostics.add_measurement(frame_time, delta * 1000.0)
	s.diagnostics.add_measurement(fps, 1.0 / delta)
}

// EntityCountDiagnosticsPlugin measures the number of entities (Bevy's
// plugin of the same name).
pub struct EntityCountDiagnosticsPlugin {
pub:
	max_history_length int = default_max_history_length
}

// build registers the diagnostic and its system.
pub fn (p EntityCountDiagnosticsPlugin) build(mut a app.App) {
	register_diagnostic(mut a, Diagnostic.new(entity_count).with_max_history_length(p.max_history_length))
	a.add_systems(app.update, ecs.system(EntityCountSystem{}))
}

struct AnyEntity {
	e ecs.Entity
}

struct EntityCountSystem {
mut:
	q           ecs.Query[AnyEntity]
	diagnostics Diagnostics
}

fn (mut s EntityCountSystem) run() ! {
	s.diagnostics.add_measurement(entity_count, f64(s.q.count()))
}

// LogDiagnosticsState is the logging plugin's timer and filter (Bevy's
// resource of the same name). With a filter, only the listed paths are
// logged.
pub struct LogDiagnosticsState {
mut:
	timer  vtime.Timer
	filter ?[]DiagnosticPath
}

// set_timer_duration changes the logging interval and restarts it.
pub fn (mut s LogDiagnosticsState) set_timer_duration(d time.Duration) {
	s.timer.set_duration(d)
	s.timer.set_elapsed(0)
}

// add_filter adds `path` to the filter, turning filtering on; false when it
// was already there.
pub fn (mut s LogDiagnosticsState) add_filter(path DiagnosticPath) bool {
	mut f := s.filter or { []DiagnosticPath{} }
	if path in f {
		return false
	}
	f << path
	s.filter = f
	return true
}

// extend_filter adds `paths` to the filter, turning filtering on.
pub fn (mut s LogDiagnosticsState) extend_filter(paths []DiagnosticPath) {
	if s.filter == none {
		s.filter = []DiagnosticPath{}
	}
	for p in paths {
		s.add_filter(p)
	}
}

// remove_filter removes `path` from the filter; false when it was not
// there or filtering is off.
pub fn (mut s LogDiagnosticsState) remove_filter(path DiagnosticPath) bool {
	mut f := s.filter or { return false }
	i := f.index(path)
	if i < 0 {
		return false
	}
	f.delete(i)
	s.filter = f
	return true
}

// clear_filter empties the filter, if filtering is on.
pub fn (mut s LogDiagnosticsState) clear_filter() {
	if s.filter != none {
		s.filter = []DiagnosticPath{}
	}
}

// enable_filtering turns filtering on with an empty filter.
pub fn (mut s LogDiagnosticsState) enable_filtering() {
	s.filter = []DiagnosticPath{}
}

// disable_filtering logs every diagnostic again.
pub fn (mut s LogDiagnosticsState) disable_filtering() {
	s.filter = none
}

// LogDiagnosticsPlugin logs the diagnostics every `wait_duration` of real
// time (Bevy's plugin of the same name). `debug` logs each diagnostic's
// whole state at debug level instead.
pub struct LogDiagnosticsPlugin {
pub:
	debug         bool
	wait_duration time.Duration = time.second
	filter        ?[]DiagnosticPath
}

// LogDiagnosticsPlugin.filtered logs only `filter`'s paths.
pub fn LogDiagnosticsPlugin.filtered(filter []DiagnosticPath) LogDiagnosticsPlugin {
	return LogDiagnosticsPlugin{
		filter: filter
	}
}

// build inserts the state and the logging system.
pub fn (p LogDiagnosticsPlugin) build(mut a app.App) {
	ensure_store(mut a)
	a.insert_resource(LogDiagnosticsState{
		timer:  vtime.new_timer(p.wait_duration, .repeating)
		filter: p.filter
	})
	a.add_systems(app.post_update, ecs.system(LogDiagnosticsSystem{
		debug: p.debug
	}))
}

struct LogDiagnosticsSystem {
	debug bool
mut:
	state ecs.ResMut[LogDiagnosticsState]
	store ecs.Res[DiagnosticsStore]
	time  ecs.Res[vtime.Time[vtime.Real]]
}

fn (mut s LogDiagnosticsSystem) run() ! {
	mut st := s.state.get_mut()
	st.timer.tick(s.time.get().delta())
	if !st.timer.just_finished() {
		return
	}
	shown := shown_diagnostics(st, s.store.get())
	if s.debug {
		for d in shown {
			logger.debug('${*d}\n')
		}
		return
	}
	mut width := 0
	for d in shown {
		if d.path.path.len > width {
			width = d.path.path.len
		}
	}
	for d in shown {
		if line := diagnostic_line(width, d) {
			logger.info(line)
		}
	}
}

// shown_diagnostics returns the enabled diagnostics the filter lets
// through: the filter's order when filtering, else registration order.
fn shown_diagnostics(st &LogDiagnosticsState, store &DiagnosticsStore) []&Diagnostic {
	mut out := []&Diagnostic{}
	if f := st.filter {
		for p in f {
			if d := store.get(p) {
				if d.is_enabled {
					out << d
				}
			}
		}
	} else {
		for d in store.iter() {
			if d.is_enabled {
				out << d
			}
		}
	}
	return out
}

// diagnostic_line formats one diagnostic as Bevy does:
// `{path:<w}: {value:>11.6}{suffix:2} (avg {average:.6}{suffix})`, or
// `{path:<w}: {value:.6}{suffix}` without history.
fn diagnostic_line(width int, d &Diagnostic) ?string {
	value := d.smoothed()?
	pad := if width > d.path.path.len { ' '.repeat(width - d.path.path.len) } else { '' }
	if d.max_history_length > 1 {
		avg := d.average()?
		suffix := if d.suffix.len < 2 { d.suffix + ' '.repeat(2 - d.suffix.len) } else { d.suffix }
		return '${d.path.path}${pad}: ${value:11.6f}${suffix} (avg ${avg:.6f}${d.suffix})'
	}
	return '${d.path.path}${pad}: ${value:.6f}${d.suffix}'
}
