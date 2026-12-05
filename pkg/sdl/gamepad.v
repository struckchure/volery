module sdl

import time
import volery.pkg.ecs
import volery.pkg.input
import volery.internal.sdl3
import log

// Gamepads on SDL3 (Bevy's `bevy_gilrs`): SDL gamepad events become raw
// gamepad messages for `volery.input`, and rumble requests drive SDL's
// motors. Gamepads are entities, spawned on connection as gilrs does.

// GamepadEntry is one open SDL gamepad and its entity.
struct GamepadEntry {
	entity ecs.Entity
	pad    &sdl3.Gamepad = unsafe { nil }
}

// RunningRumble is one rumble effect still playing (Bevy's
// `RunningRumble`): gilrs mixes overlapping effects, SDL drives one
// low-frequency (strong) and one high-frequency (weak) value, so the
// effects are summed here.
struct RunningRumble {
	deadline time.Time
	strong   f32
	weak     f32
}

// SdlGamepads is the gamepad state shared by the runner (events) and the
// rumble system (Bevy's `GilrsGamepads` and `RunningRumbleEffects`).
@[heap]
pub struct SdlGamepads {
mut:
	by_id    map[u32]GamepadEntry
	rumbles  map[u64][]RunningRumble
	sent     map[u64][2]u16
	virtuals []sdl3.VirtualGamepad
	ready    bool
}

fn (g &SdlGamepads) entity_of(id u32) ?ecs.Entity {
	e := g.by_id[id] or { return none }
	return e.entity
}

fn (g &SdlGamepads) pad_of(entity ecs.Entity) ?&sdl3.Gamepad {
	for _, e in g.by_id {
		if e.entity == entity {
			return e.pad
		}
	}
	return none
}

// gamepad_button converts an SDL_GamepadButton (gilrs' names: back is
// Select, guide is Mode, shoulders are LeftTrigger / RightTrigger, stick
// clicks are thumbs); other SDL buttons keep their code.
pub fn gamepad_button(b int) input.GamepadButton {
	return match b {
		sdl3.gamepad_button_south { .south }
		sdl3.gamepad_button_east { .east }
		sdl3.gamepad_button_west { .west }
		sdl3.gamepad_button_north { .north }
		sdl3.gamepad_button_back { .@select }
		sdl3.gamepad_button_guide { .mode }
		sdl3.gamepad_button_start { .start }
		sdl3.gamepad_button_left_stick { .left_thumb }
		sdl3.gamepad_button_right_stick { .right_thumb }
		sdl3.gamepad_button_left_shoulder { .left_trigger }
		sdl3.gamepad_button_right_shoulder { .right_trigger }
		sdl3.gamepad_button_dpad_up { .d_pad_up }
		sdl3.gamepad_button_dpad_down { .d_pad_down }
		sdl3.gamepad_button_dpad_left { .d_pad_left }
		sdl3.gamepad_button_dpad_right { .d_pad_right }
		else { input.GamepadButton.other(u32(b)) }
	}
}

// sdl_gamepad_button is the inverse of `gamepad_button` for the buttons SDL
// has; the analog triggers (LeftTrigger2, RightTrigger2) are SDL axes.
fn sdl_gamepad_button(b input.GamepadButton) ?int {
	for i in 0 .. sdl3.gamepad_button_count {
		if gamepad_button(i) == b {
			return i
		}
	}
	return none
}

// GamepadAxisValue is an SDL axis as Bevy sees it: a stick axis or a
// trigger, which Bevy reports as a button value.
type GamepadAxisValue = input.GamepadAxis | input.GamepadButton

// gamepad_axis converts an SDL_GamepadAxis and its raw value: sticks to
// -1..1 with +Y up (SDL's +Y is down), triggers to 0..1 on LeftTrigger2 /
// RightTrigger2 as gilrs reports them.
pub fn gamepad_axis(axis int, raw i16) (GamepadAxisValue, f32) {
	v := if raw < 0 { f32(raw) / 32768 } else { f32(raw) / 32767 }
	return match axis {
		sdl3.gamepad_axis_leftx { GamepadAxisValue(input.GamepadAxis.left_stick_x), v }
		sdl3.gamepad_axis_lefty { GamepadAxisValue(input.GamepadAxis.left_stick_y), -v }
		sdl3.gamepad_axis_rightx { GamepadAxisValue(input.GamepadAxis.right_stick_x), v }
		sdl3.gamepad_axis_righty { GamepadAxisValue(input.GamepadAxis.right_stick_y), -v }
		sdl3.gamepad_axis_left_trigger { GamepadAxisValue(input.GamepadButton.left_trigger2), v }
		sdl3.gamepad_axis_right_trigger { GamepadAxisValue(input.GamepadButton.right_trigger2), v }
		else { GamepadAxisValue(input.GamepadAxis.other(u32(axis))), v }
	}
}

// apply_gamepad_event turns one SDL gamepad event into raw gamepad
// messages (Bevy's `gilrs_event_system`); false for other events.
fn (mut s SdlState) apply_gamepad_event(mut w ecs.World, ev &sdl3.Event) bool {
	mut g := s.gamepads
	t := unsafe { ev.type }
	match t {
		sdl3.event_gamepad_added {
			id := unsafe { ev.gdevice.which }
			if id in g.by_id {
				return true
			}
			pad := sdl3.open_gamepad(id)
			if pad == unsafe { nil } {
				log.warn('could not open gamepad ${id}: ${sdl3.get_error()}')
				return true
			}
			e := w.spawn_empty()
			g.by_id[id] = GamepadEntry{e, pad}
			vendor := sdl3.get_gamepad_vendor(pad)
			product := sdl3.get_gamepad_product(pad)
			conn := input.GamepadConnectionEvent.new(e, input.GamepadConnected{
				name:       sdl3.get_gamepad_name(pad)
				vendor_id:  if vendor == 0 { none } else { vendor }
				product_id: if product == 0 { none } else { product }
			})
			w.write_message(input.RawGamepadEvent(conn))
			w.write_message(conn)
		}
		sdl3.event_gamepad_removed {
			id := unsafe { ev.gdevice.which }
			entry := g.by_id[id] or { return true }
			sdl3.close_gamepad(entry.pad)
			g.by_id.delete(id)
			g.rumbles.delete(entry.entity.to_bits())
			g.sent.delete(entry.entity.to_bits())
			conn := input.GamepadConnectionEvent.new(entry.entity, input.GamepadDisconnected{})
			w.write_message(input.RawGamepadEvent(conn))
			w.write_message(conn)
		}
		sdl3.event_gamepad_button_down, sdl3.event_gamepad_button_up {
			b := unsafe { ev.gbutton }
			e := g.entity_of(b.which) or { return true }
			m := input.RawGamepadButtonChangedEvent.new(e, gamepad_button(int(b.button)),
				if b.down { f32(1) } else { f32(0) })
			w.write_message(input.RawGamepadEvent(m))
			w.write_message(m)
		}
		sdl3.event_gamepad_axis_motion {
			a := unsafe { ev.gaxis }
			e := g.entity_of(a.which) or { return true }
			kind, value := gamepad_axis(int(a.axis), a.value)
			match kind {
				input.GamepadAxis {
					m := input.RawGamepadAxisChangedEvent.new(e, kind, value)
					w.write_message(input.RawGamepadEvent(m))
					w.write_message(m)
				}
				input.GamepadButton {
					m := input.RawGamepadButtonChangedEvent.new(e, kind, value)
					w.write_message(input.RawGamepadEvent(m))
					w.write_message(m)
				}
			}
		}
		else {
			return false
		}
	}
	return true
}

// close_gamepads closes every open gamepad and virtual gamepad.
fn (mut s SdlState) close_gamepads() {
	mut g := s.gamepads
	for _, e in g.by_id {
		sdl3.close_gamepad(e.pad)
	}
	g.by_id.clear()
	g.rumbles.clear()
	g.sent.clear()
	for mut v in g.virtuals {
		v.detach()
	}
	g.virtuals.clear()
}

// rumble_strength converts a 0..1 motor value to SDL's 0..65535.
fn rumble_strength(v f32) u16 {
	c := if v < 0 {
		f32(0)
	} else if v > 1 {
		f32(1)
	} else {
		v
	}
	return u16(c * 65535)
}

// PlayRumble plays `GamepadRumbleRequest`s (Bevy's `play_gilrs_rumble`, in
// `PostUpdate`): expired effects are dropped, `Stop` clears a gamepad's
// effects, `Add` starts one until its deadline, and each gamepad's motors
// get the clamped sum of its running effects for as long as the longest
// one lasts.
pub struct PlayRumble {
	gamepads voidptr
mut:
	requests ecs.MessageReader[input.GamepadRumbleRequest]
}

pub fn (mut s PlayRumble) run() ! {
	mut g := unsafe { &SdlGamepads(s.gamepads) }
	g.play(s.requests.read(), time.now())
}

// play applies rumble requests at time `now` (see `PlayRumble`).
fn (mut g SdlGamepads) play(requests []input.GamepadRumbleRequest, now time.Time) {
	mut touched := map[u64]bool{}
	for key, list in g.rumbles {
		kept := list.filter(it.deadline >= now)
		if kept.len != list.len {
			touched[key] = true
		}
		g.rumbles[key] = kept
	}
	for r in requests {
		e := r.gamepad()
		if !g.ready || g.pad_of(e) == none {
			log.warn("Tried to handle rumble request ${e} but it doesn't exist!")
			continue
		}
		key := e.to_bits()
		touched[key] = true
		match r {
			input.GamepadRumbleStop {
				g.rumbles[key] = []
			}
			input.GamepadRumbleAdd {
				g.rumbles[key] << RunningRumble{
					deadline: now.add(r.duration)
					strong:   r.intensity.strong_motor
					weak:     r.intensity.weak_motor
				}
			}
		}
	}
	for key, _ in touched {
		pad := g.pad_of(ecs.Entity.from_bits(key)) or { continue }
		list := g.rumbles[key] or { []RunningRumble{} }
		mut strong := f32(0)
		mut weak := f32(0)
		mut last := now
		for r in list {
			strong += r.strong
			weak += r.weak
			if r.deadline > last {
				last = r.deadline
			}
		}
		low := rumble_strength(strong)
		high := rumble_strength(weak)
		ms := u32((last - now).milliseconds())
		if !sdl3.rumble_gamepad(pad, low, high, if low == 0 && high == 0 { u32(0) } else { ms }) {
			log.debug('gamepad ${ecs.Entity.from_bits(key)} does not support rumble')
		}
		g.sent[key] = [low, high]!
		if list.len == 0 {
			g.rumbles.delete(key)
		}
	}
}

// ScriptGamepadConnect plugs in a virtual gamepad (the next index, from 0).
pub struct ScriptGamepadConnect {
pub:
	name string = 'Volery virtual gamepad'
}

// ScriptGamepadDisconnect unplugs virtual gamepad `pad`.
pub struct ScriptGamepadDisconnect {
pub:
	pad int
}

// ScriptGamepadButton presses or releases a button of virtual gamepad
// `pad`; LeftTrigger2 / RightTrigger2 move the analog triggers fully.
pub struct ScriptGamepadButton {
pub:
	pad    int
	button input.GamepadButton
	down   bool
}

// ScriptGamepadAxis sets a stick axis (-1..1, +Y up) or an analog trigger
// (LeftTrigger2 / RightTrigger2, 0..1) of virtual gamepad `pad`.
pub struct ScriptGamepadAxis {
pub:
	pad   int
	input input.GamepadInput
	value f32
}

// trigger_raw is a 0..1 trigger as a virtual joystick axis: SDL maps a
// joystick's full -32768..32767 range onto a gamepad trigger's 0..1.
fn trigger_raw(v f32) i16 {
	c := if v < 0 {
		f32(0)
	} else if v > 1 {
		f32(1)
	} else {
		v
	}
	return i16(int(c * 65535) - 32768)
}

fn axis_raw(v f32) i16 {
	c := if v < -1 {
		f32(-1)
	} else if v > 1 {
		f32(1)
	} else {
		v
	}
	return if c < 0 { i16(c * 32768) } else { i16(c * 32767) }
}

// apply_gamepad_script drives the virtual gamepads; SDL reports the changes
// as ordinary gamepad events when it next polls.
fn (mut s SdlState) apply_gamepad_script(ev ScriptEvent) {
	mut g := s.gamepads
	match ev {
		ScriptGamepadConnect {
			if v := sdl3.attach_virtual_gamepad(ev.name, 0x5652, 0x0001) {
				g.virtuals << v
			} else {
				log.warn('could not attach a virtual gamepad: ${sdl3.get_error()}')
			}
		}
		ScriptGamepadDisconnect {
			if ev.pad >= 0 && ev.pad < g.virtuals.len {
				g.virtuals[ev.pad].detach()
			}
		}
		ScriptGamepadButton {
			if ev.pad < 0 || ev.pad >= g.virtuals.len {
				return
			}
			v := g.virtuals[ev.pad]
			match ev.button {
				.left_trigger2 {
					v.set_axis(sdl3.gamepad_axis_left_trigger, trigger_raw(if ev.down {
						f32(1)
					} else {
						f32(0)
					}))
				}
				.right_trigger2 {
					v.set_axis(sdl3.gamepad_axis_right_trigger, trigger_raw(if ev.down {
						f32(1)
					} else {
						f32(0)
					}))
				}
				else {
					if b := sdl_gamepad_button(ev.button) {
						v.set_button(b, ev.down)
					}
				}
			}
		}
		ScriptGamepadAxis {
			if ev.pad < 0 || ev.pad >= g.virtuals.len {
				return
			}
			v := g.virtuals[ev.pad]
			match ev.input {
				input.GamepadAxis {
					match ev.input {
						.left_stick_x { v.set_axis(sdl3.gamepad_axis_leftx, axis_raw(ev.value)) }
						.left_stick_y { v.set_axis(sdl3.gamepad_axis_lefty, axis_raw(-ev.value)) }
						.right_stick_x { v.set_axis(sdl3.gamepad_axis_rightx, axis_raw(ev.value)) }
						.right_stick_y { v.set_axis(sdl3.gamepad_axis_righty, axis_raw(-ev.value)) }
						else {}
					}
				}
				input.GamepadButton {
					if ev.input == .left_trigger2 {
						v.set_axis(sdl3.gamepad_axis_left_trigger, trigger_raw(ev.value))
					} else if ev.input == .right_trigger2 {
						v.set_axis(sdl3.gamepad_axis_right_trigger, trigger_raw(ev.value))
					}
				}
			}
		}
		else {}
	}
}

// virtual_rumble returns the last rumble virtual gamepad `pad` received
// (low, high, call count), for tests.
pub fn (g &SdlGamepads) virtual_rumble(pad int) (u16, u16, int) {
	if pad < 0 || pad >= g.virtuals.len {
		return 0, 0, -1
	}
	return g.virtuals[pad].rumble()
}
