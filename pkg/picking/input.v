module picking

import volery.pkg.app
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.math
import volery.pkg.window

// Pointer input, ported from Bevy 0.20 `bevy_picking/src/input.rs`: the mouse
// and touches become pointers, and their window events `PointerInput`
// messages. Reading `WindowEvent` keeps moves, presses and scrolls in the
// order they happened.

// PointerInputSettings turns mouse and touch pointers on or off (Bevy's
// `PointerInputSettings`).
pub struct PointerInputSettings {
pub mut:
	is_touch_enabled bool = true
	is_mouse_enabled bool = true
}

// PointerInputPlugin spawns the mouse pointer and turns mouse and touch window
// events into `PointerInput` (Bevy's `PointerInputPlugin`).
pub struct PointerInputPlugin {}

// build adds the input systems.
pub fn (p PointerInputPlugin) build(mut a app.App) {
	a.init_resource[PointerInputSettings]()
	a.add_systems(app.startup, ecs.system(SpawnMousePointer{}))
	a.add_systems(app.first, ecs.chain([ecs.system(MousePickEvents{}), ecs.system(TouchPickEvents{})]).in_set(ecs.set(PickingSystems.input)))
	a.add_systems(app.last, ecs.system(DeactivateTouchPointers{}))
}

// SpawnMousePointer spawns the mouse pointer (Bevy's `spawn_mouse_pointer`).
pub struct SpawnMousePointer {
mut:
	commands ecs.Commands
}

fn (mut s SpawnMousePointer) run() ! {
	s.commands.spawn(pointer_mouse)
}

fn window_location(w &ecs.World, win ecs.Entity, position math.Vec2) ?Location {
	rt := camera.render_target_window(win)
	t := normalize_render_target(&rt, primary_window(w))?
	return Location{
		target:   t
		position: position
	}
}

// MousePickEvents writes the mouse's `PointerInput` (Bevy's
// `mouse_pick_events`).
pub struct MousePickEvents {
mut:
	world       ecs.WorldAccess
	cursor      ecs.MessageCursor
	cursor_last math.Vec2
}

fn (mut s MousePickEvents) run() ! {
	mut w := s.world.get_mut()
	settings := w.get_resource[PointerInputSettings]() or { return }
	events := read_messages[window.WindowEvent](w, mut s.cursor)
	if !settings.is_mouse_enabled {
		return
	}
	mut out := []PointerInput{}
	for ev in events {
		match ev {
			window.CursorMoved {
				l := window_location(w, ev.window, ev.position) or { continue }
				out << PointerInput{pointer_mouse, l, PointerActionMove{ev.position - s.cursor_last}}
				s.cursor_last = ev.position
			}
			input.MouseButtonInput {
				l := window_location(w, ev.window, s.cursor_last) or { continue }
				button := match ev.button {
					.left { PointerButton.primary }
					.right { PointerButton.secondary }
					.middle { PointerButton.middle }
					else { continue }
				}
				action := if ev.state == .pressed {
					PointerAction(PointerActionPress{button})
				} else {
					PointerAction(PointerActionRelease{button})
				}
				out << PointerInput{pointer_mouse, l, action}
			}
			input.MouseWheel {
				l := window_location(w, ev.window, s.cursor_last) or { continue }
				out << PointerInput{pointer_mouse, l, PointerActionScroll{
					unit:  ev.unit
					x:     ev.x
					y:     ev.y
					phase: .moved
				}}
			}
			else {}
		}
	}
	for pi in out {
		w.write_message(pi)
	}
}

// TouchPickEvents spawns a pointer per touch and writes its `PointerInput`
// (Bevy's `touch_pick_events`).
pub struct TouchPickEvents {
mut:
	world  ecs.WorldAccess
	cursor ecs.MessageCursor
	cache  map[u64]input.TouchInput
}

fn (mut s TouchPickEvents) run() ! {
	mut w := s.world.get_mut()
	settings := w.get_resource[PointerInputSettings]() or { return }
	events := read_messages[window.WindowEvent](w, mut s.cursor)
	if !settings.is_touch_enabled {
		return
	}
	mut out := []PointerInput{}
	for ev in events {
		if ev !is input.TouchInput {
			continue
		}
		touch := ev as input.TouchInput
		pointer := pointer_touch(touch.id)
		l := window_location(w, touch.window, touch.position) or { continue }
		match touch.phase {
			.started {
				w.spawn(PointerSpawn{pointer, pointer_location(l)})
				out << PointerInput{pointer, l, PointerActionPress{.primary}}
				s.cache[touch.id] = touch
			}
			.moved {
				if last := s.cache[touch.id] {
					if last.position == touch.position && last.phase == touch.phase {
						continue
					}
					out << PointerInput{pointer, l, PointerActionMove{touch.position - last.position}}
				}
				s.cache[touch.id] = touch
			}
			.ended {
				out << PointerInput{pointer, l, PointerActionRelease{.primary}}
				s.cache.delete(touch.id)
			}
			.canceled {
				out << PointerInput{pointer, l, PointerActionCancel{}}
				s.cache.delete(touch.id)
			}
		}
	}
	for pi in out {
		w.write_message(pi)
	}
}

// PointerSpawn is a pointer with its location (Bevy's
// `(PointerId, PointerLocation)` tuple).
@[volery.ecs.Bundle]
pub struct PointerSpawn {
pub:
	id       PointerId
	location PointerLocation
}

// DeactivateTouchPointers despawns the pointers of ended touches (Bevy's
// `deactivate_touch_pointers`).
pub struct DeactivateTouchPointers {
mut:
	world  ecs.WorldAccess
	cursor ecs.MessageCursor
}

fn (mut s DeactivateTouchPointers) run() ! {
	mut w := s.world.get_mut()
	settings := w.get_resource[PointerInputSettings]() or { return }
	touches := read_messages[input.TouchInput](w, mut s.cursor)
	if !settings.is_touch_enabled {
		return
	}
	cid := w.component_id[PointerId]() or { return }
	mut despawn := []ecs.Entity{}
	for t in touches {
		if t.phase != .ended && t.phase != .canceled {
			continue
		}
		for e in w.entities_with_id(cid) {
			p := w.get[PointerId](e) or { continue }
			if id := p.get_touch_id() {
				if id == t.id && e !in despawn {
					despawn << e
				}
			}
		}
	}
	for e in despawn {
		w.despawn(e)
	}
}
