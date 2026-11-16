module app

import volery.pkg.ecs

// Ports of Bevy's sub-app tests: `sub_app.rs`
// `sub_app_add_message_schedules_update_system` and `app.rs`
// `test_extract_sees_changes`.

struct TestMsg {}

fn test_sub_app_add_message_schedules_update_system() {
	mut sub := SubApp.new()
	sub.set_update_schedule(first)
	sub.add_message[TestMsg]()
	mut w := sub.world_mut()
	mut msgs := w.resource_mut[ecs.Messages[TestMsg]]()
	mut m := msgs.get_mut()
	m.write(TestMsg{})
	m.write(TestMsg{})
	assert sub.world().resource[ecs.Messages[TestMsg]]().len() == 2
	sub.update()
	sub.update()
	assert sub.world().resource[ecs.Messages[TestMsg]]().len() == 0
}

struct Foo {
mut:
	n int
}

struct IncFoo {
mut:
	foo ecs.ResMut[Foo]
}

fn (mut s IncFoo) run() ! {
	s.foo.get_mut().n++
}

struct Seen {
mut:
	changed bool
	calls   int
}

fn test_extract_sees_changes() {
	mut a := App.new()
	mut w := a.world_mut()
	w.insert_resource(Foo{})
	a.add_systems(update, ecs.system(IncFoo{}))
	mut seen := &Seen{}
	mut sub := SubApp.new()
	sub.set_extract(fn [mut seen] (mut main ecs.World, mut _ ecs.World) {
		ticks := main.resource_ticks[Foo]() or { panic('no Foo') }
		seen.changed = ticks.is_changed(main.last_change_tick().tick, main.read_change_tick().tick)
		seen.calls++
	})
	a.insert_sub_app(app_label('MySubApp'), sub)
	a.update()
	assert seen.calls == 1
	assert seen.changed
}

fn test_sub_apps_update_after_main_in_insert_order() {
	mut a := App.new()
	mut order := &[]string{}
	for name in ['A', 'B'] {
		mut sub := SubApp.new()
		sub.set_extract(fn [mut order, name] (mut _ ecs.World, mut _ ecs.World) {
			order << name
		})
		a.insert_sub_app(app_label(name), sub)
	}
	a.update()
	assert *order == ['A', 'B']
	assert a.sub_app_labels().map(it.name) == ['A', 'B']
	if _ := a.remove_sub_app(app_label('A')) {
	} else {
		assert false
	}
	if _ := a.get_sub_app(app_label('A')) {
		assert false
	}
}
