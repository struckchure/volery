// Module diagnostic is Bevy's `bevy_diagnostic`: measurements kept with a
// history (`DiagnosticsStore`), the frame-time and entity-count
// diagnostics, and a plugin that logs them. `FrameCount` stays in
// `volery.app` (V has no re-exports, and moving it would break the import
// path users already have).
module diagnostic

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.log as vlog
import volery.pkg.time as vtime

const log = vlog.target('volery.diagnostic')

// Diagnostic is one measured value with its recent history (Bevy's
// `Diagnostic`).
pub struct Diagnostic {
pub:
	path               string
	suffix             string
	max_history_length int = 120
	smoothing_factor   f64 = 2.0 / 21.0
pub mut:
	history    []f64
	ema        f64
	is_enabled bool = true
}

// add_measurement records a value.
pub fn (mut d Diagnostic) add_measurement(v f64) {
	if d.history.len == 0 {
		d.ema = v
	} else {
		d.ema += d.smoothing_factor * (v - d.ema)
	}
	d.history << v
	if d.history.len > d.max_history_length {
		d.history.delete(0)
	}
}

// value returns the latest measurement.
pub fn (d &Diagnostic) value() ?f64 {
	if d.history.len == 0 {
		return none
	}
	return d.history.last()
}

// average returns the mean of the history.
pub fn (d &Diagnostic) average() ?f64 {
	if d.history.len == 0 {
		return none
	}
	mut sum := 0.0
	for v in d.history {
		sum += v
	}
	return sum / f64(d.history.len)
}

// smoothed returns the exponential moving average.
pub fn (d &Diagnostic) smoothed() ?f64 {
	if d.history.len == 0 {
		return none
	}
	return d.ema
}

// DiagnosticsStore holds every diagnostic by path (Bevy's resource).
pub struct DiagnosticsStore {
pub mut:
	diagnostics map[string]Diagnostic
	order       []string
}

// add registers a diagnostic.
pub fn (mut s DiagnosticsStore) add(d Diagnostic) {
	if d.path !in s.diagnostics {
		s.order << d.path
	}
	s.diagnostics[d.path] = d
}

// get returns a diagnostic.
pub fn (s &DiagnosticsStore) get(path string) ?Diagnostic {
	return s.diagnostics[path] or { return none }
}

// add_measurement records a value for `path`, if registered and enabled.
pub fn (mut s DiagnosticsStore) add_measurement(path string, v f64) {
	if mut d := s.diagnostics[path] {
		if d.is_enabled {
			d.add_measurement(v)
			s.diagnostics[path] = d
		}
	}
}

fn ensure_store(mut a app.App) {
	if !a.world().contains_resource[DiagnosticsStore]() {
		a.init_resource[DiagnosticsStore]()
	}
}

// register adds `d` to the store in `PreStartup` (through a system param:
// generic world calls from this module miss the resource on the pinned V).
fn register(mut a app.App, d Diagnostic) {
	ensure_store(mut a)
	a.add_systems(app.pre_startup, ecs.system(RegisterDiagnostic{
		d: d
	}))
}

struct RegisterDiagnostic {
	d Diagnostic
mut:
	store ecs.ResMut[DiagnosticsStore]
}

fn (mut s RegisterDiagnostic) run() ! {
	mut st := s.store.bypass()
	st.add(s.d)
}

// Paths of the built-in diagnostics (Bevy's constants).
pub const fps = 'fps'
pub const frame_time = 'frame_time'
pub const frame_count = 'frame_count'
pub const entity_count = 'entity_count'

// FrameTimeDiagnosticsPlugin measures FPS, frame time (ms) and frame count
// (Bevy's plugin of the same name).
pub struct FrameTimeDiagnosticsPlugin {
pub:
	max_history_length int = 120
	smoothing_factor   f64 = 2.0 / 21.0
}

// build registers the diagnostics and the measuring system.
pub fn (p FrameTimeDiagnosticsPlugin) build(mut a app.App) {
	register(mut a, Diagnostic{
		path:               frame_time
		suffix:             'ms'
		max_history_length: p.max_history_length
		smoothing_factor:   p.smoothing_factor
	})
	register(mut a, Diagnostic{
		path:               fps
		max_history_length: p.max_history_length
		smoothing_factor:   p.smoothing_factor
	})
	register(mut a, Diagnostic{
		path:               frame_count
		max_history_length: 0
		smoothing_factor:   0
	})
	a.add_systems(app.update, ecs.system(FrameTimeDiagnosticsSystem{}))
}

struct FrameTimeDiagnosticsSystem {
mut:
	store ecs.ResMut[DiagnosticsStore]
	time  ecs.Res[vtime.Time[vtime.Real]]
	count ecs.Res[app.FrameCount] @[optional]
}

fn (mut s FrameTimeDiagnosticsSystem) run() ! {
	mut st := s.store.bypass()
	if c := s.count.opt() {
		st.add_measurement(frame_count, f64(c.count))
	}
	delta := s.time.get().delta_secs_f64()
	if delta == 0 {
		return
	}
	st.add_measurement(frame_time, delta * 1000.0)
	st.add_measurement(fps, 1.0 / delta)
}

// EntityCountDiagnosticsPlugin measures the number of entities.
pub struct EntityCountDiagnosticsPlugin {}

// build registers the diagnostic and its system.
pub fn (p EntityCountDiagnosticsPlugin) build(mut a app.App) {
	register(mut a, Diagnostic{
		path: entity_count
	})
	a.add_systems(app.update, ecs.system(EntityCountSystem{}))
}

struct AnyEntity {
	e ecs.Entity
}

struct EntityCountSystem {
mut:
	q     ecs.Query[AnyEntity]
	store ecs.ResMut[DiagnosticsStore]
}

fn (mut s EntityCountSystem) run() ! {
	n := s.q.count()
	mut st := s.store.bypass()
	st.add_measurement(entity_count, f64(n))
}

// LogDiagnosticsPlugin logs every diagnostic every `wait_secs` of real time
// (Bevy's plugin of the same name).
pub struct LogDiagnosticsPlugin {
pub:
	wait_secs f32 = 1.0
	debug     bool
}

// build adds the logging system.
pub fn (p LogDiagnosticsPlugin) build(mut a app.App) {
	ensure_store(mut a)
	a.add_systems(app.post_update, ecs.system(LogDiagnosticsSystem{
		timer: vtime.timer_from_seconds(p.wait_secs, .repeating)
		debug: p.debug
	}))
}

struct LogDiagnosticsSystem {
	debug bool
mut:
	timer vtime.Timer
	store ecs.Res[DiagnosticsStore]
	time  ecs.Res[vtime.Time[vtime.Real]]
}

fn (mut s LogDiagnosticsSystem) run() ! {
	mut t := &s.timer
	t.tick(s.time.get().delta())
	if !t.just_finished() {
		return
	}
	st := s.store.get()
	mut width := 0
	for path in st.order {
		if path.len > width {
			width = path.len
		}
	}
	for path in st.order {
		d := st.diagnostics[path] or { continue }
		if !d.is_enabled {
			continue
		}
		v := d.smoothed() or { continue }
		if s.debug {
			log.debug('${d}')
			continue
		}
		pad := ' '.repeat(width - path.len)
		if avg := d.average() {
			log.info('${path}${pad}: ${v:11.6f}${d.suffix:-2} (avg ${avg:.6f}${d.suffix})')
		} else {
			log.info('${path}${pad}: ${v:11.6f}${d.suffix}')
		}
	}
}
