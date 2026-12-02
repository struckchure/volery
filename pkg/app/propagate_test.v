module app

import volery.pkg.ecs

// Ports of the `bevy_app/src/propagate.rs` tests. `test_filter` differs: Bevy
// does not recheck a filter that changes after propagation ("changes to the
// filter condition are not rechecked"), Volery's recomputing system does, so
// its intermediate assertions are those of a rechecking filter; the final
// state is Bevy's.

struct TestValue {
	v u32
}

struct PropagateMarker {}

fn propagate_app() &App {
	mut a := App.new()
	a.add_plugins(HierarchyPropagatePlugin[TestValue, NoFilter]{
		schedule: update
	})
	return a
}

fn value_of(a &App, e ecs.Entity) ?u32 {
	v := a.world().get[TestValue](e) or { return none }
	return v.v
}

fn child_of(mut a App, parent ecs.Entity) ecs.Entity {
	mut w := a.world_mut()
	e := w.spawn_empty()
	w.insert(e, ecs.ChildOf{parent}) or { panic(err) }
	return e
}

fn test_simple_propagate() {
	mut a := propagate_app()
	mut w := a.world_mut()
	propagator := w.spawn(Propagate[TestValue]{TestValue{1}})
	intermediate := child_of(mut a, propagator)
	propagatee := child_of(mut a, intermediate)
	a.update()
	assert value_of(a, propagator)? == 1
	assert value_of(a, intermediate)? == 1
	assert value_of(a, propagatee)? == 1
}

fn test_remove_propagate() {
	mut a := propagate_app()
	mut w := a.world_mut()
	propagator := w.spawn(Propagate[TestValue]{TestValue{1}})
	propagatee := child_of(mut a, propagator)
	a.update()
	assert value_of(a, propagatee)? == 1
	w.remove[Propagate[TestValue]](propagator)!
	a.update()
	assert value_of(a, propagator) == none
	assert value_of(a, propagatee) == none
}

fn test_remove_and_reinsert_propagate() {
	mut a := propagate_app()
	mut w := a.world_mut()
	parent := w.spawn(Propagate[TestValue]{TestValue{1}})
	child := child_of(mut a, parent)
	a.update()
	w.remove[Propagate[TestValue]](parent)!
	w.insert(parent, Propagate[TestValue]{TestValue{2}})!
	a.update()
	assert value_of(a, parent)? == 2
	assert value_of(a, child)? == 2
}

fn test_remove_orphan() {
	mut a := propagate_app()
	mut w := a.world_mut()
	propagator := w.spawn(Propagate[TestValue]{TestValue{1}})
	propagatee := child_of(mut a, propagator)
	a.update()
	assert value_of(a, propagatee)? == 1
	w.remove[ecs.ChildOf](propagatee)!
	a.update()
	assert value_of(a, propagatee) == none
}

fn test_reparented() {
	mut a := propagate_app()
	mut w := a.world_mut()
	propagator_one := w.spawn(Propagate[TestValue]{TestValue{1}})
	other_parent := w.spawn_empty()
	propagatee := child_of(mut a, propagator_one)
	a.update()
	assert value_of(a, propagatee)? == 1
	w.insert(propagatee, ecs.ChildOf{other_parent})!
	a.update()
	assert value_of(a, propagatee) == none
}

fn test_reparented_with_prior() {
	mut a := propagate_app()
	mut w := a.world_mut()
	propagator_a := w.spawn(Propagate[TestValue]{TestValue{1}})
	propagator_b := w.spawn(Propagate[TestValue]{TestValue{2}})
	propagatee := child_of(mut a, propagator_a)
	a.update()
	assert value_of(a, propagatee)? == 1
	w.insert(propagatee, ecs.ChildOf{propagator_b})!
	a.update()
	assert value_of(a, propagatee)? == 2
}

fn test_detach_and_reattach_propagates_to_descendants() {
	mut a := propagate_app()
	mut w := a.world_mut()
	propagator := w.spawn(Propagate[TestValue]{TestValue{1}})
	intermediate := child_of(mut a, propagator)
	propagatee := child_of(mut a, intermediate)
	a.update()
	assert value_of(a, intermediate)? == 1
	assert value_of(a, propagatee)? == 1
	w.remove[ecs.ChildOf](intermediate)!
	w.insert(intermediate, ecs.ChildOf{propagator})!
	a.update()
	assert value_of(a, intermediate)? == 1
	assert value_of(a, propagatee)? == 1
}

fn spawn_propagate_over(mut a App, parent ecs.Entity) ecs.Entity {
	mut w := a.world_mut()
	e := w.spawn(TestValue{2})
	w.insert(e, PropagateOver[TestValue]{}) or { panic(err) }
	w.insert(e, ecs.ChildOf{parent}) or { panic(err) }
	return e
}

fn test_propagate_over() {
	mut a := propagate_app()
	mut w := a.world_mut()
	propagator := w.spawn(Propagate[TestValue]{TestValue{1}})
	propagate_over := spawn_propagate_over(mut a, propagator)
	propagatee := child_of(mut a, propagate_over)
	a.update()
	assert value_of(a, propagate_over)? == 2
	assert value_of(a, propagatee)? == 1
}

fn test_remove_propagate_over() {
	mut a := propagate_app()
	mut w := a.world_mut()
	propagator := w.spawn(Propagate[TestValue]{TestValue{1}})
	propagate_over := spawn_propagate_over(mut a, propagator)
	propagatee := child_of(mut a, propagate_over)
	a.update()
	assert w.get[Inherited[TestValue]](propagate_over)?.value.v == 1
	assert w.get[Inherited[TestValue]](propagatee)?.value.v == 1
	assert value_of(a, propagate_over)? == 2
	assert value_of(a, propagatee)? == 1
	w.remove[PropagateOver[TestValue]](propagate_over)!
	a.update()
	assert value_of(a, propagate_over)? == 1
	assert value_of(a, propagatee)? == 1
}

fn test_propagate_over_parent_removed() {
	mut a := propagate_app()
	mut w := a.world_mut()
	propagator := w.spawn(Propagate[TestValue]{TestValue{1}})
	propagate_over := spawn_propagate_over(mut a, propagator)
	a.update()
	assert value_of(a, propagator)? == 1
	assert value_of(a, propagate_over)? == 2
	w.remove[Propagate[TestValue]](propagator)!
	a.update()
	assert value_of(a, propagator) == none
	assert value_of(a, propagate_over)? == 2
}

fn test_orphaned_propagate_over() {
	mut a := propagate_app()
	mut w := a.world_mut()
	propagator := w.spawn(Propagate[TestValue]{TestValue{1}})
	propagate_over := spawn_propagate_over(mut a, propagator)
	propagatee := child_of(mut a, propagate_over)
	a.update()
	assert value_of(a, propagate_over)? == 2
	assert value_of(a, propagatee)? == 1
	w.remove[ecs.ChildOf](propagate_over)!
	a.update()
	assert value_of(a, propagate_over)? == 2
	assert value_of(a, propagatee) == none
}

fn test_propagate_stop() {
	mut a := propagate_app()
	mut w := a.world_mut()
	propagator := w.spawn(Propagate[TestValue]{TestValue{1}})
	propagate_stop := w.spawn(PropagateStop[TestValue]{})
	w.insert(propagate_stop, ecs.ChildOf{propagator})!
	no_propagatee := child_of(mut a, propagate_stop)
	a.update()
	assert value_of(a, propagate_stop)? == 1
	assert value_of(a, no_propagatee) == none
}

fn test_remove_propagate_stop() {
	mut a := propagate_app()
	mut w := a.world_mut()
	propagator := w.spawn(Propagate[TestValue]{TestValue{1}})
	propagate_stop := w.spawn(PropagateStop[TestValue]{})
	w.insert(propagate_stop, ecs.ChildOf{propagator})!
	no_propagatee := child_of(mut a, propagate_stop)
	a.update()
	assert value_of(a, propagate_stop)? == 1
	assert value_of(a, no_propagatee) == none
	w.remove[PropagateStop[TestValue]](propagate_stop)!
	a.update()
	assert value_of(a, propagate_stop)? == 1
	assert value_of(a, no_propagatee)? == 1
}

fn test_intermediate_override() {
	mut a := propagate_app()
	mut w := a.world_mut()
	propagator := w.spawn(Propagate[TestValue]{TestValue{1}})
	intermediate := child_of(mut a, propagator)
	propagatee := child_of(mut a, intermediate)
	a.update()
	assert value_of(a, propagator)? == 1
	assert value_of(a, intermediate)? == 1
	assert value_of(a, propagatee)? == 1
	w.insert(intermediate, Propagate[TestValue]{TestValue{2}})!
	a.update()
	assert value_of(a, propagator)? == 1
	assert value_of(a, intermediate)? == 2
	assert value_of(a, propagatee)? == 2
}

fn test_filter() {
	mut a := App.new()
	a.add_plugins(HierarchyPropagatePlugin[TestValue, PropagateMarker]{
		schedule: update
	})
	mut w := a.world_mut()
	propagator := w.spawn(Propagate[TestValue]{TestValue{1}})
	propagatee := child_of(mut a, propagator)
	a.update()
	assert value_of(a, propagator) == none
	assert value_of(a, propagatee) == none
	w.insert(propagator, PropagateMarker{})!
	a.update()
	// Bevy: not rechecked until `Propagate` changes; Volery rechecks.
	assert value_of(a, propagator)? == 1
	assert value_of(a, propagatee) == none
	w.insert(propagatee, PropagateMarker{})!
	a.update()
	assert value_of(a, propagator)? == 1
	assert value_of(a, propagatee)? == 1
}

fn test_removed_propagate_still_inherits() {
	mut a := propagate_app()
	mut w := a.world_mut()
	propagator := w.spawn(Propagate[TestValue]{TestValue{1}})
	propagatee := w.spawn(Propagate[TestValue]{TestValue{2}})
	w.insert(propagatee, ecs.ChildOf{propagator})!
	a.update()
	assert value_of(a, propagator)? == 1
	assert value_of(a, propagatee)? == 2
	w.remove[Propagate[TestValue]](propagatee)!
	a.update()
	assert value_of(a, propagator)? == 1
	assert value_of(a, propagatee)? == 1
}

fn test_reparent_respects_stop() {
	mut a := propagate_app()
	mut w := a.world_mut()
	propagator := w.spawn(Propagate[TestValue]{TestValue{1}})
	w.insert(propagator, PropagateStop[TestValue]{})!
	propagatee := w.spawn(TestValue{2})
	a.update()
	assert value_of(a, propagator)? == 1
	assert value_of(a, propagatee)? == 2
	w.insert(propagatee, ecs.ChildOf{propagator})!
	a.update()
	assert value_of(a, propagator)? == 1
	assert value_of(a, propagatee)? == 2
}
