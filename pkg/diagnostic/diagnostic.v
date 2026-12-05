// Module diagnostic is Bevy's `bevy_diagnostic`: measurements kept with a
// history (`DiagnosticsStore`), the `Diagnostics` system param, the
// frame-time, entity-count and system-information diagnostics, and a plugin
// that logs them. `FrameCount` stays in `volery.app` (V has no re-exports,
// and moving it would break the import path users already have).
module diagnostic

import math
import time
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.log as vlog

const logger = vlog.target('volery.diagnostic')

// default_max_history_length is the history kept by a new diagnostic
// (Bevy's `DEFAULT_MAX_HISTORY_LENGTH`).
pub const default_max_history_length = 120

// DiagnosticPath names a diagnostic: components separated by `/`, none of
// them empty, no leading or trailing `/` (Bevy's `DiagnosticPath`). Paths
// compare by their text.
pub struct DiagnosticPath {
pub:
	path string
}

// DiagnosticPath.new returns a path; in debug builds it asserts Bevy's
// rules.
pub fn DiagnosticPath.new(path string) DiagnosticPath {
	$if debug {
		assert path != '', 'diagnostic path should not be empty'
		assert !path.starts_with('/'), 'diagnostic path should not start with `/`'
		assert !path.ends_with('/'), 'diagnostic path should not end with `/`'
		assert !path.contains('//'), 'diagnostic path should not contain empty components'
	}
	return DiagnosticPath{path}
}

// DiagnosticPath.from_components joins `components` with `/`.
pub fn DiagnosticPath.from_components(components []string) DiagnosticPath {
	return DiagnosticPath.new(components.join('/'))
}

// as_str returns the full path.
pub fn (p DiagnosticPath) as_str() string {
	return p.path
}

// components returns the path's components.
pub fn (p DiagnosticPath) components() []string {
	return p.path.split('/')
}

// str returns the full path.
pub fn (p DiagnosticPath) str() string {
	return p.path
}

// Instant is a point on the monotonic clock in nanoseconds (Bevy's
// `Instant`).
pub type Instant = i64

// now returns the current instant.
pub fn now() Instant {
	return Instant(i64(time.sys_mono_now()))
}

// DiagnosticMeasurement is one measured value and when it was taken.
pub struct DiagnosticMeasurement {
pub:
	time  Instant
	value f64
}

// Diagnostic is a measured value with its recent history (Bevy's
// `Diagnostic`). Build one with `Diagnostic.new` and the `with_*` methods.
pub struct Diagnostic {
pub:
	path DiagnosticPath
pub mut:
	// suffix is printed after values, usually a unit.
	suffix string
	// is_enabled: disabled diagnostics are neither measured nor logged.
	is_enabled bool = true
mut:
	history              []DiagnosticMeasurement
	sum                  f64
	ema                  f64
	ema_smoothing_factor f64 = 2.0 / 21.0
	max_history_length   int = default_max_history_length
}

// Diagnostic.new returns an enabled diagnostic for `path` with Bevy's
// defaults: 120 values of history, smoothing factor 2/21 s.
pub fn Diagnostic.new(path DiagnosticPath) Diagnostic {
	return Diagnostic{
		path: path
	}
}

// with_max_history_length sets how many measurements are kept.
pub fn (d Diagnostic) with_max_history_length(n int) Diagnostic {
	return Diagnostic{
		...d
		max_history_length: n
	}
}

// with_suffix sets the suffix printed after values.
pub fn (d Diagnostic) with_suffix(suffix string) Diagnostic {
	return Diagnostic{
		...d
		suffix: suffix
	}
}

// with_smoothing_factor sets the smoothing of `smoothed`, in seconds: a
// measurement arriving `factor` seconds or more after the previous one
// replaces the average, closer ones move it by `Δt / factor`; 0 disables
// smoothing.
pub fn (d Diagnostic) with_smoothing_factor(factor f64) Diagnostic {
	return Diagnostic{
		...d
		ema_smoothing_factor: factor
	}
}

// add_measurement records a measurement, with Bevy's rules: NaN values do
// not move the moving average, non-finite values are not summed (an
// infinite value is still subtracted when it leaves the history, a quirk of
// Bevy's kept here), and a history of at most one keeps only the latest
// value.
pub fn (mut d Diagnostic) add_measurement(m DiagnosticMeasurement) {
	if math.is_nan(m.value) {
		// The moving average skips NaN.
	} else if d.history.len > 0 {
		previous := d.history.last()
		delta := f64(m.time - previous.time) / f64(time.second)
		mut alpha := if d.ema_smoothing_factor == 0 {
			1.0
		} else {
			delta / d.ema_smoothing_factor
		}
		if alpha < 0 || math.is_nan(alpha) {
			alpha = 0
		} else if alpha > 1 {
			alpha = 1
		}
		d.ema += alpha * (m.value - d.ema)
	} else {
		d.ema = m.value
	}
	if d.max_history_length > 1 {
		if d.history.len >= d.max_history_length {
			removed := d.history[0]
			d.history.delete(0)
			if !math.is_nan(removed.value) {
				d.sum -= removed.value
			}
		}
		if is_finite(m.value) {
			d.sum += m.value
		}
	} else {
		d.history.clear()
		d.sum = if math.is_nan(m.value) { 0.0 } else { m.value }
	}
	d.history << m
}

fn is_finite(v f64) bool {
	return !math.is_nan(v) && !math.is_inf(v, 0)
}

// measurement returns the latest measurement.
pub fn (d &Diagnostic) measurement() ?DiagnosticMeasurement {
	if d.history.len == 0 {
		return none
	}
	return d.history.last()
}

// value returns the latest value.
pub fn (d &Diagnostic) value() ?f64 {
	m := d.measurement()?
	return m.value
}

// average returns the mean of the history (the sum is kept, so this is
// cheap).
pub fn (d &Diagnostic) average() ?f64 {
	if d.history.len == 0 {
		return none
	}
	return d.sum / f64(d.history.len)
}

// smoothed returns the exponential moving average.
pub fn (d &Diagnostic) smoothed() ?f64 {
	if d.history.len == 0 {
		return none
	}
	return d.ema
}

// history_len returns the number of measurements kept.
pub fn (d &Diagnostic) history_len() int {
	return d.history.len
}

// duration returns the time between the oldest and the newest
// measurement; none with fewer than two.
pub fn (d &Diagnostic) duration() ?time.Duration {
	if d.history.len < 2 {
		return none
	}
	return time.Duration(d.history.last().time - d.history[0].time)
}

// get_max_history_length returns the history limit.
pub fn (d &Diagnostic) get_max_history_length() int {
	return d.max_history_length
}

// values returns the kept values, oldest first.
pub fn (d &Diagnostic) values() []f64 {
	return d.history.map(it.value)
}

// measurements returns the kept measurements, oldest first.
pub fn (d &Diagnostic) measurements() []DiagnosticMeasurement {
	return d.history.clone()
}

// clear_history forgets every measurement and the averages.
pub fn (mut d Diagnostic) clear_history() {
	d.history.clear()
	d.sum = 0
	d.ema = 0
}

// DiagnosticsStore holds every diagnostic by path (Bevy's resource). It
// iterates in registration order (Bevy's map is unordered).
pub struct DiagnosticsStore {
mut:
	diagnostics map[string]Diagnostic
	order       []string
}

// add adds or replaces a diagnostic (prefer `register_diagnostic`).
pub fn (mut s DiagnosticsStore) add(d Diagnostic) {
	if d.path.path !in s.diagnostics {
		s.order << d.path.path
	}
	s.diagnostics[d.path.path] = d
}

// get returns the diagnostic at `path`.
pub fn (s &DiagnosticsStore) get(path DiagnosticPath) ?&Diagnostic {
	if path.path in s.diagnostics {
		return unsafe { &s.diagnostics[path.path] }
	}
	return none
}

// get_mut returns the diagnostic at `path` for changing.
pub fn (mut s DiagnosticsStore) get_mut(path DiagnosticPath) ?&Diagnostic {
	if path.path in s.diagnostics {
		return unsafe { &s.diagnostics[path.path] }
	}
	return none
}

// get_measurement returns the latest measurement of an enabled diagnostic.
pub fn (s &DiagnosticsStore) get_measurement(path DiagnosticPath) ?DiagnosticMeasurement {
	d := s.get(path)?
	if !d.is_enabled {
		return none
	}
	return d.measurement()
}

// iter returns every diagnostic, in registration order.
pub fn (s &DiagnosticsStore) iter() []&Diagnostic {
	mut out := []&Diagnostic{cap: s.order.len}
	for p in s.order {
		out << unsafe { &s.diagnostics[p] }
	}
	return out
}

// iter_mut returns every diagnostic for changing, in registration order.
pub fn (mut s DiagnosticsStore) iter_mut() []&Diagnostic {
	mut out := []&Diagnostic{cap: s.order.len}
	for p in s.order {
		out << unsafe { &s.diagnostics[p] }
	}
	return out
}

// len returns the number of diagnostics.
pub fn (s &DiagnosticsStore) len() int {
	return s.order.len
}

// DiagnosticsBuffer holds a system's measurements until its commands apply
// (Bevy's `DiagnosticsBuffer`); the last measurement per path wins.
pub struct DiagnosticsBuffer {
mut:
	measurements map[string]DiagnosticMeasurement
	order        []string
}

// apply moves the buffered measurements into the store; without a store
// they are dropped.
pub fn (mut b DiagnosticsBuffer) apply(mut w ecs.World) {
	defer {
		b.measurements.clear()
		b.order.clear()
	}
	if !w.contains_resource[DiagnosticsStore]() {
		return
	}
	mut res := w.resource_mut[DiagnosticsStore]()
	mut store := res.get_mut()
	for p in b.order {
		m := b.measurements[p] or { continue }
		if mut d := store.get_mut(DiagnosticPath{p}) {
			d.add_measurement(m)
		}
	}
}

// Diagnostics records measurements from a system (Bevy's `Diagnostics`
// param). Use it as a field of a system struct:
//
//	struct MySystem {
//	mut:
//		diagnostics diagnostic.Diagnostics
//	}
//
// Measurements reach the store when the system's commands apply.
pub struct Diagnostics {
mut:
	store ecs.Res[DiagnosticsStore]
	queue ecs.Deferred[DiagnosticsBuffer]
}

// is_enabled reports whether `path` is registered and enabled, so a costly
// value can be skipped (Bevy passes a closure instead).
pub fn (d &Diagnostics) is_enabled(path DiagnosticPath) bool {
	st := d.store.get()
	diag := st.get(path) or { return false }
	return diag.is_enabled
}

// add_measurement records `value` for `path` now, if the diagnostic is
// registered and enabled. The last value per path in one run wins.
pub fn (mut d Diagnostics) add_measurement(path DiagnosticPath, value f64) {
	if !d.is_enabled(path) {
		return
	}
	mut buf := d.queue.get_mut()
	if path.path !in buf.measurements {
		buf.order << path.path
	}
	buf.measurements[path.path] = DiagnosticMeasurement{now(), value}
}

// add_measurement_with records the value `f` returns, calling it only when
// the diagnostic is enabled (Bevy's closure form).
pub fn (mut d Diagnostics) add_measurement_with(path DiagnosticPath, f fn () f64) {
	if d.is_enabled(path) {
		d.add_measurement(path, f())
	}
}

// register_diagnostic adds `d` to the app's store, creating the store
// (Bevy's `App::register_diagnostic`; a function because V cannot add
// methods to `App` from another module).
pub fn register_diagnostic(mut a app.App, d Diagnostic) {
	ensure_store(mut a)
	mut w := a.world()
	mut res := w.resource_mut[DiagnosticsStore]()
	mut store := res.get_mut()
	store.add(d)
}

fn ensure_store(mut a app.App) {
	if !a.world().contains_resource[DiagnosticsStore]() {
		a.init_resource[DiagnosticsStore]()
	}
}

// DiagnosticsPlugin adds the store and, unless built with
// `-d volery_no_sysinfo_plugin`, `SystemInfo` (Bevy's `DiagnosticsPlugin`,
// in `DefaultPlugins`).
pub struct DiagnosticsPlugin {}

// build adds the store and the system description.
pub fn (p DiagnosticsPlugin) build(mut a app.App) {
	ensure_store(mut a)
	init_system_info(mut a)
}
