module schedule_data

import os
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.reflect

struct SysA {}

fn (mut s SysA) run() ! {}

struct SysB {}

fn (mut s SysB) run() ! {}

struct SysC {}

fn (mut s SysC) run() ! {}

fn names(v reflect.Value, field string) []string {
	mut out := []string{}
	for x in (v.field(field) or { return out }).items {
		out << (x.field('name') or { continue }).text
	}
	return out
}

// Bevy's `collects_all_schedules`: every schedule, with its systems.
fn test_collects_all_schedules() {
	mut w := ecs.World.new()
	mut ss := w.schedules()
	ss.add_systems(app.update, ecs.system(SysA{}), ecs.system(SysB{}))
	ss.add_systems(app.post_update, ecs.system(SysC{}))
	data := collect(mut w)!
	schedules := (data.field('schedules') or { panic('') }).items
	assert schedules.map((it.field('name') or { panic('') }).text) == ['PostUpdate', 'Update']
	assert names(schedules[0], 'systems').len == 1
	assert names(schedules[0], 'systems')[0].ends_with('SysC')
	upd := names(schedules[1], 'systems')
	assert upd.len == 2 && upd[0].ends_with('SysA') && upd[1].ends_with('SysB')
	text := data.to_ron_with('    ')
	assert text.starts_with('(\n    schedules: [\n        (\n            name: "PostUpdate",')
	// Parses back as RON.
	back := reflect.parse_ron(text)!
	assert (back.field('schedules') or { panic('') }).items.len == 2
}

// The plugin writes the file once, before the first frame's schedules run.
fn test_plugin_writes_file() {
	path := os.join_path(os.temp_dir(), 'volery_app_data_${os.getpid()}.ron')
	defer {
		os.rm(path) or {}
	}
	mut a := app.App.new()
	a.insert_resource(SerializeSchedulesFilePath{path})
	a.add_plugins(SerializeSchedulesPlugin{})
	a.add_systems(app.update, ecs.system(SysA{}))
	a.update()
	text := os.read_file(path)!
	assert text.contains('name: "Update"')
	assert text.contains('SysA')
	os.rm(path)!
	a.update()
	assert !os.exists(path)
}
