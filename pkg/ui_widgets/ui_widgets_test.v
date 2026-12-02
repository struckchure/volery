module ui_widgets

import volery.pkg.app
import volery.pkg.input
import volery.pkg.input_focus

// All widget plugins build into one app and run their systems.
fn test_ui_widgets_plugins_build_and_run() {
	mut a := app.App.new()
	a.add_plugins(input.InputPlugin{})
	a.add_plugins(input_focus.InputFocusPlugin{})
	a.add_plugins(UiWidgetsPlugins{})
	a.update()
	a.update()
	w := a.world_mut()
	assert w.get_resource[DialogStack]() != none
}
