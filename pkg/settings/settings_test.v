module settings

import os
import volery.pkg.app

// Settings tests (adapted from Bevy's `bevy_settings` lib.rs).

struct Counter {
pub mut:
	count int
	label string = 'x'
	opt   ?int
}

fn test_save_and_load() {
	path := os.join_path(os.temp_dir(), 'volery_settings_test', 'settings.toml')
	os.rm(path) or {}
	mut a := app.App.new()
	a.add_plugins(SettingsPlugin{
		path_override: path
	})
	add_group[Counter](mut a, 'counter')
	mut w := a.world_mut()
	w.insert_resource(Counter{
		count: 5
	})
	save_sync(mut w, .always)!
	text := os.read_file(path)!
	assert text == '[counter]\ncount = 5\nlabel = "x"\nopt = {}\n'
	// Partial file: missing fields keep their values.
	os.write_file(path, '[counter]\ncount = 9\n')!
	mut b := app.App.new()
	b.add_plugins(SettingsPlugin{
		path_override: path
	})
	add_group[Counter](mut b, 'counter')
	c := b.world().resource[Counter]()
	assert c.count == 9
	assert c.label == 'x'
}
