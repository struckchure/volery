// Module settings is Bevy's `bevy_settings`: settings groups (resources)
// kept in a TOML file at a per-platform preferences path, loaded when the
// group is added and saved explicitly, never on change.
//
//	a.add_plugins(settings.SettingsPlugin{app_name: 'my_game'})
//	settings.add_group[Counter](mut a, 'counter')
//	settings.save_deferred(mut w, 1.0) // or settings.save_sync(mut w, .if_changed)
//
// V cannot add methods to `App` from another module, so groups are added
// with a function.
module settings

import os
import time
import toml
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.reflect

struct Group {
	name    string
	get     fn (w &ecs.World) reflect.Value         @[required]
	apply   fn (mut w ecs.World, v reflect.Value) ! @[required]
	changed fn (w &ecs.World, since u32) bool       @[required]
}

// SettingsStore holds the file path and the registered groups.
@[heap]
pub struct SettingsStore {
pub:
	path string
mut:
	groups    []Group
	last_save u32
	deferred  ?time.Time
}

// SettingsPlugin sets the settings file (Bevy's `SettingsPlugin::new`).
pub struct SettingsPlugin {
pub:
	app_name string = 'volery_app'
	file     string = 'settings'
	// path_override puts the file somewhere else (tests).
	path_override string
}

// preference_dir returns Bevy's per-platform preferences directory.
pub fn preference_dir() string {
	$if macos {
		return os.join_path(os.home_dir(), 'Library', 'Preferences')
	} $else $if windows {
		return os.getenv_opt('APPDATA') or { os.home_dir() }
	} $else {
		return os.getenv_opt('XDG_CONFIG_HOME') or { os.join_path(os.home_dir(), '.config') }
	}
}

// build inserts the store and the deferred-save system.
pub fn (p SettingsPlugin) build(mut a app.App) {
	path := if p.path_override != '' {
		p.path_override
	} else {
		os.join_path(preference_dir(), p.app_name, '${p.file}.toml')
	}
	mut w := a.world_mut()
	w.insert_resource(SettingsStoreRes{&SettingsStore{
		path: path
	}})
	a.add_systems(app.post_update, ecs.system(HandleDelayedSave{}))
}

// SettingsStoreRes is the resource holding the store.
pub struct SettingsStoreRes {
pub:
	store &SettingsStore
}

fn store_of(w &ecs.World) &SettingsStore {
	return w.resource[SettingsStoreRes]().store
}

// add_group registers resource `T` as settings group `name`: it is
// initialised, then overwritten by the file's `[name]` table if present
// (missing fields keep their values).
pub fn add_group[T](mut a app.App, name string) {
	a.init_resource[T]()
	mut w := a.world_mut()
	mut st := store_of(w)
	st.groups << Group{
		name:    name
		get:     fn [T](w &ecs.World) reflect.Value {
			return reflect.to_value(w.resource[T]())
		}
		apply:   fn [T](mut w ecs.World, v reflect.Value) ! {
			mut val := *w.resource[T]()
			reflect.apply_value(mut val, v)!
			w.insert_resource(val)
		}
		changed: fn [T](w &ecs.World, since u32) bool {
			ticks := w.resource_ticks[T]() or { return false }
			return ticks.is_changed(since, w.change_tick())
		}
	}
	if os.exists(st.path) {
		text := os.read_file(st.path) or { return }
		doc := toml.parse_text(text) or { return }
		root := doc.to_any().as_map()
		if table := root[name] {
			st.groups.last().apply(mut w, any_to_value(table)) or {}
		}
	}
	st.last_save = w.change_tick()
}

fn any_to_value(a toml.Any) reflect.Value {
	return match a {
		bool {
			reflect.boolean(a)
		}
		f32 {
			reflect.number(reflect.float32_text(a))
		}
		f64 {
			reflect.number(reflect.float_text(a))
		}
		i64, int, u64 {
			reflect.number(a.str())
		}
		string {
			reflect.str_value(a)
		}
		[]toml.Any {
			reflect.list_value(a.map(any_to_value(it)))
		}
		map[string]toml.Any {
			if a.len == 0 {
				// TOML has no null: `None` is written as `{}` (Bevy's rule).
				reflect.ident('None')
			} else {
				mut fields := []reflect.Field{}
				for k, v in a {
					fields << reflect.Field{k, any_to_value(v)}
				}
				reflect.struct_value('', fields)
			}
		}
		else {
			reflect.str_value(a.string())
		}
	}
}

fn toml_scalar(v reflect.Value) ?string {
	return match v.kind {
		.boolean {
			if v.b { 'true' } else { 'false' }
		}
		.number {
			v.text
		}
		.str {
			'"' + v.text.replace('\\', '\\\\').replace('"', '\\"') + '"'
		}
		.ident {
			if v.text == 'None' { '{}' } else { '"' + v.text + '"' }
		}
		.list, .tuple {
			mut parts := []string{}
			for it in v.items {
				parts << toml_scalar(it) or { return none }
			}
			'[' + parts.join(', ') + ']'
		}
		.unit {
			'{}'
		}
		else {
			none
		}
	}
}

fn write_table(mut out []string, name string, v reflect.Value) {
	out << '[${name}]'
	mut nested := []reflect.Field{}
	for f in v.fields {
		if s := toml_scalar(f.value) {
			out << '${f.name} = ${s}'
		} else if f.value.kind == .struct_ {
			nested << f
		} else if f.value.kind == .tuple && f.value.name == 'Some' && f.value.items.len == 1 {
			if s := toml_scalar(f.value.items[0]) {
				out << '${f.name} = ${s}'
			}
		}
	}
	for f in nested {
		out << ''
		write_table(mut out, '${name}.${f.name}', f.value)
	}
}

// to_toml returns the settings file text for every group.
pub fn to_toml(w &ecs.World) string {
	st := store_of(w)
	mut out := []string{}
	for i, g in st.groups {
		if i > 0 {
			out << ''
		}
		write_table(mut out, g.name, g.get(w))
	}
	return out.join('\n') + '\n'
}

// SaveMode chooses when `save_sync` writes (Bevy's `SaveSettingsSync`).
pub enum SaveMode {
	if_changed
	always
}

// save_sync writes the file now, atomically (temp file, then rename).
pub fn save_sync(mut w ecs.World, mode SaveMode) ! {
	mut st := store_of(w)
	if mode == .if_changed && !st.groups.any(it.changed(w, st.last_save)) {
		return
	}
	os.mkdir_all(os.dir(st.path))!
	tmp := st.path + '.tmp'
	os.write_file(tmp, to_toml(w))!
	os.mv(tmp, st.path)!
	st.last_save = w.change_tick()
}

// save_deferred saves `secs` seconds of real time from now; later calls
// push the deadline back (Bevy's `SaveSettingsDeferred`, default 1 s).
pub fn save_deferred(mut w ecs.World, secs f64) {
	mut st := store_of(w)
	st.deferred = time.now().add(time.Duration(i64(secs * f64(time.second))))
}

// HandleDelayedSave performs a deferred save once its deadline passed.
pub struct HandleDelayedSave {
mut:
	world ecs.WorldAccess
}

// run checks the deadline.
pub fn (mut s HandleDelayedSave) run() ! {
	mut w := s.world.get_mut()
	mut st := store_of(w)
	if at := st.deferred {
		if time.now() >= at {
			st.deferred = none
			save_sync(mut w, .always) or { eprintln('ERROR volery.settings: ${err.msg()}') }
		}
	}
}
