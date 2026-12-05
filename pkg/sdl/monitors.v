module sdl

import math as stdmath
import volery.pkg.ecs
import volery.internal.sdl3
import volery.pkg.math
import volery.pkg.window
import log

// Monitors as entities (Bevy's `create_monitors` and `WinitMonitors`), and
// the selections that name a monitor or a video mode.

// MonitorEntry is one display the runner knows, in discovery order (the
// order `MonitorIndex` counts in, as Bevy's `WinitMonitors`).
struct MonitorEntry {
	id     u32
	entity ecs.Entity
}

// monitor_info reads a display into a `Monitor`. Sizes and positions are
// physical pixels: SDL reports screen coordinates and a pixel density. The
// scale factor is content scale × pixel density, as winit's (2 on a
// Retina display, where SDL's content scale alone is 1).
pub fn monitor_info(id u32) window.Monitor {
	mut density := f32(1)
	mut refresh := ?u32(none)
	if m := sdl3.get_desktop_display_mode(id) {
		if m.pixel_density > 0 {
			density = m.pixel_density
		}
		mhz := m.refresh_millihertz()
		if mhz > 0 {
			refresh = mhz
		}
	}
	mut x, mut y, mut w, mut h := 0, 0, 0, 0
	if bx, by, bw, bh := sdl3.get_display_bounds(id) {
		x, y, w, h = bx, by, bw, bh
	}
	scale := sdl3.get_display_content_scale(id)
	return window.Monitor{
		name:                    sdl3.get_display_name(id)
		physical_width:          physical(w, density)
		physical_height:         physical(h, density)
		physical_position:       math.IVec2{int(physical(x, density)), int(physical(y, density))}
		refresh_rate_millihertz: refresh
		scale_factor:            f64(if scale > 0 { scale } else { f32(1) }) * f64(density)
		video_modes:             sdl3.get_fullscreen_display_modes(id).map(video_mode(it))
	}
}

fn physical(v int, density f32) u32 {
	if v <= 0 {
		return 0
	}
	return u32(stdmath.round(f64(v) * f64(density)))
}

// video_mode converts an SDL display mode (Bevy's `VideoMode` from winit's).
pub fn video_mode(m sdl3.DisplayMode) window.VideoMode {
	d := if m.pixel_density > 0 { m.pixel_density } else { f32(1) }
	return window.VideoMode{
		physical_size:           math.UVec2{physical(m.w, d), physical(m.h, d)}
		bit_depth:               sdl3.bits_per_pixel(m.format)
		refresh_rate_millihertz: m.refresh_millihertz()
	}
}

// create_monitors spawns a `Monitor` entity for each new display and
// despawns those of removed displays, keeping their windows (Bevy's
// `create_monitors`). It runs at start and after display events.
fn (mut s SdlState) create_monitors(mut w ecs.World) {
	if !s.video || !s.monitors_dirty {
		return
	}
	s.monitors_dirty = false
	ids := sdl3.get_displays()
	primary := sdl3.get_primary_display()
	mut kept := []MonitorEntry{cap: s.monitors.len}
	for m in s.monitors {
		if m.id in ids {
			kept << m
			continue
		}
		log.info('Monitor removed ${m.entity}')
		w.remove[window.HasWindows](m.entity) or {}
		w.despawn(m.entity)
	}
	s.monitors = kept
	for id in ids {
		if s.monitors.any(it.id == id) {
			continue
		}
		e := w.spawn(monitor_info(id))
		if id == primary {
			w.insert(e, window.PrimaryMonitor{}) or {}
		}
		s.monitors << MonitorEntry{id, e}
	}
}

// monitor_entity returns the entity of a display.
fn (s &SdlState) monitor_entity(id u32) ?ecs.Entity {
	for m in s.monitors {
		if m.id == id {
			return m.entity
		}
	}
	return none
}

// select_display resolves a `MonitorSelection` to a display id (Bevy's
// `select_monitor`); `current` is the window's display, 0 before it exists.
fn (s &SdlState) select_display(sel window.MonitorSelection, current u32) ?u32 {
	match sel {
		window.MonitorCurrent {
			if current == 0 {
				log.warn("Can't select current monitor on window creation or cannot find current monitor!")
				return none
			}
			return current
		}
		window.MonitorPrimary {
			p := sdl3.get_primary_display()
			return if p == 0 { none } else { p }
		}
		window.MonitorIndex {
			if sel.index >= 0 && sel.index < s.monitors.len {
				return s.monitors[sel.index].id
			}
			return none
		}
		window.MonitorEntity {
			for m in s.monitors {
				if m.entity == sel.entity {
					return m.id
				}
			}
			return none
		}
	}
}

// select_video_mode finds the display mode an exclusive fullscreen request
// names (Bevy's `get_selected_videomode`): the current mode's size and
// refresh rate with the best bit depth, or an exact match of a specific
// `VideoMode`.
fn select_video_mode(id u32, sel window.VideoModeSelection) ?sdl3.DisplayMode {
	modes := sdl3.get_fullscreen_display_modes(id)
	match sel {
		window.VideoModeCurrent {
			cur := sdl3.get_current_display_mode(id)?
			want := video_mode(cur)
			for m in modes {
				v := video_mode(m)
				if v.physical_size == want.physical_size
					&& v.refresh_rate_millihertz == want.refresh_rate_millihertz {
					return m
				}
			}
			return none
		}
		window.VideoMode {
			for m in modes {
				if video_mode(m) == sel {
					return m
				}
			}
			return none
		}
	}
}

// apply_mode puts a window into its `WindowMode`. A fullscreen mode on a
// monitor first moves the window there; an exclusive mode without a
// matching video mode falls back to borderless fullscreen with a warning,
// as Bevy's `resolve_exclusive_fullscreen` does.
fn (s &SdlState) apply_mode(h &sdl3.Window, mode window.WindowMode) {
	match mode {
		window.Windowed {
			sdl3.set_window_fullscreen(h, false)
		}
		window.BorderlessFullscreen {
			s.move_to_display(h, mode.monitor)
			sdl3.set_window_fullscreen_mode(h, none)
			sdl3.set_window_fullscreen(h, true)
		}
		window.Fullscreen {
			id := s.move_to_display(h, mode.monitor)
			mut dm := ?sdl3.DisplayMode(none)
			if id != 0 {
				dm = select_video_mode(id, mode.video_mode)
			}
			if dm == none {
				log.warn('no matching video mode for exclusive fullscreen; using borderless fullscreen')
			}
			sdl3.set_window_fullscreen_mode(h, dm)
			sdl3.set_window_fullscreen(h, true)
		}
	}
}

// move_to_display centres the window on the selected display when it is
// not already there, returning the display id (0 if none resolves).
fn (s &SdlState) move_to_display(h &sdl3.Window, sel window.MonitorSelection) u32 {
	current := sdl3.get_display_for_window(h)
	id := s.select_display(sel, current) or { return current }
	if id != current {
		p := sdl3.windowpos_centered_display(id)
		sdl3.set_window_position(h, p, p)
	}
	return id
}

// centered_position is the SDL position for `WindowPositionCentered`.
fn (s &SdlState) centered_position(h &sdl3.Window, sel window.MonitorSelection) int {
	current := if h == unsafe { nil } { u32(0) } else { sdl3.get_display_for_window(h) }
	if sel is window.MonitorCurrent && current == 0 {
		return sdl3.windowpos_centered
	}
	id := s.select_display(sel, current) or { return sdl3.windowpos_centered }
	return sdl3.windowpos_centered_display(id)
}

// update_on_monitor keeps the window's `OnMonitor` link to the display it
// is on (Bevy's `changed_windows` monitor relationship).
fn (s &SdlState) update_on_monitor(mut w ecs.World, e ecs.Entity, mut nw NativeWindow) {
	d := sdl3.get_display_for_window(nw.win)
	if d == nw.display {
		return
	}
	nw.display = d
	if m := s.monitor_entity(d) {
		w.insert(e, window.OnMonitor{m}) or {}
	} else {
		w.remove[window.OnMonitor](e) or {}
	}
}
