module diagnostic

import volery.pkg.app

fn test_diagnostic_history() {
	mut d := Diagnostic{
		path:               'x'
		max_history_length: 2
	}
	d.add_measurement(1)
	d.add_measurement(2)
	d.add_measurement(3)
	assert d.history == [2.0, 3.0]
	assert d.value()? == 3
	assert d.average()? == 2.5
}

fn test_plugins_measure() {
	mut a := app.App.new()
	a.add_plugins(app.FrameCountPlugin{})
	a.add_plugins(EntityCountDiagnosticsPlugin{})
	a.update()
	assert a.world().resource[DiagnosticsStore]().get(entity_count)?.value()? > 0
}
