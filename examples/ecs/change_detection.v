// change_detection is Bevy's `examples/ecs/change_detection.rs`: systems
// change a component and a resource at random, and another system reports
// what changed.
//
// Changes from Bevy:
// - Randomness comes from vlib's `rand` with a fixed seed, and time
//   advances a fixed 1/60 s per frame (`TimeUpdateStrategy`), so every run
//   prints the same; Bevy's output differs on every run.
// - Bevy's runs forever; the port exits after 120 frames (two seconds of
//   game time).
// - `changed_by()` needs Bevy's `track_location` feature, which Volery does
//   not have; without it Bevy prints nothing there, and so does the port.
// - Systems are structs with a `run()` method; a query item's `Mut[T]` term
//   is Bevy's `&mut T` with `set_if_neq`, its `Ref[T]` term Bevy's `Ref<T>`.
import math
import rand
import time
import volery
import volery.app
import volery.ecs
import volery.log as vlog
import volery.time as vtime

const log = vlog.target('change_detection')

struct MyComponent {
	v f32
}

fn (c MyComponent) str() string {
	return 'MyComponent(${c.v})'
}

struct MyResource {
	v f32
}

fn (r MyResource) str() string {
	return 'MyResource(${r.v})'
}

// random_bool is Bevy's `rng.random_bool(p)`.
fn random_bool(p f64) bool {
	return rand.f64() < p
}

fn rounded_secs(t &vtime.Time[vtime.Empty]) f32 {
	return f32(math.round(f64(t.elapsed_secs())))
}

struct Setup {
mut:
	commands ecs.Commands
}

fn (mut s Setup) run() ! {
	s.commands.spawn(MyComponent{0.0})
	s.commands.insert_resource(MyResource{0.0})
}

struct EntityMyComponent {
	entity    ecs.Entity
	component ecs.Mut[MyComponent]
}

struct ChangeComponent {
mut:
	time  ecs.Res[vtime.Time[vtime.Empty]]
	query ecs.Query[EntityMyComponent]
}

fn (mut s ChangeComponent) run() ! {
	for mut item in s.query.iter_mut() {
		if random_bool(0.1) {
			new_component := MyComponent{rounded_secs(s.time.get())}
			log.info('New value: ${new_component} ${item.entity}')
			// Change detection occurs on mutable access, and does not consider
			// whether or not a value is actually equal. To avoid triggering
			// change detection when nothing has actually changed, you can use
			// the `set_if_neq` method on any component or resource.
			item.component.set_if_neq(new_component)
		}
	}
}

// This is a duplicate of `ChangeComponent`, added to show that change
// tracking can help you find *where* your component is being changed, when
// there are multiple possible locations.
struct ChangeComponent2 {
mut:
	time  ecs.Res[vtime.Time[vtime.Empty]]
	query ecs.Query[EntityMyComponent]
}

fn (mut s ChangeComponent2) run() ! {
	for mut item in s.query.iter_mut() {
		if random_bool(0.1) {
			new_component := MyComponent{rounded_secs(s.time.get())}
			log.info('New value: ${new_component} ${item.entity}')
			item.component.set_if_neq(new_component)
		}
	}
}

// Change detection concepts for components apply similarly to resources.
struct ChangeResource {
mut:
	time        ecs.Res[vtime.Time[vtime.Empty]]
	my_resource ecs.ResMut[MyResource]
}

fn (mut s ChangeResource) run() ! {
	if random_bool(0.1) {
		new_resource := MyResource{rounded_secs(s.time.get())}
		log.info('New value: ${new_resource}')
		s.my_resource.set_if_neq(new_resource)
	}
}

// ChangedComponents is Bevy's `Query<Ref<MyComponent>, Changed<MyComponent>>`.
struct ChangedComponents {
	component ecs.Ref[MyComponent]
	changed   ecs.Changed[MyComponent]
}

// Query filters like `Changed[T]` and `Added[T]` ensure only entities
// matching these filters will be returned by the query.
//
// The `Ref[T]` term gives access to change detection information, but does
// not filter the query.
struct ChangeDetection {
mut:
	changed_components ecs.Query[ChangedComponents]
	my_resource        ecs.Res[MyResource]
}

fn (mut s ChangeDetection) run() ! {
	for item in s.changed_components.iter() {
		// By default, you can only tell that a component was changed.
		//
		// This is useful, but what if you have multiple systems modifying the
		// same component, how will you know which system is causing the
		// component to change? Bevy's `changed_by()` (with its
		// `track_location` feature) answers that; Volery has no equivalent
		// yet, so the line is empty, as in Bevy without the feature.
		c := item.component
		log.warn('Change detected!\n\t-> value: Ref(${*c.get()})\n\t-> added: ${c.is_added()}\n\t-> changed: ${c.is_changed()}\n\t-> changed by: ')
	}
	if s.my_resource.is_changed() {
		r := s.my_resource
		log.warn('Change detected!\n\t-> value: Res(${*r.get()})\n\t-> added: ${r.is_added()}\n\t-> changed: ${r.is_changed()}\n\t-> changed by: ')
	}
}

struct ExitAfter {
mut:
	frames int
	exits  ecs.MessageWriter[app.AppExit]
}

fn (mut s ExitAfter) run() ! {
	s.frames++
	if s.frames == 120 {
		s.exits.write(app.AppExit.success())
	}
}

fn main() {
	rand.seed([u32(2026), 11])
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(ChangeComponent{}), ecs.system(ChangeComponent2{}),
			ecs.system(ChangeResource{}), ecs.system(ChangeDetection{}))
		.insert_resource(
		// Not in Bevy: fixed time steps and a frame limit, for the same output
		// on every run.
		vtime.TimeUpdateStrategy(vtime.ManualDuration{time.second / 60}))
		.add_systems(app.last, ecs.system(ExitAfter{}))
		.run()
}
