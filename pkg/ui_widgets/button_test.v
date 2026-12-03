module ui_widgets

import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.picking
import volery.pkg.ui

struct Activations {
mut:
	entities []ecs.Entity
}

struct CountActivate {
mut:
	ev  ecs.On[Activate]
	log ecs.ResMut[Activations]
}

fn (mut o CountActivate) run() ! {
	o.log.get_mut().entities << o.ev.entity()
}

fn button_world() ecs.World {
	mut w := ecs.World.new()
	w.init_resource[Activations]()
	for o in [ecs.observer(ButtonOnPointerDown{}), ecs.observer(ButtonOnPointerUp{}),
		ecs.observer(ButtonOnPointerClick{}), ecs.observer(ButtonOnPointerDragEnd{}),
		ecs.observer(ButtonOnPointerCancel{}), ecs.observer(ButtonOnKeyEvent{}),
		ecs.observer(CountActivate{})] {
		w.add_observer(o)
	}
	return w
}

fn activations(w &ecs.World) []ecs.Entity {
	return (w.get_resource[Activations]() or { panic('none') }).entities
}

fn test_button_press_click_release() {
	mut w := button_world()
	b := w.spawn(Button{})
	w.trigger(picking.PointerPress{
		entity: b
	})
	assert w.get[ui.Pressed](b) != none
	// The click comes before the release (picking's order).
	w.trigger(picking.PointerClick{
		entity: b
	})
	assert activations(w) == [b]
	w.trigger(picking.PointerRelease{
		entity: b
	})
	assert w.get[ui.Pressed](b) == none
	// A click without a press first does not activate.
	w.trigger(picking.PointerClick{
		entity: b
	})
	assert activations(w) == [b]
}

fn test_disabled_button_ignores_pointers() {
	mut w := button_world()
	b := w.spawn(Button{})
	w.insert(b, ui.InteractionDisabled{}) or { panic(err) }
	w.trigger(picking.PointerPress{
		entity: b
	})
	w.trigger(picking.PointerClick{
		entity: b
	})
	assert w.get[ui.Pressed](b) == none
	assert activations(w).len == 0
}

fn test_activate_on_press_and_cancel() {
	mut w := button_world()
	b := w.spawn(Button{})
	w.insert(b, ActivateOnPress{}) or { panic(err) }
	w.trigger(picking.PointerPress{
		entity: b
	})
	assert activations(w) == [b]
	w.trigger(picking.PointerClick{
		entity: b
	})
	assert activations(w) == [b], 'no second activation on click'
	w.trigger(picking.PointerCancel{
		entity: b
	})
	assert w.get[ui.Pressed](b) == none
}

struct SeenRelease {
mut:
	ev  ecs.On[picking.PointerRelease]
	log ecs.ResMut[Activations]
}

fn (mut o SeenRelease) run() ! {
	o.log.get_mut().entities << o.ev.entity()
}

fn test_button_stops_propagation() {
	mut w := button_world()
	parent := w.spawn(ui.Selected{})
	b := w.spawn(Button{})
	w.entity(parent).add_child(b)
	w.observe(parent, ecs.observer(SeenRelease{}))
	w.trigger(picking.PointerRelease{
		entity: b
	})
	assert activations(w).len == 0, 'the release stopped at the button'
}

fn key(code input.KeyCode, repeat bool) input.KeyboardInput {
	return input.KeyboardInput{
		key_code: code
		state:    .pressed
		repeat:   repeat
	}
}

fn test_button_activates_on_enter_and_space() {
	mut w := button_world()
	b := w.spawn(Button{})
	for k in [key(.enter, false), key(.space, false), key(.enter, true), key(.key_a, false)] {
		w.trigger(input_focus.FocusedInput[input.KeyboardInput]{
			entity: b
			input:  k
		})
	}
	assert activations(w) == [b, b], 'Enter and Space, not repeats or other keys'
}
