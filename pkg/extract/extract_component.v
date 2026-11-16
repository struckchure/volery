module extract

import volery.pkg.app
import volery.pkg.ecs
import log

// Component and resource extraction (Bevy's `sync_component.rs`,
// `extract_component.rs`, `extract_resource.rs`). Bevy's derives with
// `#[extract_app(L)]` become plugin values naming the label:
//
//	a.add_plugins(extract.extract_component[Foo](render_app))
//	a.add_plugins(extract.extract_component_as[Foo, FooBundle](render_app, fn (f &Foo) ?FooBundle { … }))
//	a.add_plugins(extract.ExtractResourcePlugin[Bar]{label: render_app})

// SyncComponentPlugin mirrors entities with component `K` into the
// sub-app `label`, and drops their extracted data `O` when `K` is removed
// (Bevy's `SyncComponentPlugin<C, L>` with `Target = O`). Bevy makes
// `SyncToSubWorld` a required component of `K`; Volery inserts it from an
// `Add` observer.
pub struct SyncComponentPlugin[K, O] {
pub:
	label app.AppLabel @[required]
}

// is_unique is false: one plugin per label.
pub fn (p SyncComponentPlugin[K, O]) is_unique() bool {
	return false
}

// build adds the two observers. Without the sub-app (no `ExtractPlugin`
// yet, or none at all) removals are not synced, as in Bevy.
pub fn (p SyncComponentPlugin[K, O]) build(mut a app.App) {
	a.add_observer(ecs.observer(SyncOnAdd[K]{}))
	st := sync_state(a, p.label) or {
		log.warn('A component with sync plugin was added, but the sub world ${p.label} does not exist, so there is nothing to sync.')
		return
	}
	a.add_observer(ecs.observer(SyncOnRemove[K]{
		state:  voidptr(st)
		remove: fn [O](mut sub ecs.World, e ecs.Entity) {
			sub.remove[O](e) or {}
		}
	}))
}

struct SyncOnAdd[K] {
mut:
	ev   ecs.On[ecs.Add[K]]
	cmds ecs.Commands
}

fn (mut o SyncOnAdd[K]) run() ! {
	o.cmds.entity(o.ev.entity()).try_insert_if_new(SyncToSubWorld{})
}

struct SyncOnRemove[K] {
mut:
	ev     ecs.On[ecs.Remove[K]]
	state  voidptr
	remove ComponentRemover = unsafe { nil }
}

fn (mut o SyncOnRemove[K]) run() ! {
	mut st := unsafe { &SyncState(o.state) }
	st.push_component_removed(o.ev.entity(), o.remove)
}

// ExtractComponentPlugin copies component `K` of every synced main entity
// into its mirror as `O` each frame, through `extract` (Bevy's
// `ExtractComponentPlugin<C, L>`). `extract` returning none removes `O`
// from the mirror. With no `extract`, `K` is copied as is (`O` must be
// `K`). It includes `SyncComponentPlugin[K, O]`.
pub struct ExtractComponentPlugin[K, O] {
pub:
	label   app.AppLabel @[required]
	extract ?fn (c &K) ?O
}

// extract_component returns the plugin that copies `K` into sub-app
// `label` unchanged.
pub fn extract_component[K](label app.AppLabel) ExtractComponentPlugin[K, K] {
	return ExtractComponentPlugin[K, K]{
		label: label
	}
}

// extract_component_as returns the plugin that extracts `K` into sub-app
// `label` as `O` through `f`.
pub fn extract_component_as[K, O](label app.AppLabel, f fn (c &K) ?O) ExtractComponentPlugin[K, O] {
	return ExtractComponentPlugin[K, O]{
		label:   label
		extract: f
	}
}

// is_unique is false: one plugin per label.
pub fn (p ExtractComponentPlugin[K, O]) is_unique() bool {
	return false
}

// build adds the sync plugin and the extract system. It does nothing more
// when the sub-app does not exist, so the `ExtractPlugin` must come first
// (as in Bevy).
pub fn (p ExtractComponentPlugin[K, O]) build(mut a app.App) {
	a.add_plugins(SyncComponentPlugin[K, O]{
		label: p.label
	})
	mut sub := a.get_sub_app_mut(p.label) or { return }
	sub.add_systems(extract_schedule, ecs.system(ExtractComponentSystem[K, O]{
		extract: p.extract
	}))
}

// ExtractComponentSystem is Bevy's `extract_components`: one pass over the
// main entities with `K`.
struct ExtractComponentSystem[K, O] {
mut:
	world   ecs.WorldAccess
	extract ?fn (c &K) ?O
}

fn (mut s ExtractComponentSystem[K, O]) run() ! {
	mut sub := s.world.get_mut()
	ctx_e := sub.resource_entity[ExtractContext]() or { return }
	cp := sub.get_by_id(ctx_e, sub.register_component[ExtractContext]()) or { return }
	ctx := unsafe { &ExtractContext(cp) }
	main := ctx.main_world()
	k_id := main.component_id[K]() or { return }
	for e in main.entities_with_id(k_id) {
		se := ctx.sub_entity(e) or { continue }
		p := main.get_by_id(e, k_id) or { continue }
		c := unsafe { &K(p) }
		if f := s.extract {
			if out := f(c) {
				sub.insert(se, out)!
			} else {
				sub.remove[O](se) or {}
			}
		} else {
			$if K is O {
				sub.insert(se, *c)!
			}
		}
	}
}

// ExtractResourcePlugin copies resource `H` from the main world into the
// sub-app `label` whenever it changed (Bevy's `ExtractResourcePlugin`).
// When the main world loses `H`, the copy stays, and a warning is logged.
pub struct ExtractResourcePlugin[H] {
pub:
	label app.AppLabel @[required]
}

// is_unique is false: one plugin per label.
pub fn (p ExtractResourcePlugin[H]) is_unique() bool {
	return false
}

// build adds the extract system to the sub-app, if it exists.
pub fn (p ExtractResourcePlugin[H]) build(mut a app.App) {
	mut sub := a.get_sub_app_mut(p.label) or { return }
	sub.add_systems(extract_schedule, ecs.system(ExtractResourceSystem[H]{}))
}

struct ExtractResourceSystem[H] {
mut:
	world ecs.WorldAccess
	last  u32
	ran   bool
	had   bool
}

fn (mut s ExtractResourceSystem[H]) run() ! {
	mut sub := s.world.get_mut()
	ctx_e := sub.resource_entity[ExtractContext]() or { return }
	cp := sub.get_by_id(ctx_e, sub.register_component[ExtractContext]()) or { return }
	ctx := unsafe { &ExtractContext(cp) }
	main := ctx.main_world()
	this := main.read_change_tick().tick
	last := s.last
	first := !s.ran
	s.ran = true
	s.last = this
	if r := main.get_resource[H]() {
		s.had = true
		ticks := main.resource_ticks[H]() or { return }
		if first || ticks.is_changed(last, this) || !sub.contains_resource[H]() {
			sub.insert_resource(*r)
		}
	} else if s.had {
		s.had = false
		log.warn('Removing resource ${H.name} from the main world is not reflected in the sub world.')
	}
}
