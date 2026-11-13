module render

import volery.app
import volery.window

// Render plugin tests without a GPU: the sub-app, its schedule and window
// extraction.

fn test_render_sub_app_extracts_windows() {
	mut a := app.App.new()
	a.add_plugins(RenderPlugin{})
	mut w := a.world_mut()
	w.spawn(window.Window{})
	a.update()
	assert a.get_sub_app(render_app) != none
	// No `WindowSurface` yet (no backend in this test): nothing to present.
	assert context().windows.len == 0
}
