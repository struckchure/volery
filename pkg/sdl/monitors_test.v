module sdl

import volery.pkg.app
import volery.pkg.ecs
import volery.internal.sdl3
import volery.pkg.input
import volery.pkg.math
import volery.pkg.window

// Monitors on SDL's dummy video driver, which reports one display.

fn scripted_app(frames int) &app.App {
	mut a := app.App.new()
	a.add_plugins(window.WindowPlugin{})
	a.add_plugins(input.InputPlugin{})
	a.add_plugins(SdlPlugin{
		script: ScriptedInput{
			exit_after: frames
		}
	})
	return a
}

fn test_monitors_are_entities_and_windows_link_to_them() {
	mut a := scripted_app(3)
	assert a.run().is_success()
	mut w := a.world_mut()
	monitors := w.entities_with[window.Monitor]()
	assert monitors.len >= 1
	primaries := w.entities_with[window.PrimaryMonitor]()
	assert primaries.len == 1
	m := w.get[window.Monitor](primaries[0].entity) or { panic('no monitor') }
	assert m.physical_width > 0 && m.physical_height > 0
	assert m.scale_factor > 0
	wins := w.entities_with[window.PrimaryWindow]()
	assert wins.len == 1
	on := w.get[window.OnMonitor](wins[0].entity) or { panic('window has no OnMonitor') }
	assert on.monitor == primaries[0].entity
	has := w.get[window.HasWindows](primaries[0].entity) or { panic('monitor has no HasWindows') }
	assert wins[0].entity in has.entities
}

fn test_video_mode_is_physical() {
	mode := sdl3.DisplayMode{
		w:                        1512
		h:                        982
		pixel_density:            2
		refresh_rate:             120
		refresh_rate_numerator:   120000
		refresh_rate_denominator: 1001
		format:                   0x16362004 // SDL_PIXELFORMAT_ARGB8888: 32 bits
	}
	v := video_mode(mode)
	assert v.physical_size == math.UVec2{3024, 1964}
	assert v.refresh_rate_millihertz == 119880
	assert v.bit_depth == 32
	plain := sdl3.DisplayMode{
		w:            800
		h:            600
		refresh_rate: 60
	}
	p := video_mode(plain)
	assert p.physical_size == math.UVec2{800, 600}
	assert p.refresh_rate_millihertz == 60000
}

fn test_select_display_and_removed_monitors() {
	sdl3.set_hint('SDL_VIDEO_DRIVER', 'dummy')
	assert sdl3.init(sdl3.init_video | sdl3.init_events)
	defer {
		sdl3.quit()
	}
	mut w := ecs.World.new()
	mut s := &SdlState{
		video: true
	}
	s.create_monitors(mut w)
	assert s.monitors.len >= 1
	first := s.monitors[0]
	assert s.select_display(window.MonitorIndex{0}, 0)? == first.id
	assert s.select_display(window.MonitorIndex{99}, 0) == none
	assert s.select_display(window.MonitorEntity{first.entity}, 0)? == first.id
	assert s.select_display(window.MonitorPrimary{}, 0)? == sdl3.get_primary_display()
	assert s.select_display(window.MonitorCurrent{}, 0) == none
	assert s.select_display(window.MonitorCurrent{}, 7)? == 7
	// A display that went away: its monitor is despawned, its windows stay.
	gone := w.spawn(window.Monitor{})
	win := w.spawn(window.Window{})
	w.insert(win, window.OnMonitor{gone})!
	s.monitors << MonitorEntry{0x7fff_0000, gone}
	s.monitors_dirty = true
	s.create_monitors(mut w)
	assert !w.contains(gone)
	assert w.contains(win)
	assert s.monitors.len == 1
	// Rescanning without changes spawns nothing new.
	before := w.entities_with[window.Monitor]().len
	s.monitors_dirty = true
	s.create_monitors(mut w)
	assert w.entities_with[window.Monitor]().len == before
}
