module app

// PluginGroup is Bevy's `PluginGroup`: a type whose `build()` returns the
// plugins to add, in order. `add_plugins` accepts a group, or a
// `PluginGroupBuilder` directly.
pub interface PluginGroup {
	build() PluginGroupBuilder
}

// PluginGroupEntry is a plugin of a group and whether it is enabled.
struct PluginGroupEntry {
mut:
	plugin  PluginEntry
	enabled bool
}

// PluginGroupBuilder holds the plugins of a group, keyed by plugin type,
// and their order (Bevy's `PluginGroupBuilder`). Its methods return a new
// builder, so calls chain as in Bevy:
//
// ```v
// group := app.PluginGroupBuilder.start[MyPlugins]().add(A{}).add(B{}).disable[A]()
// ```
pub struct PluginGroupBuilder {
	group_name string
mut:
	plugins map[string]PluginGroupEntry
	order   []string
}

// PluginGroupBuilder.start starts an empty builder for group type `G`.
pub fn PluginGroupBuilder.start[G]() PluginGroupBuilder {
	return PluginGroupBuilder{
		group_name: G.name
	}
}

// copy returns a builder that shares nothing with `b` (V maps and arrays
// are references, and the builder's methods return new builders).
fn (b PluginGroupBuilder) copy() PluginGroupBuilder {
	return PluginGroupBuilder{
		group_name: b.group_name
		plugins:    b.plugins.clone()
		order:      b.order.clone()
	}
}

// contains reports whether the group has a plugin of type `P`.
pub fn (b PluginGroupBuilder) contains[P]() bool {
	return type_idx_key(typeof[P]().idx) in b.plugins
}

// enabled reports whether the group has an enabled plugin of type `P`.
pub fn (b PluginGroupBuilder) enabled[P]() bool {
	e := b.plugins[type_idx_key(typeof[P]().idx)] or { return false }
	return e.enabled
}

// index_of returns the position of plugin `key` in the order.
fn (b &PluginGroupBuilder) index_of(key string) ?int {
	i := b.order.index(key)
	return if i < 0 { none } else { i }
}

// upsert stores `plugin` as enabled and, when the group already had it,
// drops its old place in the order (the one not at `added_at`).
fn (mut b PluginGroupBuilder) upsert(plugin PluginEntry, added_at int) {
	key := plugin.key
	if old := b.plugins[key] {
		if old.enabled {
			logger.warn("You are replacing plugin '${old.plugin.name}' that was not disabled.")
		}
		for i, k in b.order {
			if i != added_at && k == key {
				b.order.delete(i)
				break
			}
		}
	}
	b.plugins[key] = PluginGroupEntry{
		plugin:  plugin
		enabled: true
	}
}

// set replaces the group's plugin of type `P` with `plugin`; it panics
// when the group has none.
pub fn (b PluginGroupBuilder) set[P](plugin P) PluginGroupBuilder {
	return b.try_set(plugin) or { panic(err) }
}

// try_set is `set` returning an error when the group has no `P`.
pub fn (b PluginGroupBuilder) try_set[P](plugin P) !PluginGroupBuilder {
	key := plugin_key(plugin)
	if key !in b.plugins {
		return error('${P.name} does not exist in this PluginGroup')
	}
	mut nb := b.copy()
	enabled := nb.plugins[key].enabled
	nb.plugins[key] = PluginGroupEntry{
		plugin:  plugin_entry(plugin)
		enabled: enabled
	}
	return nb
}

// add appends `plugin` to the group. A plugin of the same type already in
// the group is replaced and moves to the end.
pub fn (b PluginGroupBuilder) add[P](plugin P) PluginGroupBuilder {
	mut nb := b.copy()
	entry := plugin_entry(plugin)
	nb.order << entry.key
	nb.upsert(entry, nb.order.len - 1)
	return nb
}

// try_add is `add` returning an error when the group already has a `P`.
pub fn (b PluginGroupBuilder) try_add[P](plugin P) !PluginGroupBuilder {
	if plugin_key(plugin) in b.plugins {
		return error('${P.name} is already in this PluginGroup')
	}
	return b.add(plugin)
}

// add_group appends the plugins of `group` (a `PluginGroup` or a
// `PluginGroupBuilder`), in its order. Plugins already in this group are
// replaced and move.
pub fn (b PluginGroupBuilder) add_group[G](group G) PluginGroupBuilder {
	other := group_builder(group)
	mut nb := b.copy()
	for key in other.order {
		e := other.plugins[key] or { continue }
		nb.upsert(e.plugin, nb.order.len)
		nb.order << key
		nb.plugins[key] = e
	}
	return nb
}

// add_before inserts `plugin` before the group's plugin of type `X`; it
// panics when the group has no `X`. A plugin of the same type already in
// the group is replaced and moves.
pub fn (b PluginGroupBuilder) add_before[X, P](plugin P) PluginGroupBuilder {
	return b.try_add_before_overwrite[X, P](plugin) or {
		panic('Plugin does not exist in group: ${X.name}.')
	}
}

// try_add_before is `add_before` returning an error when the group has no
// `X` or already has a `P`.
pub fn (b PluginGroupBuilder) try_add_before[X, P](plugin P) !PluginGroupBuilder {
	if plugin_key(plugin) in b.plugins {
		return error('${P.name} is already in this PluginGroup')
	}
	return b.try_add_before_overwrite[X, P](plugin)
}

// try_add_before_overwrite is `add_before` returning an error when the
// group has no `X`.
pub fn (b PluginGroupBuilder) try_add_before_overwrite[X, P](plugin P) !PluginGroupBuilder {
	target := b.index_of(type_idx_key(typeof[X]().idx)) or {
		return error('Plugin does not exist in group: ${X.name}.')
	}
	mut nb := b.copy()
	entry := plugin_entry(plugin)
	nb.order.insert(target, entry.key)
	nb.upsert(entry, target)
	return nb
}

// add_after inserts `plugin` after the group's plugin of type `X`; it
// panics when the group has no `X`. A plugin of the same type already in
// the group is replaced and moves.
pub fn (b PluginGroupBuilder) add_after[X, P](plugin P) PluginGroupBuilder {
	return b.try_add_after_overwrite[X, P](plugin) or {
		panic('Plugin does not exist in group: ${X.name}.')
	}
}

// try_add_after is `add_after` returning an error when the group has no
// `X` or already has a `P`.
pub fn (b PluginGroupBuilder) try_add_after[X, P](plugin P) !PluginGroupBuilder {
	if plugin_key(plugin) in b.plugins {
		return error('${P.name} is already in this PluginGroup')
	}
	return b.try_add_after_overwrite[X, P](plugin)
}

// try_add_after_overwrite is `add_after` returning an error when the group
// has no `X`.
pub fn (b PluginGroupBuilder) try_add_after_overwrite[X, P](plugin P) !PluginGroupBuilder {
	target := b.index_of(type_idx_key(typeof[X]().idx)) or {
		return error('Plugin does not exist in group: ${X.name}.')
	}
	mut nb := b.copy()
	entry := plugin_entry(plugin)
	nb.order.insert(target + 1, entry.key)
	nb.upsert(entry, target + 1)
	return nb
}

// enable enables the group's plugin of type `P`; it panics when the group
// has none.
pub fn (b PluginGroupBuilder) enable[P]() PluginGroupBuilder {
	return b.set_enabled(type_idx_key(typeof[P]().idx), true, 'Cannot enable a plugin that does not exist.')
}

// disable disables the group's plugin of type `P`, so it is not added; it
// panics when the group has none.
pub fn (b PluginGroupBuilder) disable[P]() PluginGroupBuilder {
	return b.set_enabled(type_idx_key(typeof[P]().idx), false, 'Cannot disable a plugin that does not exist.')
}

fn (b PluginGroupBuilder) set_enabled(key string, enabled bool, missing string) PluginGroupBuilder {
	if key !in b.plugins {
		panic(missing)
	}
	mut nb := b.copy()
	mut e := nb.plugins[key] or { panic(missing) }
	e.enabled = enabled
	nb.plugins[key] = e
	return nb
}

// get returns the group's plugin of type `P` (tests use it to check
// replaced values).
fn (b &PluginGroupBuilder) get[P]() ?&P {
	e := b.plugins[type_idx_key(typeof[P]().idx)] or { return none }
	return e.plugin.downcast[P]()
}

// finish adds the group's enabled plugins to `a`, in order. It panics when
// one of them was already added (Bevy's `PluginGroupBuilder::finish`).
pub fn (b PluginGroupBuilder) finish(mut a App) {
	for key in b.order {
		e := b.plugins[key] or { continue }
		if !e.enabled {
			continue
		}
		logger.debug('added plugin: ${e.plugin.name}')
		a.add_entry(e.plugin) or {
			panic('Error adding plugin ${e.plugin.name} in group ${b.group_name}: plugin was already added in application')
		}
	}
}

// group_builder returns the builder of a `PluginGroup` or the builder
// itself.
fn group_builder[G](group G) PluginGroupBuilder {
	$if G is PluginGroupBuilder {
		return group
	} $else {
		return group.build()
	}
}

// NoopPluginGroup is a plugin group with no plugins (Bevy's
// `NoopPluginGroup`).
pub struct NoopPluginGroup {}

// build returns an empty builder.
pub fn (g NoopPluginGroup) build() PluginGroupBuilder {
	return PluginGroupBuilder.start[NoopPluginGroup]()
}
