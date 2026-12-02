module picking

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.math
import volery.pkg.window

// The plugins in an App: the mouse pointer is spawned, and window events move
// and press it. In its own file, as `pkg/sdl`'s converter test, to keep App
// generics apart from the world-only tests.

fn test_plugins_drive_the_mouse_pointer() {
	mut a := app.App.new()
	a.add_plugins(window.WindowPlugin{})
	a.add_plugins(input.InputPlugin{})
	a.add_plugins(DefaultPickingPlugins{})
	a.update()
	mut w := a.world_mut()
	pm := w.get_resource[PointerMap]() or { panic('no PointerMap') }
	mouse := pm.get_entity(pointer_mouse) or { panic('no mouse pointer') }
	win := primary_window(w) or { panic('no window') }
	w.write_message(window.WindowEvent(window.CursorMoved{
		window:   win
		position: math.vec2(10, 20)
	}))
	w.write_message(window.WindowEvent(input.MouseButtonInput{
		button: .left
		state:  .pressed
		window: win
	}))
	a.update()
	w = a.world_mut()
	loc := (w.get[PointerLocation](mouse) or { panic('none') }).location or { panic('none') }
	assert loc.position == math.vec2(10, 20)
	assert loc.target == window_target(win)
	assert (w.get[PointerPressState](mouse) or { panic('none') }).is_primary_pressed()
}
