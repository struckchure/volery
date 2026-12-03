module input_focus

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.picking

// Pointer focus, ported from Bevy 0.20 `bevy_input_focus/src/pointer_focus.rs`:
// pressing an entity asks for focus for it (`AcquireFocus`), and hides the
// focus ring.

// ClickToFocus is Bevy's `click_to_focus`.
pub struct ClickToFocus {
mut:
	ev       ecs.On[picking.PointerPress]
	visible  ecs.ResMut[InputFocusVisible]
	windows  ecs.Query[PrimaryWindowItem]
	commands ecs.Commands
}

fn (mut o ClickToFocus) run() ! {
	if o.ev.entity() != o.ev.original_entity() {
		return
	}
	if o.visible.get().visible {
		o.visible.get_mut().visible = false
	}
	win := o.windows.single() or { return }
	o.commands.trigger(AcquireFocus{
		entity: o.ev.entity()
		window: win.entity
	})
}

// PointerFocusPlugin focuses what the pointer presses (Bevy's
// `PointerFocusPlugin`). It also adds `AcquireFocusTabIndex`, as Bevy does, so
// pressing focuses `TabIndex` entities without `TabNavigationPlugin`.
pub struct PointerFocusPlugin {}

// build adds the observers.
pub fn (p PointerFocusPlugin) build(mut a app.App) {
	a.add_observer(ecs.observer(ClickToFocus{}))
	a.add_observer(ecs.observer(AcquireFocusTabIndex{}))
}
