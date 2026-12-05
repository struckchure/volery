module diagnostic

import math
import time
import volery.pkg.app
import volery.pkg.ecs

const second = Instant(i64(time.second))

fn meas(t i64, v f64) DiagnosticMeasurement {
	return DiagnosticMeasurement{Instant(t), v}
}

// Bevy's `test_clear_history` (diagnostic.rs).
fn test_clear_history() {
	measurement := 20.0
	mut d := Diagnostic.new(DiagnosticPath.new('test')).with_max_history_length(5)
	mut now_ := Instant(0)
	for _ in 0 .. 3 {
		for _ in 0 .. 5 {
			d.add_measurement(DiagnosticMeasurement{now_, measurement})
			now_ += second
		}
		assert math.abs(d.average()? - measurement) < 0.1
		assert math.abs(d.smoothed()? - measurement) < 0.1
		d.clear_history()
		assert d.history_len() == 0
		assert d.average() == none
	}
}

fn test_history_and_cached_average() {
	mut d := Diagnostic.new(DiagnosticPath.new('x')).with_max_history_length(2)
	d.add_measurement(meas(0, 1))
	d.add_measurement(meas(1, 2))
	d.add_measurement(meas(2, 3))
	assert d.values() == [2.0, 3.0]
	assert d.value()? == 3
	assert d.average()? == 2.5
	assert d.duration()? == time.Duration(1)
}

// The moving average is time based: alpha = clamp(Δt / factor, 0, 1).
fn test_time_based_smoothing() {
	mut d := Diagnostic.new(DiagnosticPath.new('x')).with_smoothing_factor(1.0)
	d.add_measurement(meas(0, 0))
	assert d.smoothed()? == 0
	// Half the smoothing factor later: half way.
	d.add_measurement(meas(i64(second) / 2, 10))
	assert d.smoothed()? == 5
	// Longer than the factor: the value replaces the average.
	d.add_measurement(meas(3 * i64(second), 40))
	assert d.smoothed()? == 40
	// A factor of 0 means no smoothing.
	mut raw := Diagnostic.new(DiagnosticPath.new('y')).with_smoothing_factor(0)
	raw.add_measurement(meas(0, 1))
	raw.add_measurement(meas(0, 7))
	assert raw.smoothed()? == 7
}

// NaN skips the average and the sum; infinity is kept out of the sum.
fn test_non_finite_values() {
	mut d := Diagnostic.new(DiagnosticPath.new('x')).with_max_history_length(4)
	d.add_measurement(meas(0, 2))
	d.add_measurement(meas(1, math.nan()))
	assert d.smoothed()? == 2
	assert d.average()? == 1 // sum 2 over 2 values
	d.add_measurement(meas(2, math.inf(1)))
	assert d.average()? == 2.0 / 3.0
}

// A history of at most one keeps only the latest value (frame_count).
fn test_no_history() {
	mut d := Diagnostic.new(DiagnosticPath.new('x')).with_max_history_length(0).with_smoothing_factor(0)
	d.add_measurement(meas(0, 1))
	d.add_measurement(meas(1, 5))
	assert d.history_len() == 1
	assert d.average()? == 5
}

fn test_path() {
	p := DiagnosticPath.from_components(['render', 'main_pass', 'cpu'])
	assert p.as_str() == 'render/main_pass/cpu'
	assert p.components() == ['render', 'main_pass', 'cpu']
	assert p == DiagnosticPath.new('render/main_pass/cpu')
}

const iterations = DiagnosticPath{'system_iteration_count'}
const unused = DiagnosticPath{'unused'}

struct Measure {
mut:
	diagnostics Diagnostics
}

fn (mut s Measure) run() ! {
	s.diagnostics.add_measurement(iterations, 1)
	// The last write per path in one run wins (Bevy's buffer).
	s.diagnostics.add_measurement(iterations, 10)
	s.diagnostics.add_measurement(unused, 3)
	s.diagnostics.add_measurement(DiagnosticPath{'not_registered'}, 4)
}

fn test_diagnostics_param() {
	mut a := app.App.new()
	a.add_plugins(DiagnosticsPlugin{})
	register_diagnostic(mut a, Diagnostic.new(iterations).with_suffix(' iterations'))
	mut disabled := Diagnostic.new(unused)
	disabled.is_enabled = false
	register_diagnostic(mut a, disabled)
	a.add_systems(app.update, ecs.system(Measure{}))
	a.update()
	a.update()
	store := a.world().resource[DiagnosticsStore]()
	d := store.get(iterations)?
	assert d.values() == [10.0, 10.0]
	assert store.get(unused)?.history_len() == 0
	assert store.get_measurement(unused) == none
	assert store.len() == 2
}

fn test_plugins_measure() {
	mut a := app.App.new()
	a.add_plugins(app.FrameCountPlugin{})
	a.add_plugins(EntityCountDiagnosticsPlugin{})
	a.update()
	assert a.world().resource[DiagnosticsStore]().get(entity_count)?.value()? > 0
}

fn test_log_line_format() {
	mut d := Diagnostic.new(DiagnosticPath.new('fps'))
	d.add_measurement(meas(0, 60))
	assert diagnostic_line(10, &d)? == 'fps       :   60.000000   (avg 60.000000)'
	mut ft := Diagnostic.new(DiagnosticPath.new('frame_time')).with_suffix('ms')
	ft.add_measurement(meas(0, 16.5))
	assert diagnostic_line(10, &ft)? == 'frame_time:   16.500000ms (avg 16.500000ms)'
	mut fc := Diagnostic.new(DiagnosticPath.new('frame_count')).with_max_history_length(0)
	fc.add_measurement(meas(0, 3))
	assert diagnostic_line(11, &fc)? == 'frame_count: 3.000000'
}

fn names(ds []&Diagnostic) []string {
	mut out := []string{}
	for d in ds {
		out << d.path.path
	}
	return out
}

fn test_log_filter() {
	mut store := DiagnosticsStore{}
	store.add(Diagnostic.new(fps))
	store.add(Diagnostic.new(frame_time))
	mut off := Diagnostic.new(entity_count)
	off.is_enabled = false
	store.add(off)
	mut st := LogDiagnosticsState{}
	assert names(shown_diagnostics(&st, &store)) == ['fps', 'frame_time']
	assert st.add_filter(frame_time)
	assert !st.add_filter(frame_time)
	st.add_filter(entity_count)
	assert names(shown_diagnostics(&st, &store)) == ['frame_time']
	assert st.remove_filter(frame_time)
	assert shown_diagnostics(&st, &store).len == 0
	st.disable_filtering()
	assert !st.remove_filter(fps)
	assert shown_diagnostics(&st, &store).len == 2
}
