module app

// Plugin is Bevy's `Plugin` trait as an implicit V interface: any type with
// `build(mut a App)` is a plugin. The other methods of Bevy's trait are
// optional; `add_plugins` finds them by comptime when the type has them:
//
// - `ready(a &App) bool`: whether the plugin can be finished (default true)
// - `finish(mut a App)`: runs once every plugin is ready
// - `cleanup(mut a App)`: runs after every plugin has finished
// - `name() string`: the plugin's name (default: the type name)
// - `is_unique() bool`: whether adding it twice is an error (default true)
//
// A function `fn (mut a App)` is a plugin too, as in Bevy.
pub interface Plugin {
	build(mut a App)
}

// PluginFn is a function used as a plugin.
pub type PluginFn = fn (mut a App)

// PluginsState is where an app is in the plugin lifecycle (Bevy's
// `PluginsState`). The order matters: an app is only as far along as its
// earliest stage.
pub enum PluginsState {
	adding   // plugins are being added
	ready    // every plugin's `ready` returns true
	finished // `finish` ran on every plugin
	cleaned  // `cleanup` ran on every plugin
}

// PluginEntry is a type-erased plugin: its key, its value and the
// optional methods `plugin_entry` found by comptime. Bevy keeps a
// `Box<dyn Plugin>`; V's interfaces cannot have optional methods, so the
// entry holds a closure per method instead.
struct PluginEntry {
	key      string // the plugin's type (the identity used by groups and `is_plugin_added`)
	name     string // `name()`, or the type name
	type_idx int    // typeof[P]().idx; -1 for a function plugin
	data     voidptr
	unique   bool = true
	// The plugin's methods as plain functions of `data` (no closures: on
	// wasm32 each live closure holds one slot of a fixed pool); a function
	// plugin is `plugin_fn`.
	plugin_fn  PluginFn                       = unsafe { nil }
	build_fn   fn (data voidptr, mut a App)   = unsafe { nil }
	ready_fn   fn (data voidptr, a &App) bool = unsafe { nil }
	finish_fn  fn (data voidptr, mut a App)   = unsafe { nil }
	cleanup_fn fn (data voidptr, mut a App)   = unsafe { nil }
}

// plugin_key returns the identity of plugin type `P`; for a function, the
// identity of the function itself (each Rust fn item is its own type).
fn plugin_key[P](p P) string {
	$if P is $function {
		return 'fn@${voidptr(p)}'
	} $else {
		return type_idx_key(typeof[P]().idx)
	}
}

// type_key returns the identity of type `P`: its `typeof[P]().idx`. Type
// names are not used, because V qualifies them differently depending on
// the module that instantiates the generic (`app.FrameCountPlugin` or
// `volery.app.FrameCountPlugin`).
fn type_key[P]() string {
	return type_idx_key(typeof[P]().idx)
}

// type_idx_key is `type_key` for a type index. Generic code calls it with
// `typeof[P]().idx`, so that a plugin type does not cost a `type_key[P]`.
fn type_idx_key(type_idx int) string {
	return 'type@${type_idx}'
}

// plugin_entry erases plugin `p` into an entry.
fn plugin_entry[P](p P) PluginEntry {
	$if P is $function {
		return PluginEntry{
			key:       plugin_key(p)
			name:      plugin_key(p)
			type_idx:  -1
			plugin_fn: PluginFn(p)
		}
	} $else {
		state := &P{
			...p
		}
		mut e := new_plugin_entry(typeof[P]().idx, P.name, voidptr(state), plugin_build[P])
		$for m in P.methods {
			$if m.name == 'ready' {
				e.ready_fn = plugin_ready[P]
			} $else $if m.name == 'finish' {
				e.finish_fn = plugin_finish[P]
			} $else $if m.name == 'cleanup' {
				e.cleanup_fn = plugin_cleanup[P]
			} $else $if m.name == 'name' {
				e.name = state.name()
			} $else $if m.name == 'is_unique' {
				e.unique = state.is_unique()
			}
		}
		return e
	}
}

// new_plugin_entry is the part of `plugin_entry[P]` that does not depend on
// `P`, so that the entry literal is compiled once, not once per plugin type.
fn new_plugin_entry(type_idx int, name string, data voidptr, build_fn fn (data voidptr, mut a App)) PluginEntry {
	return PluginEntry{
		key:      type_idx_key(type_idx)
		name:     name
		type_idx: type_idx
		data:     data
		build_fn: build_fn
	}
}

fn plugin_build[P](data voidptr, mut a App) {
	mut p := unsafe { &P(data) }
	p.build(mut a)
}

fn plugin_ready[P](data voidptr, a &App) bool {
	mut p := unsafe { &P(data) }
	return p.ready(a)
}

fn plugin_finish[P](data voidptr, mut a App) {
	mut p := unsafe { &P(data) }
	p.finish(mut a)
}

fn plugin_cleanup[P](data voidptr, mut a App) {
	mut p := unsafe { &P(data) }
	p.cleanup(mut a)
}

// build runs the plugin's `build`.
fn (e &PluginEntry) build(mut a App) {
	if e.plugin_fn != unsafe { nil } {
		e.plugin_fn(mut a)
	} else if e.build_fn != unsafe { nil } {
		e.build_fn(e.data, mut a)
	}
}

// ready reports whether the plugin is ready to finish.
fn (e &PluginEntry) ready(a &App) bool {
	if e.ready_fn == unsafe { nil } {
		return true
	}
	return e.ready_fn(e.data, a)
}

// finish runs the plugin's `finish`, if it has one.
fn (e &PluginEntry) finish(mut a App) {
	if e.finish_fn != unsafe { nil } {
		e.finish_fn(e.data, mut a)
	}
}

// cleanup runs the plugin's `cleanup`, if it has one.
fn (e &PluginEntry) cleanup(mut a App) {
	if e.cleanup_fn != unsafe { nil } {
		e.cleanup_fn(e.data, mut a)
	}
}

// downcast returns the plugin as a `P`, or none when it is another type
// (Bevy's `Plugin::downcast_ref`).
fn (e &PluginEntry) downcast[P]() ?&P {
	if e.type_idx != typeof[P]().idx || e.data == unsafe { nil } {
		return none
	}
	return unsafe { &P(e.data) }
}
