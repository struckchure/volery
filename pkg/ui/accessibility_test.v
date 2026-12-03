module ui

import volery.pkg.a11y
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.math

fn node_of(w &ecs.World, e ecs.Entity) a11y.AccessibilityNode {
	return *(w.get[a11y.AccessibilityNode](e) or { panic('no accessibility node') })
}

fn test_accessible_label_and_interaction_states() {
	mut a := app.App.new()
	a.add_plugins(UiAccessibilityPlugin{})
	mut w := a.world_mut()
	e := w.spawn(AccessibleLabel{'Volume'})
	assert node_of(w, e).label? == 'Volume', 'AccessibleLabel requires the node and sets the label'
	w.insert(e, AccessibleLabel{'Loudness'}) or { panic(err) }
	assert node_of(w, e).label? == 'Loudness'
	w.insert(e, Checkable{}) or { panic(err) }
	assert node_of(w, e).toggled? == .false_
	w.insert(e, Checked{}) or { panic(err) }
	assert node_of(w, e).toggled? == .true_
	w.remove[Checked](e) or { panic(err) }
	assert node_of(w, e).toggled? == .false_
	w.insert(e, InteractionDisabled{}) or { panic(err) }
	assert node_of(w, e).disabled
	w.remove[InteractionDisabled](e) or { panic(err) }
	assert !node_of(w, e).disabled
	w.insert(e, Selectable{}) or { panic(err) }
	assert node_of(w, e).selected? == false
	w.insert(e, Selected{}) or { panic(err) }
	assert node_of(w, e).selected? == true
	w.remove[AccessibleLabel](e) or { panic(err) }
	assert node_of(w, e).label == none
}

fn test_labels_images_and_bounds() {
	mut a := app.App.new()
	a.add_plugins(UiAccessibilityPlugin{})
	mut w := a.world_mut()
	l := w.spawn(Text{'Score'})
	w.insert(l, Label{}) or { panic(err) }
	img := w.spawn(ImageNode{})
	caption := w.spawn(Text{'A cat'})
	w.insert(caption, ecs.ChildOf{img}) or { panic(err) }
	w.insert(img, ComputedNode{
		size: math.vec2(40, 20)
	}) or { panic(err) }
	w.insert(img, UiGlobalTransform{
		affine: math.affine2_from_translation(math.vec2(100, 50))
	}) or { panic(err) }
	w.run_system_once(UiAccessibilitySystem{}) or { panic(err) }
	ln := node_of(w, l)
	assert ln.role == .label && ln.value? == 'Score'
	n := node_of(w, img)
	assert n.role == .image && n.label? == 'A cat'
	w.run_system_once(UiAccessibilitySystem{}) or { panic(err) }
	n2 := node_of(w, img)
	assert n2.bounds? == math.Rect{math.vec2(-20, -10), math.vec2(20, 10)}
	assert n2.transform? == math.affine2_from_translation(math.vec2(100, 50))
}
