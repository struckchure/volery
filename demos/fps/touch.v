module main

import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.math
import volery.pkg.ui
import volery.pkg.window

// Touch controls, for phones, tablets and touch screens (iOS, Android and the
// web). They switch on with the first touch, so a desktop with a mouse never
// sees them:
//
//   - the left half of the screen is a floating move stick: put a thumb down
//     anywhere there and drag; past the rim you sprint;
//   - a drag on the right half looks around;
//   - the round buttons on the right fire (hold; the repeater keeps firing),
//     aim (toggles), reload, switch weapons and jump;
//   - a tap restarts after dying.
//
// Positions are logical pixels from the top left, as `input.Touches` gives
// them. SDL also turns touches into mouse clicks; while touch is active the
// mouse path is skipped, so those clicks neither grab nor fire.

enum TouchButton {
	fire
	aim
	reload
	weapon
	jump
}

// TouchButtonSpot is a button's circle: its centre's distance from the right
// and bottom edges and its diameter.
struct TouchButtonSpot {
	right  f32
	bottom f32
	size   f32
	label  string
}

const touch_buttons = [
	TouchButtonSpot{90, 110, 120, 'FIRE'},
	TouchButtonSpot{220, 90, 84, 'AIM'},
	TouchButtonSpot{70, 250, 72, 'R'},
	TouchButtonSpot{160, 220, 72, '1|2'},
	TouchButtonSpot{330, 70, 72, 'JUMP'},
]!

// stick_radius is how far a thumb moves the stick to full speed; past
// `sprint_rim` times that it sprints.
const stick_radius = f32(70)
const sprint_rim = f32(1.35)
// touch_look_scale turns a finger's movement into the mouse's units (the
// mouse sensitivity is tuned for pixels of a mouse, a finger moves less).
const touch_look_scale = f32(1.8)

struct TouchState {
mut:
	active      bool
	move_id     u64
	moving      bool
	move_origin math.Vec2
	look_id     u64
	looking     bool
	held        [5]bool
	ids         [5]u64
	aim         bool
	// The HUD's stick and buttons.
	nodes      []ecs.Entity
	stick_base ecs.Entity
	stick_knob ecs.Entity
	built      bool
}

// window_size is the primary window's logical size.
fn window_size(w &ecs.World) math.Vec2 {
	for item in w.entities_with[window.PrimaryWindow]() {
		if win := w.get[window.Window](item.entity) {
			return math.Vec2{win.width(), win.height()}
		}
	}
	return math.Vec2{1280, 720}
}

fn button_at(p math.Vec2, size math.Vec2) int {
	for i, b in touch_buttons {
		c := math.Vec2{size.x - b.right, size.y - b.bottom}
		r := b.size / 2 + 12
		if (p.x - c.x) * (p.x - c.x) + (p.y - c.y) * (p.y - c.y) <= r * r {
			return i
		}
	}
	return -1
}

// touch_controls reads the fingers. It returns none until the first touch.
fn (mut g Game) touch_controls(mut w ecs.World) ?Controls {
	touches := w.resource[input.Touches]()
	mut t := &g.touch
	if !t.active {
		if !touches.any_just_pressed() {
			return none
		}
		t.active = true
	}
	size := window_size(w)
	mut c := Controls{}
	for f in touches.iter_just_pressed() {
		if !g.grabbed {
			// The first tap starts (or resumes) the game; it is not a shot.
			g.grabbed = true
			if g.banner == 'CLICK TO PLAY' || g.banner == 'TAP TO PLAY' {
				g.banner_t = 0
			}
			continue
		}
		if g.phase != .playing {
			c.restart = true
			continue
		}
		b := button_at(f.position, size)
		if b >= 0 {
			t.held[b] = true
			t.ids[b] = f.id
			match unsafe { TouchButton(b) } {
				.fire { c.trigger = true }
				.aim { t.aim = !t.aim }
				.reload { c.reload = true }
				.weapon { c.weapon = (g.current + 1) % g.weapons.len }
				.jump { c.jump = true }
			}
		} else if f.position.x < size.x / 2 && !t.moving {
			t.moving = true
			t.move_id = f.id
			t.move_origin = f.position
		} else if !t.looking {
			t.looking = true
			t.look_id = f.id
		}
	}
	for f in touches.iter_just_released() {
		t.release(f.id)
	}
	for f in touches.iter_just_canceled() {
		t.release(f.id)
	}
	if t.moving {
		if f := touches.get_pressed(t.move_id) {
			d := f.position - t.move_origin
			len := d.length()
			v := if len > stick_radius {
				d * math.Vec2{stick_radius / len, stick_radius / len}
			} else {
				d
			}
			c.move = math.Vec2{v.x / stick_radius, -v.y / stick_radius}
			c.sprint = len > stick_radius * sprint_rim
		} else {
			t.moving = false
		}
	}
	if t.looking {
		if f := touches.get_pressed(t.look_id) {
			c.look = f.delta() * math.Vec2{touch_look_scale, touch_look_scale}
		} else {
			t.looking = false
		}
	}
	// A tap shorter than a frame still fires once, with either gun.
	c.fire = t.held[int(TouchButton.fire)] || c.trigger
	c.aim = t.aim
	return c
}

fn (mut t TouchState) release(id u64) {
	if t.moving && t.move_id == id {
		t.moving = false
	}
	if t.looking && t.look_id == id {
		t.looking = false
	}
	for i in 0 .. t.held.len {
		if t.held[i] && t.ids[i] == id {
			t.held[i] = false
		}
	}
}

// update_touch_hud shows the buttons and the stick once touch is active.
fn (mut g Game) update_touch_hud(mut w ecs.World) ! {
	mut t := &g.touch
	if !t.active {
		return
	}
	if !t.built {
		t.built = true
		for i, b in touch_buttons {
			e := w.spawn(ui.Node{
				position_type:   .absolute
				right:           ui.px(b.right - b.size / 2)
				bottom:          ui.px(b.bottom - b.size / 2)
				width:           ui.px(b.size)
				height:          ui.px(b.size)
				border:          ui.ui_rect_all(ui.px(3))
				border_radius:   ui.border_radius_all(ui.px(b.size / 2))
				justify_content: .center
				align_items:     .center
			})
			w.insert(e, ui.BackgroundColor{color.srgba(1, 1, 1, 0.12)})!
			w.insert(e, ui.border_color_all(color.srgba(1, 1, 1, 0.45)))!
			label_e := w.spawn(ui.Text{b.label})
			w.insert(label_e, ui.TextShadow{
				offset: math.Vec2{1, 1}
			})!
			w.insert(label_e, ecs.ChildOf{e})!
			t.nodes << e
			_ = i
		}
		t.stick_base = w.spawn(ui.Node{
			position_type: .absolute
			width:         ui.px(stick_radius * 2)
			height:        ui.px(stick_radius * 2)
			border:        ui.ui_rect_all(ui.px(3))
			border_radius: ui.border_radius_all(ui.px(stick_radius))
		})
		w.insert(t.stick_base, ui.border_color_all(color.srgba(1, 1, 1, 0.35)))!
		w.insert(t.stick_base, ui.BackgroundColor{color.srgba(1, 1, 1, 0.06)})!
		t.stick_knob = w.spawn(ui.Node{
			position_type: .absolute
			width:         ui.px(56)
			height:        ui.px(56)
			border_radius: ui.border_radius_all(ui.px(28))
		})
		w.insert(t.stick_knob, ui.BackgroundColor{color.srgba(1, 1, 1, 0.3)})!
	}
	for i, e in t.nodes {
		on := t.held[i] || (i == int(TouchButton.aim) && t.aim)
		w.insert(e, ui.BackgroundColor{color.srgba(1, 1, 1, if on { f32(0.35) } else { f32(0.12) })})!
	}
	// The stick shows where the thumb went down, and the knob where it is.
	vis := if t.moving { ui.Display.flex } else { ui.Display.@none }
	mut base := w.get[ui.Node](t.stick_base) or { return }
	base.display = vis
	base.left = ui.px(t.move_origin.x - stick_radius)
	base.top = ui.px(t.move_origin.y - stick_radius)
	w.insert(t.stick_base, base)!
	mut knob := w.get[ui.Node](t.stick_knob) or { return }
	knob.display = vis
	mut p := t.move_origin
	if t.moving {
		touches := w.resource[input.Touches]()
		if f := touches.get_pressed(t.move_id) {
			d := f.position - t.move_origin
			len := d.length()
			p = t.move_origin + (if len > stick_radius {
				d * math.Vec2{stick_radius / len, stick_radius / len}
			} else {
				d
			})
		}
	}
	knob.left = ui.px(p.x - 28)
	knob.top = ui.px(p.y - 28)
	w.insert(t.stick_knob, knob)!
}
