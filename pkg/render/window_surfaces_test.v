module render

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.window

// Per-window surfaces (Phase 12 T12c) on the dummy backend with GL-style
// surfaces, which need no native glue.

@[heap]
struct GlCalls {
mut:
	current   []u64
	intervals []int
	swaps     []u64
}

fn gl_window(mut calls GlCalls, bits u64, width int, height int) ExtractedWindow {
	return ExtractedWindow{
		entity:  ecs.Entity.from_bits(bits)
		handles: window.GlSurface{
			swap:              fn [mut calls, bits] () {
				calls.swaps << bits
			}
			make_current:      fn [mut calls, bits] () {
				calls.current << bits
			}
			set_swap_interval: fn [mut calls] (interval int) {
				calls.intervals << interval
			}
		}
		width:   width
		height:  height
	}
}

fn test_surfaces_follow_windows_and_the_device_ends_with_the_last() {
	mut a := app.App.new()
	a.add_plugins(RenderPlugin{})
	mut ctx := context()
	ctx.init_headless() or { panic(err) }
	mut calls := &GlCalls{}
	one := gl_window(mut calls, 1, 100, 50)
	two := gl_window(mut calls, 2, 30, 20)
	ctx.device.surface = one.handles
	ctx.device.window_entity = one.entity
	ctx.device.ensure_surface(one)!
	ctx.device.ensure_surface(two)!
	assert ctx.device.surfaces.len == 2
	// A resize reaches only that window's surface.
	ctx.device.ensure_surface(gl_window(mut calls, 2, 60, 40))!
	assert ctx.device.surfaces[u64(2)]!.width == 60
	assert ctx.device.surfaces[u64(1)]!.width == 100
	// The owner closes while window 2 stays: 2 becomes the owner.
	window.prepare_surface_destruction(one.entity)
	assert ctx.device.ready
	assert ctx.device.window_entity == two.entity
	assert ctx.device.width == 60
	// An unknown window changes nothing.
	window.prepare_surface_destruction(ecs.Entity.from_bits(99))
	assert ctx.device.ready && ctx.device.surfaces.len == 1
	// The last window going shuts the device down.
	ctx.windows = []
	ctx.reconcile_device_window()
	assert !ctx.device.ready
	assert ctx.device.surfaces.len == 0
}

fn test_gl_windows_are_made_current_and_only_one_waits_for_vsync() {
	mut a := app.App.new()
	a.add_plugins(RenderPlugin{})
	mut ctx := context()
	ctx.init_headless() or { panic(err) }
	mut calls := &GlCalls{}
	one := gl_window(mut calls, 1, 8, 8)
	two := gl_window(mut calls, 2, 8, 8)
	ctx.device.surface = one.handles
	ctx.device.window_entity = one.entity
	ctx.device.ensure_surface(one)!
	ctx.device.ensure_surface(two)!
	sc := ctx.device.swapchain(two)
	assert sc.width == 8
	assert calls.current == [u64(2)]
	ctx.device.present(one, false)
	ctx.device.present(two, true)
	assert calls.swaps == [u64(1), 2]
	assert calls.intervals == [0, 1]
	assert calls.current == [u64(2), 1, 2]
	assert wants_vsync(.auto_vsync) && wants_vsync(.fifo)
	assert !wants_vsync(.auto_no_vsync) && !wants_vsync(.immediate)
	ctx.shutdown()
}

fn test_screenshots_go_to_their_window() {
	mut a := app.App.new()
	a.add_plugins(RenderPlugin{})
	mut ctx := context()
	ctx.pending_screenshots << 'primary.png'
	ctx.pending_window_screenshots[u64(2)] = ['second.png']
	assert ctx.take_screenshot_paths(ecs.Entity.from_bits(2), false) == ['second.png']
	assert ctx.take_screenshot_paths(ecs.Entity.from_bits(1), true) == ['primary.png']
	assert ctx.take_screenshot_paths(ecs.Entity.from_bits(1), true).len == 0
	mut calls := &GlCalls{}
	second := gl_window(mut calls, 2, 1, 1)
	first := gl_window(mut calls, 1, 1, 1)
	// Without `PrimaryWindow` the first window is primary.
	assert primary_window([second, first]) == second.entity
	assert primary_window([first, ExtractedWindow{
		...second
		primary: true
	}]) == second.entity
}
