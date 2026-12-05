// schedule_data (Bevy's `examples/dev_tools/schedule_data.rs`): writes every
// schedule's systems, sets, edges and ambiguities to a RON file for graph
// viewers. Not in Bevy: the app runs one frame, headless, and the file goes
// to the temporary directory instead of `examples/dev_tools/app_data.ron`.
import os
import volery
import volery.pkg.app
import volery.pkg.dev_tools.schedule_data

fn main() {
	path := os.join_path(os.temp_dir(), 'app_data.ron')
	mut a := app.App.new()
	a.add_plugins(volery.default_plugins().set(app.ScheduleRunnerPlugin.run_once()))
		.add_plugins(schedule_data.SerializeSchedulesPlugin{})
		.insert_resource(schedule_data.SerializeSchedulesFilePath{path})
		.run()
	text := os.read_file(path) or { panic(err) }
	println('wrote ${path}: ${text.count('name: ')} names, ${text.split_into_lines().len} lines')
}
