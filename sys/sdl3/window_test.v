module sdl3

// Real windows: macOS only for now (Linux runs these in the Docker
// container, T13b; Windows in CI, T13c). Windows are hidden.

fn test_metal_window_properties_and_view() {
	$if !macos {
		return
	}
	assert init(init_video), get_error()
	defer {
		quit()
	}
	assert get_current_video_driver() == 'cocoa'
	win := create_window('volery metal', 320, 240, window_metal | window_hidden | window_high_pixel_density)
	assert win != unsafe { nil }, get_error()
	defer {
		destroy_window(win)
	}
	w, h := get_window_size_in_pixels(win)
	assert w >= 320 && h >= 240
	assert get_window_id(win) != 0
	props := get_window_properties(win)
	assert get_pointer_property(props, prop_window_cocoa_window_pointer) != unsafe { nil }
	view := metal_create_view(win)
	assert view != unsafe { nil }, get_error()
	assert metal_get_layer(view) != unsafe { nil }
	metal_destroy_view(view)
}

fn test_gl_41_core_context() {
	$if !macos {
		return
	}
	assert init(init_video), get_error()
	defer {
		quit()
	}
	gl_set_attribute(.context_major_version, 4)
	gl_set_attribute(.context_minor_version, 1)
	gl_set_attribute(.context_profile_mask, gl_context_profile_core)
	gl_set_attribute(.context_flags, gl_context_forward_compatible_flag)
	gl_set_attribute(.doublebuffer, 1)
	win := create_window('volery gl', 320, 240, window_opengl | window_hidden)
	assert win != unsafe { nil }, get_error()
	defer {
		destroy_window(win)
	}
	ctx := gl_create_context(win)
	assert ctx != unsafe { nil }, get_error()
	assert gl_make_current(win, ctx)
	assert gl_get_proc_address('glClear') != unsafe { nil }
	assert gl_set_swap_interval(0)
	assert gl_swap_window(win)
	assert gl_destroy_context(ctx)
}

fn test_clipboard_round_trip_restores_the_original() {
	$if !macos {
		return
	}
	assert init(init_video), get_error()
	defer {
		quit()
	}
	original := get_clipboard_text()
	assert set_clipboard_text('volery clipboard check')
	assert has_clipboard_text()
	assert get_clipboard_text() == 'volery clipboard check'
	set_clipboard_text(original)
}

fn test_gamepad_enumeration() {
	assert init(init_gamepad), get_error()
	defer {
		quit()
	}
	ids := get_gamepads()
	assert has_gamepad() == (ids.len > 0)
	for id in ids {
		gp := open_gamepad(id)
		assert gp != unsafe { nil }, get_error()
		assert get_gamepad_name(gp) != ''
		_ = get_gamepad_axis(gp, 0)
		_ = get_gamepad_button(gp, 0)
		close_gamepad(gp)
	}
}
