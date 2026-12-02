module feathers

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input_focus
import volery.pkg.picking
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.window

// Feathers, ported from Bevy 0.20 `bevy_feathers`: a collection of styled and
// themed widgets for editors and inspectors, built on the headless widgets of
// `ui_widgets`. Phase 9 T9j. Each Bevy file is a V file of the same name
// (controls without the `controls/` prefix); `tokens` and `palette` are
// submodules.
//
// Widgets are spawned by constructor functions taking `mut c ecs.Commands`
// and a `@[params]` props struct, returning the widget's `EntityCommands`
// (Bevy writes them as BSN scenes, which Volery does not have). Children are
// attached by the caller with `.insert(ecs.ChildOf{parent})`; scene-list props
// are `Contents` functions. Generally, when a widget handles an event it
// stops the event's propagation to its parents.

// FeathersCorePlugin installs the observers and systems for Feathers themes,
// cursors and all controls (Bevy's `FeathersCorePlugin`).
pub struct FeathersCorePlugin {}

// build adds the theme, the propagation of text styles and theme contexts,
// the controls and the focus outlines.
pub fn (p FeathersCorePlugin) build(mut a app.App) {
	a.init_resource[UiTheme]()
	a.add_plugins(ControlsPlugin{})
	if !a.is_plugin_added[picking.CursorIconPlugin]() {
		a.add_plugins(picking.CursorIconPlugin{})
	}
	a.add_plugins(app.HierarchyPropagatePlugin[text.TextColor, ThemedText]{
		schedule: app.post_update
	})
	a.add_plugins(app.HierarchyPropagatePlugin[text.TextFont, ThemedText]{
		schedule: app.post_update
	})
	a.add_plugins(app.HierarchyPropagatePlugin[ThemeContext, app.NoFilter]{
		schedule: app.post_update
	})
	a.add_plugins(FocusOutlinesPlugin{})
	// Text styles propagate in `UiSystems.propagate`, so fonts are up to date
	// for text measurement in `UiSystems.content`.
	a.configure_sets(app.post_update, app.propagate_set[text.TextFont]().in_set(ecs.set(ui.UiSystems.propagate)))
	a.configure_sets(app.post_update, app.propagate_set[text.TextColor]().in_set(ecs.set(ui.UiSystems.propagate)))
	a.insert_resource(picking.DefaultCursor{
		cursor: picking.EntityCursor{
			cursor: window.CursorIcon(window.SystemCursorIcon.default)
		}
	})
	a.add_systems(app.post_update, ecs.chain([
		ecs.system(UpdateTheme{}).in_set(ecs.set(ui.UiSystems.prepare)),
		ecs.system(UpdateThemedIcons{}).after(app.propagate_set[text.TextColor]()),
	]))
	a.add_observer(ecs.observer(OnChangedBackground{}))
	a.add_observer(ecs.observer(OnChangedBorder{}))
	a.add_observer(ecs.observer(OnChangedFontColor{}))
	a.add_observer(ecs.observer(OnChangedTextColor{}))
	a.add_observer(ecs.observer(OnChangedFont{}))
}

// FeathersPlugins adds everything Feathers needs: tab navigation and
// `FeathersCorePlugin` (Bevy's `FeathersPlugins` group).
pub struct FeathersPlugins {}

// build adds the plugins, skipping tab navigation when the app has it.
pub fn (p FeathersPlugins) build(mut a app.App) {
	if !a.is_plugin_added[input_focus.TabNavigationPlugin]() {
		a.add_plugins(input_focus.TabNavigationPlugin{})
	}
	a.add_plugins(FeathersCorePlugin{})
}

// ControlsPlugin registers every Feathers control (Bevy's `ControlsPlugin`
// group).
pub struct ControlsPlugin {}

// build adds the control plugins, in Bevy's order.
pub fn (p ControlsPlugin) build(mut a app.App) {
	a.add_plugins(AlphaPatternPlugin{})
	a.add_plugins(ButtonPlugin{})
	a.add_plugins(CheckboxPlugin{})
	a.add_plugins(ColorInputPlugin{})
	a.add_plugins(ColorPlanePlugin{})
	a.add_plugins(ColorSliderPlugin{})
	a.add_plugins(ColorSwatchPlugin{})
	a.add_plugins(ColorSwatchGridPlugin{})
	a.add_plugins(ColorWheelPlugin{})
	a.add_plugins(DisclosureTogglePlugin{})
	a.add_plugins(ListViewPlugin{})
	a.add_plugins(MenuPlugin{})
	a.add_plugins(NumberInputPlugin{})
	a.add_plugins(RadioPlugin{})
	a.add_plugins(ScrollbarPlugin{})
	a.add_plugins(SelectPlugin{})
	a.add_plugins(SliderPlugin{})
	a.add_plugins(TextInputPlugin{})
	a.add_plugins(ToggleSwitchPlugin{})
}
