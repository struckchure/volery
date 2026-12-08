module mm

import math as stdmath
import volery.pkg.math

// A four-joint figure: hips, a spine and two feet hanging from the hips.
fn figure() Skeleton {
	return Skeleton.new(['Hips', 'Spine', 'LeftFoot', 'RightFoot'], [-1, 0, 0, 0], [
		math.vec3_zero,
		math.vec3(0, 0.3, 0),
		math.vec3(0.1, -0.9, 0),
		math.vec3(-0.1, -0.9, 0),
	], [math.quat_identity, math.quat_identity, math.quat_identity, math.quat_identity])
}

// walk_clip walks along +Z at `speed` with swinging feet and swaying hips;
// the pose repeats every 30 frames. `lean` tilts the spine sideways, so the
// clip is not its own mirror image.
fn walk_clip(name string, frames int, speed f32, lean f32) RawClip {
	mut hips := []math.Vec3{}
	mut rots := []math.Quat{}
	for f in 0 .. frames {
		phase := f32(f) / 30 * f32(2 * stdmath.pi)
		sway := 0.03 * f32(stdmath.sin(phase))
		hips << math.vec3(sway, 1.0, speed * f32(f) / fps)
		swing := 0.5 * f32(stdmath.sin(phase))
		rots << math.quat_from_rotation_y(0.1 * f32(stdmath.sin(phase)))
		rots << math.quat_from_rotation_z(lean)
		rots << math.quat_from_rotation_x(swing)
		rots << math.quat_from_rotation_x(-swing)
	}
	return RawClip{
		name: name
		hips: hips
		rots: rots
	}
}

// idle_clip stands still.
fn idle_clip() RawClip {
	return RawClip{
		name: 'idle'
		hips: []math.Vec3{len: 31, init: math.vec3(0, 1, 0)}
		rots: []math.Quat{len: 31 * 4, init: math.quat_identity}
	}
}

// stop_clip slows from `speed` to a stand, holds it for its last 15 frames
// and does not loop.
fn stop_clip(frames int, speed f32) RawClip {
	mut hips := []math.Vec3{}
	mut rots := []math.Quat{}
	mut z := f32(0)
	for f in 0 .. frames {
		u := if f < frames - 15 { f32(f) / f32(frames - 15) } else { f32(1) }
		hips << math.vec3(0, 1.0, z)
		z += speed * (1 - u) / fps
		swing := 0.5 * (1 - u)
		rots << math.quat_identity
		rots << math.quat_identity
		rots << math.quat_from_rotation_x(swing)
		rots << math.quat_from_rotation_x(-swing)
	}
	return RawClip{
		name: 'stop'
		hips: hips
		rots: rots
	}
}

fn close(a f32, b f32, eps f32) bool {
	return stdmath.abs(a - b) <= eps
}

fn close3(a math.Vec3, b math.Vec3, eps f32) bool {
	return (a - b).length() <= eps
}

fn test_velocity_spring_is_exact_and_converges() {
	goal := math.vec3(2, 0, 1)
	mut p, mut v, mut a := velocity_spring(math.vec3_zero, math.vec3_zero, math.vec3_zero,
		goal, 0.25, 0.5)
	mut p2 := math.vec3_zero
	mut v2 := math.vec3_zero
	mut a2 := math.vec3_zero
	for _ in 0 .. 50 {
		p2, v2, a2 = velocity_spring(p2, v2, a2, goal, 0.25, 0.01)
	}
	assert close3(p, p2, 1e-3), '${p} ${p2}'
	assert close3(v, v2, 1e-3)
	assert close3(a, a2, 1e-2)
	p, v, a = velocity_spring(p, v, a, goal, 0.25, 5)
	assert close3(v, goal, 1e-3)
}

fn test_angle_spring_goes_the_short_way() {
	mut x := f32(3.0)
	mut v := f32(0)
	for _ in 0 .. 300 {
		x, v = angle_spring(x, v, -3.0, 0.2, 0.01)
		// From 3 to -3 radians the short way is through pi, not through zero.
		assert stdmath.abs(wrap_angle(x)) > 2.9
	}
	assert close(wrap_angle(x - -3.0), 0, 1e-3)
}

fn test_scaled_axis_round_trip() {
	for v in [math.vec3(0.3, -0.2, 0.9), math.vec3(0, 0, 0), math.vec3(1e-9, 0, 0),
		math.vec3(0, 3.0, 0)] {
		assert close3(quat_to_scaled_axis(quat_from_scaled_axis(v)), v, 1e-4)
	}
}

fn test_root_follows_the_walk_without_the_sway() {
	s := figure()
	raw := walk_clip('walk', 31, 1.5, 0)
	c := Clip.from_raw(s, raw, false)
	assert c.looping
	for f in 0 .. c.n {
		// The sway and the hips' twist are gone from the root.
		assert stdmath.abs(c.root_pos[f].x) < 0.005, 'frame ${f}: ${c.root_pos[f]}'
		assert stdmath.abs(c.root_yaw[f]) < 0.01
		// Root and relative hips give back the model-space hips.
		assert close3(rotate_y(c.hips[f], c.root_yaw[f]) + c.root_pos[f], raw.hips[f],
			1e-4)
		vel, turn := c.root_velocity(f32(f))
		assert close3(vel, math.vec3(0, 0, 1.5), 0.02), 'frame ${f}: ${vel}'
		assert close(turn, 0, 0.05)
	}
	// Beyond the end the root goes on, one cycle further each time round.
	p5, _ := c.root_at(5)
	p35, _ := c.root_at(35)
	pm25, _ := c.root_at(-25)
	assert close3(p35 - p5, math.vec3(0, 0, 1.5), 1e-3)
	assert close3(p5 - pm25, math.vec3(0, 0, 1.5), 1e-3)
}

fn test_a_turning_loop_continues_its_arc() {
	// A quarter circle to the left of radius 2, facing along the path.
	s := figure()
	mut hips := []math.Vec3{}
	mut rots := []math.Quat{}
	for f in 0 .. 31 {
		a := f32(f) / 30 * f32(stdmath.pi / 2)
		hips << math.vec3(2 - 2 * f32(stdmath.cos(a)), 1, 2 * f32(stdmath.sin(a)))
		rots << math.quat_from_rotation_y(a)
		for _ in 0 .. 3 {
			rots << math.quat_identity
		}
	}
	c := Clip.from_raw(s, RawClip{ name: 'arc', hips: hips, rots: rots }, false, smooth: 0)
	assert c.looping
	// Two cycles on: half a circle, so across the diameter and facing back.
	p, y := c.root_at(60)
	assert close3(p, math.vec3(4, 0, 0), 1e-3), '${p}'
	assert close(y, f32(stdmath.pi), 1e-3)
	vel, turn := c.root_velocity(75)
	// Along the chord of one frame's turn, so a little to the side.
	assert close3(vel, math.vec3(0, 0, f32(stdmath.pi)), 0.1), '${vel}'
	assert close(turn, f32(stdmath.pi / 2), 1e-3)
}

fn test_a_clip_that_stops_does_not_loop() {
	s := figure()
	c := Clip.from_raw(s, stop_clip(40, 1.5), false)
	assert !c.looping
	assert stdmath.abs(c.root_yaw[20]) < 1e-4
	assert c.ended(39)
	assert !c.ended(38)
	assert c.wrap(50) == 39
	// It stands still beyond its end.
	p0, _ := c.root_at(39)
	p1, _ := c.root_at(80)
	assert close3(p0, p1, 0.2)
}

fn test_mirror_swaps_the_sides() {
	s := figure()
	assert s.mirror == [0, 1, 3, 2]
	raw := walk_clip('walk', 31, 1.5, 0.2)
	m := mirror_clip(s, raw)
	for f in 0 .. 31 {
		assert close(m.hips[f].x, -raw.hips[f].x, 1e-6)
		// The left foot does what the right did; a swing about X is unchanged
		// by the reflection, a lean about Z is reversed.
		assert m.rots[f * 4 + 2].abs_diff_eq(raw.rots[f * 4 + 3], 1e-5)
		assert m.rots[f * 4 + 3].abs_diff_eq(raw.rots[f * 4 + 2], 1e-5)
		assert m.rots[f * 4 + 1].abs_diff_eq(math.quat_from_rotation_z(-0.2), 1e-5)
	}
	back := mirror_clip(s, m)
	for i in 0 .. raw.rots.len {
		assert quat_abs(back.rots[i]).abs_diff_eq(quat_abs(raw.rots[i]), 1e-5)
	}
}

fn figure_database() Database {
	s := figure()
	clips := [
		Clip.from_raw(s, idle_clip(), false),
		Clip.from_raw(s, walk_clip('walk', 31, 1.5, 0), false),
		Clip.from_raw(s, walk_clip('run', 31, 4, 0), false),
		Clip.from_raw(s, stop_clip(40, 1.5), false),
	]
	return Database.build(s, clips, 2, 3)
}

fn test_a_row_finds_itself() {
	db := figure_database()
	assert db.rows == 30 * 3 + 40
	assert db.row_of(1, 30) == db.row_of(1, 0)
	for r in 0 .. db.rows {
		best, cost := db.search(db.row(r), false)
		if db.valid[r] {
			assert cost < 1e-6
			assert db.row_clip[best] == db.row_clip[r]
		} else {
			// The end of the stop is never returned.
			assert db.valid[best]
			assert db.row_clip[r] == 3 && db.row_frame[r] > 29
		}
	}
}

fn test_inertializer_is_continuous_and_dies_away() {
	mut src := new_pose(2)
	mut dst := new_pose(2)
	src.hips = math.vec3(0, 1, 0)
	dst.hips = math.vec3(0.2, 0.9, 0)
	src.rots[1] = math.quat_from_rotation_x(0.8)
	dst.rots[1] = math.quat_from_rotation_y(-0.5)
	mut sv := new_pose_velocity(2)
	mut dv := new_pose_velocity(2)
	sv.hips = math.vec3(0, 0, 1)
	sv.ang[1] = math.vec3(2, 0, 0)
	mut i := Inertializer.new(2)
	mut out := new_pose(2)
	i.transition(src, sv, dst, dv)
	i.apply(dst, mut out)
	// At the jump the output is still the old pose...
	assert close3(out.hips, src.hips, 1e-5)
	assert out.rots[1].abs_diff_eq(src.rots[1], 1e-5)
	// ...moving as it was...
	i.update(0.1, 0.001)
	i.apply(dst, mut out)
	assert close3(out.hips, src.hips + math.vec3(0, 0, 0.001), 2e-4)
	// ...and in the end the new one.
	for _ in 0 .. 200 {
		i.update(0.1, 0.01)
	}
	i.apply(dst, mut out)
	assert close3(out.hips, dst.hips, 1e-4)
	assert out.rots[1].abs_diff_eq(dst.rots[1], 1e-4)
}

fn test_prediction_is_the_simulation_stepped() {
	mut c := Controller{}
	c.update(math.vec3(1, 0, 2), 1.0, 0.1)
	mut pos := []math.Vec3{len: 3}
	mut yaw := []f32{len: 3}
	c.predict(mut pos, mut yaw)
	for _ in 0 .. 40 {
		c.update(math.vec3(1, 0, 2), 1.0, 1.0 / fps)
	}
	assert close3(c.pos, pos[1], 2e-3), '${c.pos} ${pos[1]}'
	assert close(c.yaw, yaw[1], 2e-3)
	assert !c.changed
	c.update(math.vec3(-1, 0, 2), 1.0, 0.1)
	assert c.changed
}

// run_matcher steers for `seconds` and returns the largest change of a joint
// rotation between two frames, in radians.
fn run_matcher(db &Database, mut m Matcher, mut c Controller, vel math.Vec3, seconds f32) f32 {
	cfg := MatcherConfig{}
	dt := f32(1.0 / 60)
	mut pos := []math.Vec3{len: 3}
	mut yaw := []f32{len: 3}
	mut last := new_pose(4)
	mut worst := f32(0)
	for step in 0 .. int(seconds / dt) {
		c.update(vel, 0, dt)
		c.predict(mut pos, mut yaw)
		for j in 0 .. 4 {
			last.rots[j] = m.pose.rots[j]
		}
		m.update(db, cfg, dt, pos, yaw, c.pos, c.yaw, c.changed)
		if step > 0 {
			for j in 0 .. 4 {
				d := m.pose.rots[j].angle_between(last.rots[j])
				if d > worst {
					worst = d
				}
			}
		}
	}
	return worst
}

fn test_matcher_follows_the_input() {
	db := figure_database()
	mut m := Matcher.new(db, 0)
	mut c := Controller{}
	mut worst := run_matcher(db, mut m, mut c, math.vec3(0, 0, 1.5), 3)
	assert playing_speed(db, m) > 1.0 && playing_speed(db, m) < 2.0
	assert m.jumps >= 1
	// The character has kept up with the simulation.
	assert (m.root_pos - c.pos).length() < 0.2
	assert m.root_pos.z > 3.5
	worst = f32_max(worst, run_matcher(db, mut m, mut c, math.vec3(0, 0, 4), 3))
	assert db.clips[m.clip].name == 'run'
	assert (m.root_pos - c.pos).length() < 0.2
	worst = f32_max(worst, run_matcher(db, mut m, mut c, math.vec3_zero, 3))
	assert playing_speed(db, m) < 0.2
	assert c.vel.length() < 0.01
	// The feet swing a radian a second at most in these clips (0.5 * 2 pi / 1 s
	// is about 3.1 rad/s, 0.052 a frame): no frame may jump far past that.
	assert worst < 0.12, 'a joint turned ${worst} rad in one frame'
}

// playing_speed is the root's speed in the playing clip at the playing frame.
fn playing_speed(db &Database, m &Matcher) f32 {
	vel, _ := db.clips[m.clip].root_velocity(m.time)
	return vel.length()
}

fn f32_max(a f32, b f32) f32 {
	return if a > b { a } else { b }
}
