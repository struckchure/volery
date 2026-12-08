module mm

import math as stdmath
import volery.pkg.math

// feature_count is the length of a feature row:
//
//	 0.. 3  left foot position        6.. 9  left foot velocity
//	 3.. 6  right foot position       9..12  right foot velocity
//	12..15  hips velocity
//	15..21  the root's ground position (x, z) 20, 40 and 60 frames ahead
//	21..27  the root's facing (x, z) at the same three times
//
// all in the root's frame at the row's own frame.
pub const feature_count = 27

// trajectory_start is where the trajectory features begin.
pub const trajectory_start = 15

// trajectory_frames are how far ahead the trajectory is sampled.
pub const trajectory_frames = [20, 40, 60]

// Weights scale the feature groups after each is normalised.
@[params]
pub struct Weights {
pub:
	// The trajectory outweighs the pose: with a small set of short clips there
	// is seldom a frame that fits both, and the inertializer hides a jump
	// in pose, while nothing hides a character that ignores the player.
	foot_pos f32 = 0.5
	foot_vel f32 = 0.5
	hip_vel  f32 = 0.5
	traj_pos f32 = 2.0
	traj_dir f32 = 2.5
	// end_margin is how many frames at the end of a clip that does not loop
	// are never matched: too little of the clip would be left to play.
	end_margin int = 10
}

// Database holds the clips and one feature row per frame.
pub struct Database {
pub:
	skeleton   Skeleton
	clips      []Clip
	rows       int
	row_clip   []int
	row_frame  []int
	clip_start []int
	// valid marks the rows a search may return.
	valid []bool
	// raw are the rows as measured, features the same normalised and weighted:
	// (raw - offset) * scale.
	raw      []f32
	features []f32
	offset   []f32
	scale    []f32
}

// Database.build measures every frame of every clip.
pub fn Database.build(s Skeleton, clips []Clip, left_foot int, right_foot int, w Weights) Database {
	joints := s.parents.len
	mut row_clip := []int{}
	mut row_frame := []int{}
	mut clip_start := []int{}
	mut valid := []bool{}
	mut raw := []f32{}
	mut gp0 := []math.Vec3{len: joints}
	mut gp1 := []math.Vec3{len: joints}
	mut gr := []math.Quat{len: joints}
	for ci, c in clips {
		clip_start << row_clip.len
		// A looping clip's last frame is its first again.
		count := if c.looping { c.n - 1 } else { c.n }
		for f in 0 .. count {
			row_clip << ci
			row_frame << f
			valid << (c.looping || f <= c.n - 1 - w.end_margin)
			p0, y0 := c.root_at(f)
			p1, y1 := c.root_at(f + 1)
			a := c.pose_frame(f)
			b := c.pose_frame(f + 1)
			s.globals(c.hips[a], c.rots[a * joints..(a + 1) * joints], mut gp0, mut gr)
			s.globals(c.hips[b], c.rots[b * joints..(b + 1) * joints], mut gp1, mut gr)
			push3(mut raw, gp0[left_foot])
			push3(mut raw, gp0[right_foot])
			// Velocities over the ground, seen from the root at this frame.
			for j in [left_foot, right_foot, 0] {
				w0 := rotate_y(gp0[j], y0) + p0
				w1 := rotate_y(gp1[j], y1) + p1
				push3(mut raw, rotate_y(w1 - w0, -y0).mul_scalar(fps))
			}
			for k in trajectory_frames {
				p, _ := c.root_at(f + k)
				d := rotate_y(p - p0, -y0)
				raw << d.x
				raw << d.z
			}
			for k in trajectory_frames {
				_, y := c.root_at(f + k)
				d := yaw_dir(y - y0)
				raw << d.x
				raw << d.z
			}
		}
	}
	rows := row_clip.len
	// Normalise: each feature by its own mean and its group's deviation, so a
	// group's axes keep their relative sizes.
	groups := [0, 6, 12, 15, 21, 27]
	weights := [w.foot_pos, w.foot_vel, w.hip_vel, w.traj_pos, w.traj_dir]
	mut offset := []f32{len: feature_count}
	mut scale := []f32{len: feature_count}
	for g in 0 .. groups.len - 1 {
		mut variance := f64(0)
		for k in groups[g] .. groups[g + 1] {
			mut mean := f64(0)
			for r in 0 .. rows {
				mean += raw[r * feature_count + k]
			}
			mean /= f64(if rows > 0 { rows } else { 1 })
			offset[k] = f32(mean)
			for r in 0 .. rows {
				d := raw[r * feature_count + k] - mean
				variance += d * d
			}
		}
		variance /= f64((groups[g + 1] - groups[g]) * if rows > 0 { rows } else { 1 })
		deviation := f32(stdmath.sqrt(variance))
		for k in groups[g] .. groups[g + 1] {
			scale[k] = weights[g] / (if deviation > 1e-4 { deviation } else { f32(1e-4) })
		}
	}
	mut features := []f32{len: raw.len}
	for r in 0 .. rows {
		for k in 0 .. feature_count {
			i := r * feature_count + k
			features[i] = (raw[i] - offset[k]) * scale[k]
		}
	}
	return Database{
		skeleton:   s
		clips:      clips
		rows:       rows
		row_clip:   row_clip
		row_frame:  row_frame
		clip_start: clip_start
		valid:      valid
		raw:        raw
		features:   features
		offset:     offset
		scale:      scale
	}
}

fn push3(mut out []f32, v math.Vec3) {
	out << v.x
	out << v.y
	out << v.z
}

// row_of is the row of a clip's frame.
pub fn (db &Database) row_of(clip int, frame int) int {
	return db.clip_start[clip] + db.clips[clip].pose_frame(frame)
}

// row copies a row as measured: the start of a query.
pub fn (db &Database) row(r int) []f32 {
	return db.raw[r * feature_count..(r + 1) * feature_count].clone()
}

// set_trajectory writes a query's trajectory: positions and yaws relative to
// the root, one per entry of `trajectory_frames`.
pub fn set_trajectory(mut query []f32, pos []math.Vec3, yaw []f32) {
	for i in 0 .. trajectory_frames.len {
		query[trajectory_start + i * 2] = pos[i].x
		query[trajectory_start + i * 2 + 1] = pos[i].z
		d := yaw_dir(yaw[i])
		query[trajectory_start + 6 + i * 2] = d.x
		query[trajectory_start + 6 + i * 2 + 1] = d.z
	}
}

// cost is the squared distance from a query, as measured, to a row.
pub fn (db &Database) cost(query []f32, r int) f32 {
	mut sum := f32(0)
	base := r * feature_count
	for k in 0 .. feature_count {
		d := (query[k] - db.offset[k]) * db.scale[k] - db.features[base + k]
		sum += d * d
	}
	return sum
}

// search returns the valid row nearest to a query, as measured, and its cost.
// With `loops_only`, only clips that loop are looked at.
pub fn (db &Database) search(query []f32, loops_only bool) (int, f32) {
	mut q := []f32{len: feature_count}
	for k in 0 .. feature_count {
		q[k] = (query[k] - db.offset[k]) * db.scale[k]
	}
	mut best := -1
	mut best_cost := f32(1e30)
	for r in 0 .. db.rows {
		if !db.valid[r] || (loops_only && !db.clips[db.row_clip[r]].looping) {
			continue
		}
		base := r * feature_count
		mut sum := f32(0)
		for k in 0 .. feature_count {
			d := q[k] - db.features[base + k]
			sum += d * d
			if sum >= best_cost {
				break
			}
		}
		if sum < best_cost {
			best_cost = sum
			best = r
		}
	}
	return best, best_cost
}
