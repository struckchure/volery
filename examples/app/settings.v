// settings (Bevy's `examples/app/settings.rs`, headless): a counter kept in a
// settings group, saved with a deferred save, printed instead of drawn. The
// file goes to a temporary directory.
import os
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.settings

struct Counter {
pub mut:
	count int
}

struct Bump {
mut:
	world ecs.WorldAccess
}

fn (mut s Bump) run() ! {
	mut w := s.world.get_mut()
	mut c := *w.resource[Counter]()
	c.count++
	w.insert_resource(c)
	settings.save_sync(mut w, .always)!
}

fn main() {
	path := os.join_path(os.temp_dir(), 'volery_settings_example', 'settings.toml')
	os.rm(path) or {}
	for run in 1 .. 3 {
		mut a := app.App.new()
		a.add_plugins(settings.SettingsPlugin{
			path_override: path
		})
		settings.add_group[Counter](mut a, 'counter')
		a.add_systems(app.update, ecs.system(Bump{}))
		a.update()
		println('run ${run}: counter = ${a.world().resource[Counter]().count}')
	}
	println(os.read_file(path)!.trim_space())
}
