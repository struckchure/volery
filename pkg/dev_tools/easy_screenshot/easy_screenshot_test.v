module easy_screenshot

import volery.pkg.app
import volery.pkg.input
import volery.pkg.render
import volery.pkg.window

fn test_name() {
	assert screenshot_name('My game', 1733400000123, .png) == 'My game-1733400000123.png'
	assert ScreenshotFormat.jpeg.extension() == 'jpg'
}

struct ShotRow {
	shot &render.Screenshot
}

fn test_key_takes_a_screenshot() {
	mut a := app.App.new()
	a.add_plugins(input.InputPlugin{})
	a.add_plugins(EasyScreenshotPlugin{})
	mut w := a.world_mut()
	win := w.spawn(window.Window{
		title: 'shot'
	})
	w.insert(win, window.PrimaryWindow{}) or { panic(err) }
	a.update()
	mut q := w.query[ShotRow]()
	assert q.count(w) == 0
	w.write_message(input.KeyboardInput{
		key_code:    .print_screen
		logical_key: input.Key.character('p')
		state:       .pressed
	})
	a.update()
	mut paths := []string{}
	for r in q.iter(w) {
		paths << r.shot.path
	}
	assert paths.len == 1
	assert paths[0].starts_with('shot-') && paths[0].ends_with('.png')
}
