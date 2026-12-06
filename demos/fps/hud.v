module main

import math as stdmath
import volery.pkg.asset
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.text
import volery.pkg.math
import volery.pkg.time as vtime
import volery.pkg.ui

const controls_help = 'Move  WASD
Sprint  Shift
Jump  Space
Fire  Left click
Aim  Right click
Reload  R
Weapons  1 - 2
Release mouse  Esc
Restart  Enter'

// Hud holds the HUD's entities, so UpdateHud can rewrite them.
struct Hud {
mut:
	info       ecs.Entity
	fps        ecs.Entity
	ammo       ecs.Entity
	reserve    ecs.Entity
	weapon     ecs.Entity
	health     ecs.Entity
	health_bar ecs.Entity
	banner     ecs.Entity
	sub        ecs.Entity
	vignette   ecs.Entity
	cross      []ecs.Entity
	help       ecs.Entity
	// touch_layout: the HUD has moved out of the touch buttons' way.
	touch_layout bool
	fps_avg      f32 = 60
}

// hud_inset keeps the HUD clear of a phone's notch and rounded corners in
// landscape (the safe area is not read from the OS yet).
fn hud_inset() f32 {
	$if ios || android {
		return 44
	}
	return 0
}

fn absolute(top ?f32, left ?f32, right ?f32, bottom ?f32) ui.Node {
	mut n := ui.Node{
		position_type: .absolute
	}
	if v := top {
		n.top = ui.px(v)
	}
	if v := left {
		n.left = ui.px(v + hud_inset())
	}
	if v := right {
		n.right = ui.px(v + hud_inset())
	}
	if v := bottom {
		n.bottom = ui.px(v)
	}
	return n
}

fn label(mut w ecs.World, font text.FontSource, s string, size f32, c color.Color, node ui.Node) !ecs.Entity {
	e := w.spawn(ui.Text{s})
	w.insert(e, text.TextFont{
		font:      font
		font_size: text.FontSize.px(size)
	})!
	w.insert(e, text.TextColor{c})!
	w.insert(e, ui.TextShadow{
		offset: math.Vec2{2, 2}
	})!
	w.insert(e, node)!
	return e
}

fn span(mut w ecs.World, parent ecs.Entity, font text.FontSource, s string, size f32, c color.Color) !ecs.Entity {
	e := w.spawn(text.TextSpan{s})
	w.insert(e, text.TextFont{
		font:      font
		font_size: text.FontSize.px(size)
	})!
	w.insert(e, text.TextColor{c})!
	w.insert(e, ecs.ChildOf{parent})!
	return e
}

fn panel(mut w ecs.World, node ui.Node, c color.Color) !ecs.Entity {
	e := w.spawn(node)
	w.insert(e, ui.BackgroundColor{c})!
	return e
}

struct SetupHud {
mut:
	world ecs.WorldAccess
}

fn (mut s SetupHud) run() ! {
	mut w := s.world.get_mut()
	font := text.font(w.resource[asset.AssetServer]().load[text.Font]('fonts/FiraSans-Bold.ttf'))
	white := color.srgb(1, 1, 1)
	soft := color.srgba(1, 1, 1, 0.8)
	mut h := Hud{}
	// A red veil when the zombies hit you; drawn first, under the rest.
	h.vignette = panel(mut w, ui.Node{
		position_type: .absolute
		width:         ui.percent(100)
		height:        ui.percent(100)
	}, color.srgba(0.6, 0, 0, 0))!
	h.info = label(mut w, font, 'WAVE 0', 26, white, absolute(16, 20, none, none))!
	h.fps = label(mut w, font, '', 15, color.srgb(0.45, 1, 0.45), absolute(52, 20, none,
		none))!
	h.help = label(mut w, font, controls_help, 15, soft, ui.Node{
		position_type: .absolute
		top:           ui.px(16)
		right:         ui.px(20 + hud_inset())
	})!
	// Health, bottom left.
	h.health = label(mut w, font, '100', 34, white, absolute(none, 20, none, 40))!
	bar := panel(mut w, ui.Node{
		position_type: .absolute
		left:          ui.px(20 + hud_inset())
		bottom:        ui.px(24)
		width:         ui.px(240)
		height:        ui.px(12)
	}, color.srgba(0, 0, 0, 0.45))!
	h.health_bar = panel(mut w, ui.Node{
		width:  ui.percent(100)
		height: ui.percent(100)
	}, color.srgb(0.35, 0.85, 0.35))!
	w.insert(h.health_bar, ecs.ChildOf{bar})!
	// Ammo, bottom right: "24 / 90" as in the video.
	h.ammo = label(mut w, font, '30', 60, white, absolute(none, none, 30, 34))!
	h.reserve = span(mut w, h.ammo, font, ' / 150', 26, soft)!
	h.weapon = label(mut w, font, 'REPEATER', 16, soft, absolute(none, none, 32, 18))!
	// Centre banner and its subtitle.
	h.banner = label(mut w, font, '', 64, white, ui.Node{
		position_type: .absolute
		top:           ui.percent(26)
		width:         ui.percent(100)
	})!
	w.insert(h.banner, text.TextLayout.justify(.center))!
	h.sub = label(mut w, font, '', 22, soft, ui.Node{
		position_type: .absolute
		top:           ui.percent(38)
		width:         ui.percent(100)
	})!
	w.insert(h.sub, text.TextLayout.justify(.center))!
	// Crosshair: four bars around the centre.
	for _ in 0 .. 4 {
		h.cross << panel(mut w, ui.Node{
			position_type: .absolute
			left:          ui.percent(50)
			top:           ui.percent(50)
		}, color.srgba(1, 1, 1, 0.9))!
	}
	w.insert_resource(h)
}

struct UpdateHud {
mut:
	world ecs.WorldAccess
}

fn (mut s UpdateHud) run() ! {
	mut w := s.world.get_mut()
	g := w.resource[Game]()
	mut h := w.resource_ptr[Hud]()
	dt := w.resource[vtime.Time[vtime.Empty]]().delta_secs()
	if dt > 0 {
		h.fps_avg = h.fps_avg * 0.95 + (1 / dt) * 0.05
	}
	wp := g.weapons[g.current]
	alive := g.zombies.filter(it.state == .walking || it.state == .attacking).len
	set_text(mut w, h.info, 'WAVE ${g.wave}    KILLS ${g.kills}    SCORE ${g.score}')
	acc := if g.shots > 0 { 100 * g.hits / g.shots } else { 0 }
	set_text(mut w, h.fps, 'FPS ${int(h.fps_avg)}    zombies ${alive}    accuracy ${acc}%')
	set_text(mut w, h.health, '${int(stdmath.ceil(g.player.health))}')
	set_text(mut w, h.ammo, '${wp.ammo}')
	set_span(mut w, h.reserve, ' / ${wp.reserve}')
	set_text(mut w, h.weapon, if g.reloading > 0 { 'RELOADING...' } else { wp.name })
	low := wp.ammo <= wp.magazine / 4
	set_color(mut w, h.ammo, if low { color.srgb(1, 0.35, 0.3) } else { color.srgb(1, 1, 1) })
	hp := g.player.health / 100
	if mut n := w.get_mut[ui.Node](h.health_bar) {
		want := ui.percent(hp * 100)
		if n.get().width != want {
			n.get_mut().width = want
		}
	}
	set_background(mut w, h.health_bar, if hp > 0.5 {
		color.srgb(0.35, 0.85, 0.35)
	} else if hp > 0.25 {
		color.srgb(0.95, 0.75, 0.2)
	} else {
		color.srgb(0.95, 0.25, 0.2)
	})
	// Low health pulses the veil.
	pulse := if hp < 0.3 && g.phase == .playing {
		f32(0.12 + 0.08 * stdmath.sin(g.time * 6))
	} else {
		f32(0)
	}
	set_background(mut w, h.vignette, color.srgba(0.6, 0, 0, g.hurt * 0.35 + pulse +
		if g.phase == .dead { f32(0.35) } else { f32(0) }))
	mut banner := ''
	mut sub := ''
	if g.phase == .dead {
		banner = 'YOU DIED'
		again := if g.touch.active { 'Tap' } else { 'Press Enter' }
		sub = 'Wave ${g.wave}, ${g.kills} kills, ${g.score} points. ${again} to try again.'
	} else if g.banner_t > 0 {
		banner = g.banner
		if g.banner in ['CLICK TO PLAY', 'TAP TO PLAY'] {
			sub = 'Survive the waves. Headshots score more.'
		}
	} else if !g.grabbed && !g.autopilot && g.time > 1 {
		banner = 'PAUSED'
		sub = if g.touch.active { 'Tap to play' } else { 'Click to play' }
	}
	if g.viewtest {
		banner, sub = '', ''
	}
	set_text(mut w, h.banner, banner)
	if g.touch.active && !h.touch_layout {
		// The keyboard help would sit under the touch buttons, and the ammo
		// count under FIRE: help goes, ammo moves to the top right.
		h.touch_layout = true
		set_text(mut w, h.help, '')
		w.insert(h.ammo, absolute(10, none, 30, none)) or {}
		w.insert(h.weapon, absolute(84, none, 32, none)) or {}
	}
	set_text(mut w, h.sub, sub)
	// The crosshair opens with movement and recoil, and turns red on a hit.
	// Aiming down the sights tightens it to a short, close cross.
	aiming := g.aim > 0.5
	gap := f32(6) + g.player.moving * 14 + g.recoil * 300 + if aiming {
		f32(-3)
	} else {
		f32(4)
	}
	cross := if g.hit_marker > 0 {
		color.srgb(1, 0.2, 0.15)
	} else if aiming {
		// Vivid green, so it reads against the pavement, the sky and the grass.
		color.srgb(0.3, 1, 0.4)
	} else {
		color.srgba(1, 1, 1, 0.9)
	}
	hidden := g.phase == .dead
	for k, e in h.cross {
		vertical := k < 2
		sign := if k % 2 == 0 { f32(-1) } else { f32(1) }
		len := if aiming { f32(7) } else { f32(10) }
		mut node := ui.Node{
			position_type: .absolute
			display:       if hidden { ui.Display.none } else { ui.Display.flex }
			left:          ui.percent(50)
			top:           ui.percent(50)
			width:         ui.px(if vertical { f32(2) } else { len })
			height:        ui.px(if vertical { len } else { f32(2) })
		}
		if vertical {
			node.margin = ui.UiRect{
				left: ui.px(-1)
				top:  ui.px(if sign < 0 { -gap - len } else { gap })
			}
		} else {
			node.margin = ui.UiRect{
				left: ui.px(if sign < 0 { -gap - len } else { gap })
				top:  ui.px(-1)
			}
		}
		if mut n := w.get_mut[ui.Node](e) {
			if n.get().margin != node.margin || n.get().display != node.display
				|| n.get().width != node.width {
				n.get_mut().margin = node.margin
				n.get_mut().display = node.display
				n.get_mut().width = node.width
				n.get_mut().height = node.height
			}
		}
		set_background(mut w, e, cross)
	}
}

fn set_text(mut w ecs.World, e ecs.Entity, s string) {
	if mut t := w.get_mut[ui.Text](e) {
		if t.get().text != s {
			t.get_mut().text = s
		}
	}
}

fn set_span(mut w ecs.World, e ecs.Entity, s string) {
	if mut t := w.get_mut[text.TextSpan](e) {
		if t.get().text != s {
			t.get_mut().text = s
		}
	}
}

fn set_color(mut w ecs.World, e ecs.Entity, c color.Color) {
	if mut t := w.get_mut[text.TextColor](e) {
		if t.get().color != c {
			t.get_mut().color = c
		}
	}
}

fn set_background(mut w ecs.World, e ecs.Entity, c color.Color) {
	if mut b := w.get_mut[ui.BackgroundColor](e) {
		if b.get().color != c {
			b.get_mut().color = c
		}
	}
}
