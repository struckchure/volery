module main

import os
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.render
import volery.demos.motion_matching.mm

// Step is a stretch of the scripted run.
struct Step {
	name   string
	until  f32
	move   math.Vec2
	run    bool
	strafe bool
	// look turns the camera, in radians a second.
	look f32
}

// The script: every kind of movement the clips cover. The camera stays
// behind the start, so `move` is in world axes: y is +Z, x is -X.
const script = [
	Step{'stand', 1.0, math.Vec2{0, 0}, false, false, 0},
	Step{'walk forward', 4.0, math.Vec2{0, 1}, false, false, 0},
	Step{'run forward', 7.0, math.Vec2{0, 1}, true, false, 0},
	Step{'run, turn right', 9.0, math.Vec2{1, 0}, true, false, 0},
	Step{'run, turn back', 11.0, math.Vec2{0, -1}, true, false, 0},
	Step{'stop', 12.5, math.Vec2{0, 0}, false, false, 0},
	Step{'walk left', 15.0, math.Vec2{-1, 0}, false, false, 0},
	Step{'strafe right', 17.5, math.Vec2{1, 0}, false, true, 0},
	Step{'strafe backwards', 19.5, math.Vec2{0, -1}, false, true, 0},
	Step{'run in strafe', 21.5, math.Vec2{1, 0}, true, true, 0},
	Step{'stop', 23.0, math.Vec2{0, 0}, false, false, 0},
]

// The turning script (`MM_AUTOPILOT=turn`): standing while the camera orbits,
// free and then in strafe, where the character must turn on the spot.
const turn_script = [
	Step{'stand', 1.0, math.Vec2{0, 0}, false, true, 0},
	Step{'orbit in strafe', 5.0, math.Vec2{0, 0}, false, true, 1.8},
	Step{'stand', 7.0, math.Vec2{0, 0}, false, true, 0},
	Step{'orbit back', 9.0, math.Vec2{0, 0}, false, true, -1.8},
	Step{'stand', 10.5, math.Vec2{0, 0}, false, true, 0},
	Step{'orbit free', 12.5, math.Vec2{0, 0}, false, false, 1.8},
	Step{'turn to camera', 14.5, math.Vec2{0, 0}, false, true, 0},
]

// Stats are measured over one step of the script.
struct Stats {
mut:
	frames    int
	gap       f32
	slide     f32
	planted   int
	jumps     int
	worst     f32
	clip_time map[string]f32
}

// Autopilot plays the script, saves a screenshot in each step and prints what
// was matched: the clips, the jumps, how far the character strayed from the
// simulation and how fast its feet slid while the clip held them still.
struct Autopilot {
mut:
	on         bool
	script     []Step
	step       int
	shot       int = -1
	stats      Stats
	total      Stats
	last_feet  []math.Vec3
	last_rots  []math.Quat
	last_jumps int
	done       bool
}

fn (p &Autopilot) controls(t f32, dt f32) Controls {
	for s in p.script {
		if t < s.until {
			return Controls{
				move:   s.move
				look:   math.Vec2{s.look * dt, 0}
				run:    s.run
				strafe: s.strafe
			}
		}
	}
	return Controls{}
}

fn (mut p Autopilot) record(mut w ecs.World, d &Demo, dt f32) {
	if p.done {
		return
	}
	m := &d.matcher
	mut rig := d.rig
	joints := rig.world_joints(m)
	feet := [joints[rig.left_foot], joints[rig.right_foot]]
	mut s := &p.stats
	s.frames++
	s.gap += (m.root_pos - d.controller.pos).length()
	s.clip_time[d.db.clips[m.clip].name] += dt
	if m.jumps != p.last_jumps && os.getenv('MM_TRACE') == '1' {
		println('motion_matching:   ${d.time:5.2f}s -> ${d.db.clips[m.clip].name} frame ${int(m.time)}, cost ${m.cost:.2f}, gap ${(m.root_pos - d.controller.pos).length() * 100:.0f} cm')
	}
	s.jumps += m.jumps - p.last_jumps
	p.last_jumps = m.jumps
	if p.last_feet.len == 2 {
		// A foot the clip holds still on the ground should not move over it.
		row := d.db.row_of(m.clip, int(m.time + 0.5)) * mm.feature_count
		for i in 0 .. 2 {
			k := row + 6 + i * 3
			data_speed := math.vec3(d.db.raw[k], d.db.raw[k + 1], d.db.raw[k + 2]).length()
			if data_speed < 0.25 {
				step := feet[i] - p.last_feet[i]
				s.slide += math.vec3(step.x, 0, step.z).length() / dt
				s.planted++
			}
		}
		for j in 0 .. m.pose.rots.len {
			turn := m.pose.rots[j].angle_between(p.last_rots[j]) / dt
			if turn > s.worst {
				s.worst = turn
			}
		}
	}
	p.last_feet = feet
	p.last_rots = m.pose.rots.clone()
	// A screenshot in the middle of each step.
	step := p.script[p.step]
	start := if p.step == 0 { f32(0) } else { p.script[p.step - 1].until }
	if p.shot < p.step && d.time >= (start + step.until) / 2 {
		p.shot = p.step
		if os.getenv('MM_SHOTS') != '0' {
			os.mkdir_all('build') or {}
			w.spawn(render.Screenshot{
				path: 'build/mm-${p.step:02}.png'
			})
		}
	}
	if d.time >= step.until {
		p.report(step.name)
		p.step++
		if p.step == p.script.len {
			p.stats = p.total
			p.report('whole run')
			p.done = true
			w.write_message(app.AppExit.success())
		}
	}
}

fn (mut p Autopilot) report(name string) {
	s := p.stats
	mut names := s.clip_time.keys()
	names.sort_with_compare(fn [s] (a &string, b &string) int {
		return if s.clip_time[*a] > s.clip_time[*b] { -1 } else { 1 }
	})
	mut clips := []string{}
	for n in names {
		if clips.len < 5 {
			clips << '${n} ${s.clip_time[n]:.1f}s'
		}
	}
	slide := if s.planted > 0 { s.slide / f32(s.planted) } else { f32(0) }
	println('motion_matching: ${name:-18} jumps ${s.jumps:3}  gap ${s.gap / f32(s.frames) * 100:4.0f} cm  foot slide ${slide:.2f} m/s  fastest joint ${s.worst:5.1f} rad/s  ${clips.join(', ')}')
	if name != 'whole run' {
		p.total.frames += s.frames
		p.total.gap += s.gap
		p.total.slide += s.slide
		p.total.planted += s.planted
		p.total.jumps += s.jumps
		if s.worst > p.total.worst {
			p.total.worst = s.worst
		}
		for n, t in s.clip_time {
			p.total.clip_time[n] += t
		}
		p.stats = Stats{}
	}
}
