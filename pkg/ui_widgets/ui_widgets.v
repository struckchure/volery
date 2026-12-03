module ui_widgets

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input_focus

// Headless widgets, ported from Bevy 0.20 `bevy_ui_widgets`: behaviour only
// (state components, observers and events), styled by the app or by Feathers.
// Phase 9 T9f; the button came first (T9b) because `Pressed` moved to it.
// Each widget is in its own file, named after Bevy's.

// UiWidgetsPlugins adds the widget plugins (Bevy's `UiWidgetsPlugins`).
pub struct UiWidgetsPlugins {}

// build adds each widget's plugin, in Bevy's order. Bevy's `TextInputPlugin`
// (after `CheckboxPlugin`) is not ported yet.
pub fn (p UiWidgetsPlugins) build(mut a app.App) {
	a.add_plugins(ButtonPlugin{})
	a.add_plugins(CheckboxPlugin{})
	a.add_plugins(TextInputPlugin{})
	a.add_plugins(ListBoxPlugin{})
	a.add_plugins(MenuPlugin{})
	a.add_plugins(DialogPlugin{})
	a.add_plugins(ModalDialogPlugin{})
	a.add_plugins(PopoverPlugin{})
	a.add_plugins(RadioGroupPlugin{})
	a.add_plugins(ScrollAreaPlugin{})
	a.add_plugins(ScrollbarPlugin{})
	a.add_plugins(SliderPlugin{})
	a.add_plugins(TabPlugin{})
	a.add_plugins(input_focus.PointerFocusPlugin{})
}

// Activate is a widget's action: a button clicked, or pressed with Enter or
// Space (Bevy's `Activate`).
pub struct Activate {
pub:
	entity ecs.Entity
}

// ValueChange is a widget's new value (Bevy's `ValueChange<T>`); `is_final`
// is false while a drag is still going.
pub struct ValueChange[T] {
pub:
	entity   ecs.Entity
	value    T
	is_final bool
}
