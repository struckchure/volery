module sdl

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.math
import volery.pkg.window

// Window extras (Phase 12 T12d) through the runner on SDL's dummy driver.

struct Extras {
mut:
	physical_before u32
	physical_after  u32
	logical_after   f32
	scale_events    []f64
	drag_cleared    bool
}

struct WindowView {
mut:
	w &window.Window
}

struct ExtrasSteps {
mut:
	frame   int
	seen    ecs.ResMut[Extras]
	windows ecs.Query[WindowView]
	scaled  ecs.MessageReader[window.WindowScaleFactorChanged]
}

fn (mut s ExtrasSteps) run() ! {
	s.frame++
	mut item := s.windows.single_mut() or { return }
	mut seen := s.seen.get_mut()
	for m in s.scaled.read() {
		seen.scale_events << m.scale_factor
	}
	match s.frame {
		2 {
			seen.physical_before = item.w.resolution.physical_width()
			item.w.resolution.set_scale_factor_override(f32(2))
			item.w.start_drag_move()
			item.w.start_drag_resize(math.CompassOctant.south_east)
		}
		4 {
			seen.physical_after = item.w.resolution.physical_width()
			seen.logical_after = item.w.resolution.width()
			seen.drag_cleared = !item.w.internal.drag_move_request
				&& item.w.internal.drag_resize_request == none
		}
		else {}
	}
}

fn test_scale_factor_override_keeps_physical_size_and_drag_requests_clear() {
	mut a := app.App.new()
	a.add_plugins(window.WindowPlugin{
		primary_window: window.Window{
			resolution: window.WindowResolution.new(800, 600)
		}
	})
	a.add_plugins(input.InputPlugin{})
	a.add_plugins(SdlPlugin{
		script: ScriptedInput{
			exit_after: 6
		}
	})
	a.init_resource[Extras]()
	a.add_systems(app.update, ecs.system(ExtrasSteps{}))
	assert a.run().is_success()
	seen := a.world().resource[Extras]()
	assert seen.physical_before > 0
	assert seen.physical_after == seen.physical_before
	assert seen.logical_after == f32(seen.physical_before) / 2
	assert seen.scale_events == [f64(2)]
	assert seen.drag_cleared
}
