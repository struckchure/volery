module mm

import math as stdmath
import volery.pkg.math

// Skeleton is the joint tree the clips animate. Joint 0 is the hips and
// parents come before their children. Everything is in metres with +Y up and
// the rest pose facing +Z.
pub struct Skeleton {
pub:
	names   []string
	parents []int
	// offsets are the joints' positions in their parents' frames (unused for
	// the hips, which each frame positions).
	offsets []math.Vec3
	// rest is the rest pose: the hips in model space, the others local.
	rest []math.Quat
	// mirror is each joint's twin on the other side, itself on the midline.
	mirror []int
}

// Skeleton.new builds a skeleton; twins are found by swapping `Left` and
// `Right` in the names.
pub fn Skeleton.new(names []string, parents []int, offsets []math.Vec3, rest []math.Quat) Skeleton {
	mut mirror := []int{len: names.len}
	for j, name in names {
		other := if name.contains('Left') {
			name.replace('Left', 'Right')
		} else if name.contains('Right') {
			name.replace('Right', 'Left')
		} else {
			name
		}
		k := names.index(other)
		mirror[j] = if k < 0 { j } else { k }
	}
	return Skeleton{
		names:   names
		parents: parents
		offsets: offsets
		rest:    rest
		mirror:  mirror
	}
}

// joint returns the index of the joint whose name ends with `suffix`.
pub fn (s &Skeleton) joint(suffix string) ?int {
	for j, name in s.names {
		if name.ends_with(suffix) {
			return j
		}
	}
	return none
}

// globals runs forward kinematics: `rots` holds the hips' rotation and the
// other joints' local ones, and the results are in the hips' space.
pub fn (s &Skeleton) globals(hips math.Vec3, rots []math.Quat, mut pos []math.Vec3, mut rot []math.Quat) {
	pos[0] = hips
	rot[0] = rots[0]
	for j in 1 .. s.parents.len {
		p := s.parents[j]
		pos[j] = pos[p] + rot[p].mul_vec3(s.offsets[j])
		rot[j] = rot[p].mul_quat(rots[j])
	}
}

// RawClip is a clip sampled at `fps` in model space: the hips' position and
// rotation and the other joints' local rotations, `frames * joints` in all.
pub struct RawClip {
pub:
	name string
	hips []math.Vec3
	rots []math.Quat
}

fn mirror_quat(q math.Quat) math.Quat {
	return math.Quat{q.x, -q.y, -q.z, q.w}
}

// mirror_clip reflects a clip in the YZ plane: left becomes right. The rest
// pose maps to itself, so the skeleton need not be exactly symmetric.
pub fn mirror_clip(s &Skeleton, c &RawClip) RawClip {
	n := s.parents.len
	mut gp := []math.Vec3{len: n}
	mut gr := []math.Quat{len: n}
	s.globals(math.vec3_zero, s.rest, mut gp, mut gr)
	// fix[j] takes the mirrored twin's frame to joint j's own.
	mut fix := []math.Quat{len: n}
	for j in 0 .. n {
		fix[j] = mirror_quat(gr[s.mirror[j]]).inverse().mul_quat(gr[j])
	}
	mut hips := []math.Vec3{cap: c.hips.len}
	mut rots := []math.Quat{cap: c.rots.len}
	mut mr := []math.Quat{len: n}
	for f in 0 .. c.hips.len {
		s.globals(c.hips[f], c.rots[f * n..(f + 1) * n], mut gp, mut gr)
		for j in 0 .. n {
			mr[j] = mirror_quat(gr[s.mirror[j]]).mul_quat(fix[j])
		}
		hips << math.vec3(-c.hips[f].x, c.hips[f].y, c.hips[f].z)
		rots << mr[0]
		for j in 1 .. n {
			rots << mr[s.parents[j]].inverse().mul_quat(mr[j]).normalize()
		}
	}
	return RawClip{
		name: c.name + ' (mirrored)'
		hips: hips
		rots: rots
	}
}

// ClipOptions tune how a root is derived from the hips.
@[params]
pub struct ClipOptions {
pub:
	// smooth is the half-width, in frames, of the Gaussian window that
	// removes the hips' sway from the root's path and facing in a clip that
	// does not loop; 0 leaves the root on the hips in every clip.
	smooth int = 15
	// loop_angle is the largest mean joint angle, in radians, between the
	// first and last frames of a clip that loops.
	loop_angle f32 = 0.12
}

// Clip is a clip with its root motion taken out: `root_pos` and `root_yaw`
// are the root's path on the ground in the clip's own space, the hips are
// relative to the root, and the other joints are local.
pub struct Clip {
pub:
	name     string
	looping  bool
	mirrored bool
	n        int
	joints   int
	hips     []math.Vec3
	rots     []math.Quat
	root_pos []math.Vec3
	root_yaw []f32
	// start_step and end_step are the root's movement per frame before the
	// first frame and after the last of a clip that does not loop.
	start_step math.Vec3
	end_step   math.Vec3
}

// Pose is one frame: the hips relative to the root and the joint rotations.
pub struct Pose {
pub mut:
	hips math.Vec3
	rots []math.Quat
}

// PoseVelocity is a pose's rate of change: the hips' velocity and each
// joint's angular velocity as an axis scaled by radians per second.
pub struct PoseVelocity {
pub mut:
	hips math.Vec3
	ang  []math.Vec3
}

// root_ext reads a root path beyond its ends. A looping path repeats, each
// cycle starting where and facing as the last one ended; any other path goes
// on by `start_step` or `end_step` a frame.
fn root_ext(pos []math.Vec3, yaw []f32, looping bool, start_step math.Vec3, end_step math.Vec3, f int) (math.Vec3, f32) {
	n := pos.len
	if f >= 0 && f < n {
		return pos[f], yaw[f]
	}
	if n == 1 {
		return pos[0], yaw[0]
	}
	if !looping {
		if f < 0 {
			return pos[0] + start_step.mul_scalar(f32(f)), yaw[0]
		}
		return pos[n - 1] + end_step.mul_scalar(f32(f - n + 1)), yaw[n - 1]
	}
	period := n - 1
	mut k := f / period
	mut r := f % period
	if r < 0 {
		r += period
		k--
	}
	turn := yaw[n - 1] - yaw[0]
	shift := pos[n - 1] - rotate_y(pos[0], turn)
	mut p := pos[r]
	mut y := yaw[r]
	for k > 0 {
		p = rotate_y(p, turn) + shift
		y += turn
		k--
	}
	for k < 0 {
		p = rotate_y(p - shift, -turn)
		y -= turn
		k++
	}
	return p, y
}

// Clip.from_raw derives the root from the hips (their ground position and
// their turning, smoothed) and stores the hips relative to it.
pub fn Clip.from_raw(s &Skeleton, raw &RawClip, mirrored bool, o ClipOptions) Clip {
	joints := s.parents.len
	n := raw.hips.len
	// The hips' facing: how far they have turned from the rest pose.
	rest_inv := s.rest[0].inverse()
	mut pos := []math.Vec3{cap: n}
	mut yaw := []f32{cap: n}
	for f in 0 .. n {
		pos << math.vec3(raw.hips[f].x, 0, raw.hips[f].z)
		fwd := raw.rots[f * joints].mul_quat(rest_inv).mul_vec3(math.vec3_z)
		y := dir_yaw(fwd)
		// Unwrap, so that a turn through the back does not jump.
		yaw << if f == 0 { y } else { yaw[f - 1] + wrap_angle(y - yaw[f - 1]) }
	}
	looping := n >= 4 && loop_error(raw, joints, yaw) < o.loop_angle
	mut root_pos := []math.Vec3{cap: n}
	mut root_yaw := []f32{cap: n}
	// Beyond its ends a clip that does not loop goes on as it began and ended:
	// the mean step of its first and last few frames.
	edge := if n > 6 { 5 } else { n - 1 }
	mut start_step := math.vec3_zero
	mut end_step := math.vec3_zero
	if edge > 0 {
		start_step = (pos[edge] - pos[0]).mul_scalar(1 / f32(edge))
		end_step = (pos[n - 1] - pos[n - 1 - edge]).mul_scalar(1 / f32(edge))
	}
	// A looping clip is one stride, so the mean over exactly one cycle removes
	// the sway altogether; any other clip gets a Gaussian window.
	period := n - 1
	w := if n < 3 {
		0
	} else if looping {
		(period + 1) / 2
	} else {
		o.smooth
	}
	sigma := f32(o.smooth) / 2 + 1e-5
	for f in 0 .. n {
		mut sp := math.vec3_zero
		mut sy := f32(0)
		mut total := f32(0)
		for i in -w .. w + 1 {
			mut g := f32(1)
			if !looping {
				g = fexp(-0.5 * f32(i * i) / (sigma * sigma))
			} else if o.smooth == 0 {
				g = if i == 0 { f32(1) } else { f32(0) }
			} else if period % 2 == 0 && (i == -w || i == w) {
				// An even cycle has a sample at each end of the window: half each.
				g = 0.5
			} else if period % 2 == 1 && i == w {
				g = 0
			}
			p, y := root_ext(pos, yaw, looping, start_step, end_step, f + i)
			sp += p.mul_scalar(g)
			sy += y * g
			total += g
		}
		root_pos << sp.mul_scalar(1 / total)
		root_yaw << sy / total
	}
	// A clip starts facing +Z, whichever way its hips point: in a strafe they
	// are turned well into the direction of travel while the character faces
	// ahead. So the facing is the hips' turning since the first frame.
	bias := root_yaw[0]
	for f in 0 .. n {
		root_yaw[f] -= bias
	}
	mut hips := []math.Vec3{cap: n}
	mut rots := raw.rots.clone()
	for f in 0 .. n {
		hips << rotate_y(raw.hips[f] - root_pos[f], -root_yaw[f])
		rots[f * joints] = math.quat_from_rotation_y(-root_yaw[f]).mul_quat(raw.rots[f * joints])
	}
	return Clip{
		name:       raw.name
		looping:    looping
		mirrored:   mirrored
		n:          n
		joints:     joints
		hips:       hips
		rots:       rots
		root_pos:   root_pos
		root_yaw:   root_yaw
		start_step: start_step
		end_step:   end_step
	}
}

// loop_error is the mean angle between the first and last frames' joint
// rotations, the hips' taken relative to their facing.
fn loop_error(raw &RawClip, joints int, yaw []f32) f32 {
	n := raw.hips.len
	last := (n - 1) * joints
	mut sum := f32(0)
	for j in 0 .. joints {
		mut a := raw.rots[j]
		mut b := raw.rots[last + j]
		if j == 0 {
			a = math.quat_from_rotation_y(-yaw[0]).mul_quat(a)
			b = math.quat_from_rotation_y(-yaw[n - 1]).mul_quat(b)
		}
		d := f32(stdmath.abs(a.dot(b)))
		sum += 2 * f32(stdmath.acos(if d > 1 { f32(1) } else { d }))
	}
	return sum / f32(joints)
}

// root_at is the root's position and yaw at frame `f`, which may lie beyond
// the clip's ends.
pub fn (c &Clip) root_at(f int) (math.Vec3, f32) {
	return root_ext(c.root_pos, c.root_yaw, c.looping, c.start_step, c.end_step, f)
}

// pose_frame maps any frame to the one whose pose it shows.
pub fn (c &Clip) pose_frame(f int) int {
	if c.looping {
		r := f % (c.n - 1)
		return if r < 0 { r + c.n - 1 } else { r }
	}
	return if f < 0 {
		0
	} else if f > c.n - 1 {
		c.n - 1
	} else {
		f
	}
}

// wrap keeps a time, in frames, inside the clip: a looping clip repeats, any
// other stops at its last frame.
pub fn (c &Clip) wrap(t f32) f32 {
	last := f32(c.n - 1)
	if c.looping {
		r := f32(stdmath.fmod(t, last))
		return if r < 0 { r + last } else { r }
	}
	return if t < 0 {
		f32(0)
	} else if t > last {
		last
	} else {
		t
	}
}

// ended reports whether a clip that does not loop has reached its end.
pub fn (c &Clip) ended(t f32) bool {
	return !c.looping && t >= f32(c.n - 1) - 0.001
}

// sample writes the pose at time `t`, in frames.
pub fn (c &Clip) sample(t f32, mut pose Pose) {
	f0 := int(t)
	a := c.pose_frame(f0)
	b := c.pose_frame(f0 + 1)
	u := t - f32(f0)
	pose.hips = c.hips[a].lerp(c.hips[b], u)
	for j in 0 .. c.joints {
		pose.rots[j] = nlerp(c.rots[a * c.joints + j], c.rots[b * c.joints + j], u)
	}
}

// velocity writes the pose's rate of change at time `t`, in frames.
pub fn (c &Clip) velocity(t f32, mut vel PoseVelocity) {
	a := c.pose_frame(int(t))
	b := c.pose_frame(int(t) + 1)
	vel.hips = (c.hips[b] - c.hips[a]).mul_scalar(fps)
	for j in 0 .. c.joints {
		d := c.rots[b * c.joints + j].mul_quat(c.rots[a * c.joints + j].inverse())
		vel.ang[j] = quat_to_scaled_axis(d).mul_scalar(fps)
	}
}

// root_velocity is the root's velocity in its own frame, in metres per
// second, and its turning rate in radians per second at time `t`, in frames.
pub fn (c &Clip) root_velocity(t f32) (math.Vec3, f32) {
	f := int(t)
	p0, y0 := c.root_at(f)
	p1, y1 := c.root_at(f + 1)
	return rotate_y(p1 - p0, -y0).mul_scalar(fps), (y1 - y0) * fps
}

// new_pose makes a pose for `joints` joints.
pub fn new_pose(joints int) Pose {
	return Pose{
		rots: []math.Quat{len: joints, init: math.quat_identity}
	}
}

// new_pose_velocity makes a zero rate of change for `joints` joints.
pub fn new_pose_velocity(joints int) PoseVelocity {
	return PoseVelocity{
		ang: []math.Vec3{len: joints}
	}
}
