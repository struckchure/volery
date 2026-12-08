module mm

import volery.pkg.math

// MatcherConfig tunes the matcher.
pub struct MatcherConfig {
pub mut:
	// search_interval is the time between searches, in seconds.
	search_interval f32 = 0.1
	// inertialize_halflife is how quickly a jump's offset dies away.
	inertialize_halflife f32 = 0.1
	// same_clip_frames: a match in the playing clip within this many frames
	// of the playing frame is the same place, so playback is left alone.
	same_clip_frames int = 6
	// keep_playing is the fraction by which a match must beat the playing
	// frame's cost before playback jumps.
	keep_playing f32 = 0.05
	// adjust_pos_halflife and adjust_yaw_halflife pull the character towards
	// the simulation; max_distance and max_angle are the furthest it may be.
	// adjust_share limits that pull to a share of the clip's own movement.
	adjust_pos_halflife f32 = 0.25
	adjust_yaw_halflife f32 = 0.35
	adjust_share        f32 = 0.5
	max_distance        f32 = 0.35
	max_angle           f32 = 1.0
}

// Matcher plays the database: it holds the playing clip and time, the
// character's root and the pose to show.
pub struct Matcher {
pub mut:
	clip int
	// time is the position in the playing clip, in frames.
	time f32
	// root_pos and root_yaw place the character in the world.
	root_pos math.Vec3
	root_yaw f32
	// pose is the pose to show, relative to the root.
	pose Pose
	// since_search, cost, searches and jumps describe the matching for the
	// debug overlay: the cost is that of the playing frame at the last search.
	since_search f32
	cost         f32
	searches     int
	jumps        int
mut:
	inert      Inertializer
	root_vel   math.Vec3
	root_turn  f32
	input      Pose
	target     Pose
	input_vel  PoseVelocity
	target_vel PoseVelocity
	traj_pos   []math.Vec3
	traj_yaw   []f32
}

// Matcher.new starts playback at a clip's first frame.
pub fn Matcher.new(db &Database, clip int) Matcher {
	joints := db.skeleton.parents.len
	mut m := Matcher{
		clip:       clip
		pose:       new_pose(joints)
		inert:      Inertializer.new(joints)
		input:      new_pose(joints)
		target:     new_pose(joints)
		input_vel:  new_pose_velocity(joints)
		target_vel: new_pose_velocity(joints)
		traj_pos:   []math.Vec3{len: trajectory_frames.len}
		traj_yaw:   []f32{len: trajectory_frames.len}
	}
	db.clips[clip].sample(0, mut m.input)
	db.clips[clip].sample(0, mut m.pose)
	return m
}

// update advances playback by `dt` seconds. `pred_pos` and `pred_yaw` are the
// wanted trajectory in the world, one entry per `trajectory_frames`;
// `sim_pos` and `sim_yaw` are where the simulation is now; `force` asks for a
// search at once.
pub fn (mut m Matcher) update(db &Database, cfg &MatcherConfig, dt f32, pred_pos []math.Vec3, pred_yaw []f32, sim_pos math.Vec3, sim_yaw f32, force bool) {
	m.since_search += dt
	if force || m.since_search >= cfg.search_interval || db.clips[m.clip].ended(m.time) {
		for i in 0 .. trajectory_frames.len {
			m.traj_pos[i] = rotate_y(pred_pos[i] - m.root_pos, -m.root_yaw)
			m.traj_yaw[i] = wrap_angle(pred_yaw[i] - m.root_yaw)
		}
		m.search(db, cfg)
	}
	clip := &db.clips[m.clip]
	// Root motion, with what is left of the last jump's change of velocity.
	vel, turn := clip.root_velocity(m.time)
	k := 1 - damp(cfg.inertialize_halflife, dt)
	m.root_vel = m.root_vel.mul_scalar(k)
	m.root_turn *= k
	m.root_pos += (rotate_y(vel, m.root_yaw) + m.root_vel).mul_scalar(dt)
	m.root_yaw += (turn + m.root_turn) * dt
	// Keep the character near the simulation, but move it no faster than a
	// share of what the clip itself moves: feet that stand are not dragged.
	mut pull := (sim_pos - m.root_pos).mul_scalar(damp(cfg.adjust_pos_halflife, dt))
	most := cfg.adjust_share * vel.length() * dt
	if pull.length() > most {
		pull = pull.mul_scalar(most / pull.length())
	}
	m.root_pos += pull
	mut twist := wrap_angle(sim_yaw - m.root_yaw) * damp(cfg.adjust_yaw_halflife, dt)
	most_twist := cfg.adjust_share * (abs_f32(turn) + vel.length()) * dt
	if abs_f32(twist) > most_twist {
		twist = if twist > 0 { most_twist } else { -most_twist }
	}
	m.root_yaw += twist
	gap := m.root_pos - sim_pos
	if gap.length() > cfg.max_distance {
		m.root_pos = sim_pos + gap.mul_scalar(cfg.max_distance / gap.length())
	}
	angle := wrap_angle(m.root_yaw - sim_yaw)
	if abs_f32(angle) > cfg.max_angle {
		m.root_yaw = sim_yaw + (if angle > 0 { cfg.max_angle } else { -cfg.max_angle })
	}
	m.time = clip.wrap(m.time + dt * fps)
	clip.sample(m.time, mut m.input)
	m.inert.update(cfg.inertialize_halflife, dt)
	m.inert.apply(m.input, mut m.pose)
}

// search looks for a better frame than the playing one and jumps to it.
fn (mut m Matcher) search(db &Database, cfg &MatcherConfig) {
	m.since_search = 0
	m.searches++
	clip := &db.clips[m.clip]
	frame := int(m.time + 0.5)
	row := db.row_of(m.clip, frame)
	mut query := db.row(row)
	set_trajectory(mut query, m.traj_pos, m.traj_yaw)
	// A playing frame that may not be matched (the end of a clip that does
	// not loop) always loses, and to a clip that loops: a stop ends in the
	// idle and a start in a walk, not in the tail of another stop.
	playing_ok := db.valid[row] && !clip.ended(m.time)
	best, best_cost := db.search(query, !playing_ok)
	if best < 0 {
		return
	}
	current_cost := if playing_ok { db.cost(query, row) } else { f32(1e30) }
	m.cost = if playing_ok { current_cost } else { best_cost }
	if best == row || best_cost >= current_cost * (1 - cfg.keep_playing) {
		return
	}
	to_clip := db.row_clip[best]
	to_frame := db.row_frame[best]
	if playing_ok && to_clip == m.clip {
		mut d := to_frame - clip.pose_frame(frame)
		if !clip.looping && d < 0 {
			// A clip that plays once is not played again from within: its
			// still tail would match itself for ever.
			return
		}
		if d < 0 {
			d = -d
		}
		if clip.looping && d > (clip.n - 1) / 2 {
			d = clip.n - 1 - d
		}
		if d <= cfg.same_clip_frames {
			return
		}
	}
	// Jump: the inertializer takes up the difference in pose, and the root
	// keeps its velocity for a moment.
	next := &db.clips[to_clip]
	clip.sample(m.time, mut m.input)
	clip.velocity(m.time, mut m.input_vel)
	next.sample(f32(to_frame), mut m.target)
	next.velocity(f32(to_frame), mut m.target_vel)
	m.inert.transition(m.input, m.input_vel, m.target, m.target_vel)
	old_vel, old_turn := clip.root_velocity(m.time)
	new_vel, new_turn := next.root_velocity(f32(to_frame))
	m.root_vel += rotate_y(old_vel - new_vel, m.root_yaw)
	m.root_turn += old_turn - new_turn
	m.clip = to_clip
	m.time = f32(to_frame)
	m.cost = best_cost
	m.jumps++
}

// matched_trajectory writes where the playing clip goes from here, in the
// world: the trajectory the last match stands for.
pub fn (m &Matcher) matched_trajectory(db &Database, mut pos []math.Vec3, mut yaw []f32) {
	clip := &db.clips[m.clip]
	f := int(m.time)
	p0, y0 := clip.root_at(f)
	for i, k in trajectory_frames {
		p, y := clip.root_at(f + k)
		pos[i] = m.root_pos + rotate_y(rotate_y(p - p0, -y0), m.root_yaw)
		yaw[i] = m.root_yaw + y - y0
	}
}
