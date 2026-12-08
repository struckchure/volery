module main

import volery.pkg.asset
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.gizmos
import volery.pkg.math
import volery.pkg.text
import volery.pkg.ui
import volery.demos.motion_matching.mm

const help_text = 'WASD move   Shift run   Right mouse or Ctrl: face the camera (strafe)
Click, then mouse: orbit   Q / E: orbit   Esc: free the mouse
F1 overlay   F2 skeleton'

// The overlay's colours: blue for what the player asks for, orange for what
// the matched clip does.
const wanted_tint = color.srgb(0.25, 0.6, 1.0)
const matched_tint = color.srgb(1.0, 0.55, 0.1)
const bone_tint = color.srgb(1.0, 1.0, 1.0)
const foot_tint = color.srgb(0.3, 1.0, 0.4)
const grid_tint = color.srgba(1, 1, 1, 0.12)

fn setup_hud(mut w ecs.World, mut d Demo) ! {
	font := text.font(w.resource[asset.AssetServer]().load[text.Font]('fonts/FiraSans-Bold.ttf'))
	d.hud = w.spawn(ui.Text{'loading...'})
	w.insert(d.hud, text.TextFont{
		font:      font
		font_size: text.FontSize.px(17)
	})!
	w.insert(d.hud, text.TextColor{color.srgb(1, 1, 1)})!
	w.insert(d.hud, ui.TextShadow{
		offset: math.Vec2{1.5, 1.5}
	})!
	w.insert(d.hud, ui.Node{
		position_type: .absolute
		top:           ui.px(14)
		left:          ui.px(16)
	})!
}

// update_hud writes what the matcher is doing.
fn update_hud(mut w ecs.World, d &Demo) {
	mut s := ''
	if d.overlay {
		clip := &d.db.clips[d.matcher.clip]
		vel, _ := clip.root_velocity(d.matcher.time)
		gap := (d.matcher.root_pos - d.controller.pos).length()
		s = 'clip   ${clip.name}   frame ${int(d.matcher.time)} / ${clip.n - 1}${if clip.looping {
			'   (loops)'
		} else {
			''
		}}
search   ${d.matcher.since_search * 1000:3.0f} ms ago   cost ${d.matcher.cost:.2f}   jumps ${d.matcher.jumps}
speed   wanted ${d.wanted:.1f} m/s   simulated ${d.controller.vel.length():.1f}   clip ${vel.length():.1f}${if d.strafe {
			'   strafing'
		} else {
			''
		}}
character to simulation   ${gap * 100:.0f} cm
database   ${d.db.clips.len} clips   ${d.db.rows} frames x ${mm.feature_count} features
blue: wanted path   orange: matched clip\'s path

${help_text}'
	}
	if mut t := w.get_mut[ui.Text](d.hud) {
		if t.get().text != s {
			t.get_mut().text = s
		}
	}
}

// DrawOverlay draws the trajectories and, on F2, the skeleton.
struct DrawOverlay {
mut:
	g    gizmos.Gizmos
	demo ecs.ResMut[Demo]
}

fn (mut s DrawOverlay) run() ! {
	mut d := s.demo.get_mut()
	if !d.ready {
		return
	}
	// A grid that follows the character, so movement over the plain ground shows.
	cx := f32(int(d.matcher.root_pos.x))
	cz := f32(int(d.matcher.root_pos.z))
	for i in -20 .. 21 {
		s.g.line(math.vec3(cx + f32(i), 0.01, cz - 20), math.vec3(cx + f32(i), 0.01, cz + 20),
			grid_tint)
		s.g.line(math.vec3(cx - 20, 0.01, cz + f32(i)), math.vec3(cx + 20, 0.01, cz + f32(i)),
			grid_tint)
	}
	if !d.overlay {
		return
	}
	// What the player asks for: the simulated point and its predicted path.
	s.marker(d.controller.pos, d.controller.yaw, 0.22, wanted_tint)
	s.path(d.controller.pos, d.pred_pos, d.pred_yaw, wanted_tint)
	// What the matched clip does from its playing frame.
	s.marker(d.matcher.root_pos, d.matcher.root_yaw, 0.3, matched_tint)
	s.path(d.matcher.root_pos, d.match_pos, d.match_yaw, matched_tint)
	if d.skeleton {
		joints := d.rig.world_joints(d.matcher)
		for j in 1 .. joints.len {
			s.g.line(joints[d.rig.skeleton.parents[j]], joints[j], bone_tint)
		}
		for j in [d.rig.left_foot, d.rig.right_foot] {
			s.ring(joints[j], 0.07, foot_tint)
		}
	}
}

// ring draws a circle lying on the ground plane at `c`'s height.
fn (mut s DrawOverlay) ring(c math.Vec3, radius f32, tint color.Color) {
	mut points := []math.Vec3{cap: 20}
	for i in 0 .. 20 {
		a := f32(i) / 20 * 6.2831853
		points << c + math.vec3(radius * sinf(a), 0, radius * cosf(a))
	}
	s.g.linestrip(points, tint, true)
}

// marker draws a ring on the ground with an arrow along the facing.
fn (mut s DrawOverlay) marker(p math.Vec3, yaw f32, radius f32, tint color.Color) {
	c := math.vec3(p.x, 0.03, p.z)
	s.ring(c, radius, tint)
	s.g.arrow(c, c + mm.yaw_dir(yaw).mul_scalar(radius * 2.2), 0.1, tint)
}

// path draws a trajectory: a line through its points, each with its facing.
fn (mut s DrawOverlay) path(start math.Vec3, pos []math.Vec3, yaw []f32, tint color.Color) {
	mut last := math.vec3(start.x, 0.03, start.z)
	for i in 0 .. pos.len {
		p := math.vec3(pos[i].x, 0.03, pos[i].z)
		s.g.line(last, p, tint)
		s.ring(p, 0.06, tint)
		s.g.arrow(p, p + mm.yaw_dir(yaw[i]).mul_scalar(0.3), 0.08, tint)
		last = p
	}
}
