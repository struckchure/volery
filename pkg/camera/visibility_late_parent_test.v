module camera

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.transform

fn test_transform_only_parent_gaining_hidden_visibility_updates_existing_descendants() ! {
	for parent_first in [true, false] {
		mut a := app.App.new()
		a.add_systems(app.update, ecs.system(VisibilityPropagate{}))
		mut w := a.world_mut()
		mut parent := ecs.Entity{}
		if parent_first {
			parent = w.spawn(transform.Transform{})
		}
		inherited := w.spawn(Visibility.inherited)
		grandchild := w.spawn(Visibility.inherited)
		explicit_visible := w.spawn(Visibility.visible)
		explicit_hidden := w.spawn(Visibility.hidden)
		if !parent_first {
			parent = w.spawn(transform.Transform{})
		}
		for e in [inherited, explicit_visible, explicit_hidden] {
			w.insert(e, ecs.ChildOf{parent})!
		}
		w.insert(grandchild, ecs.ChildOf{inherited})!
		a.update()
		assert w.get[InheritedVisibility](inherited)?.visible
		assert w.get[InheritedVisibility](grandchild)?.visible
		assert w.get[InheritedVisibility](explicit_visible)?.visible
		assert !w.get[InheritedVisibility](explicit_hidden)?.visible
		// Required InheritedVisibility starts false, already matching hidden.
		// None of the child components changes between these frames.
		w.insert(parent, Visibility.hidden)!
		a.update()
		assert !w.get[InheritedVisibility](parent)?.visible
		assert !w.get[InheritedVisibility](inherited)?.visible
		assert !w.get[InheritedVisibility](grandchild)?.visible
		assert w.get[InheritedVisibility](explicit_visible)?.visible
		assert !w.get[InheritedVisibility](explicit_hidden)?.visible
	}
}

fn test_visibility_propagation_terminates_on_cyclic_parent_links() ! {
	mut a := app.App.new()
	a.add_systems(app.update, ecs.system(VisibilityPropagate{}))
	mut w := a.world_mut()
	first := w.spawn(Visibility.inherited)
	second := w.spawn(Visibility.inherited)
	w.insert(first, ecs.ChildOf{second})!
	w.insert(second, ecs.ChildOf{first})!
	a.update()
	assert !w.get[InheritedVisibility](first)?.visible
	assert !w.get[InheritedVisibility](second)?.visible
	// Explicit visibility still overrides inheritance on a reachable cycle.
	w.insert(first, Visibility.visible)!
	a.update()
	assert w.get[InheritedVisibility](first)?.visible
	assert w.get[InheritedVisibility](second)?.visible
}
