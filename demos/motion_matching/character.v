module main

import math as stdmath
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.gltf
import volery.pkg.gltf_scene
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.transform
import volery.demos.motion_matching.mm

// Rig ties the skeleton to the spawned scene. The skeleton's joints are in
// model space (metres, +Y up); the scene's hips sit under an armature node
// with its own rotation and scale (Mixamo's FBX is in centimetres with +Z
// up), which `base_*` describe: model = base_rot * (base_scale * p) + base_pos.
struct Rig {
mut:
	skeleton   mm.Skeleton
	entities   []ecs.Entity
	base_rot   math.Quat = math.quat_identity
	base_scale f32       = 1
	base_pos   math.Vec3
	left_foot  int
	right_foot int
	// Scratch for forward kinematics.
	gpos []math.Vec3
	grot []math.Quat
}

fn sinf(x f32) f32 {
	return f32(stdmath.sin(x))
}

fn cosf(x f32) f32 {
	return f32(stdmath.cos(x))
}

fn node_pos(n &gltf.GltfNode) math.Vec3 {
	return math.vec3(n.translation[0], n.translation[1], n.translation[2])
}

fn node_rot(n &gltf.GltfNode) math.Quat {
	return math.quat(n.rotation[0], n.rotation[1], n.rotation[2], n.rotation[3]).normalize()
}

// load_character builds the rig and the database once the model is loaded
// and its scene is spawned; until then it returns false.
fn load_character(mut w ecs.World, mut d Demo) !bool {
	scenes := w.resource[asset.Assets[gltf_scene.GltfSceneAsset]]()
	model := scenes.get(d.scene.id) or {
		if w.resource[asset.AssetServer]().load_state(model_path) == .failed {
			return error('${model_path} failed to load (see the error above)')
		}
		return false
	}
	mut skin_entities := []ecs.Entity{}
	for item in w.entities_with[mesh.SkinnedMesh]() {
		skinned := w.get[mesh.SkinnedMesh](item.entity) or { continue }
		skin_entities = skinned.joints.clone()
		break
	}
	if skin_entities.len == 0 {
		return false
	}
	g := &model.source
	if g.skins.len == 0 {
		return error('${model_path} has no skin')
	}
	skin := g.skins[0]
	mut parent_of := map[int]int{}
	for i, n in g.nodes {
		for c in n.children {
			parent_of[c] = i
		}
	}
	// The hips are the joint whose parent is not a joint; the rest follow in
	// depth-first order, so parents come first.
	mut hips_node := -1
	for j in skin.joints {
		if (parent_of[j] or { -1 }) !in skin.joints {
			hips_node = j
			break
		}
	}
	if hips_node < 0 {
		return error('${model_path}: the skin has no root joint')
	}
	mut order := []int{}
	mut parents := []int{}
	mut stack := [hips_node]
	mut stack_parent := [-1]
	for stack.len > 0 {
		node := stack.pop()
		parent := stack_parent.pop()
		index := order.len
		order << node
		parents << parent
		for c in g.nodes[node].children.reverse() {
			if c in skin.joints {
				stack << c
				stack_parent << index
			}
		}
	}
	// Everything above the hips is one fixed transform.
	mut rig := Rig{}
	mut chain := []int{}
	mut up := parent_of[hips_node] or { -1 }
	for up >= 0 {
		chain << up
		up = parent_of[up] or { -1 }
	}
	for i := chain.len - 1; i >= 0; i-- {
		n := &g.nodes[chain[i]]
		rig.base_pos = rig.base_pos + rig.base_rot.mul_vec3(node_pos(n).mul_scalar(rig.base_scale))
		rig.base_rot = rig.base_rot.mul_quat(node_rot(n))
		rig.base_scale *= n.scale[0]
	}
	mut names := []string{}
	mut offsets := []math.Vec3{}
	mut rest := []math.Quat{}
	for j, node in order {
		n := &g.nodes[node]
		names << n.name
		offsets << node_pos(n).mul_scalar(rig.base_scale)
		rest << if j == 0 { rig.base_rot.mul_quat(node_rot(n)) } else { node_rot(n) }
		rig.entities << skin_entities[skin.joints.index(node)]
	}
	rig.skeleton = mm.Skeleton.new(names, parents, offsets, rest)
	rig.left_foot = rig.skeleton.joint('LeftFoot') or { return error('no LeftFoot joint') }
	rig.right_foot = rig.skeleton.joint('RightFoot') or { return error('no RightFoot joint') }
	rig.gpos = []math.Vec3{len: order.len}
	rig.grot = []math.Quat{len: order.len}
	// Every clip, and its mirror image.
	mut clips := []mm.Clip{}
	for a in g.animations {
		raw := rig.bake(g, a, order)
		clips << mm.Clip.from_raw(rig.skeleton, raw, false)
		clips << mm.Clip.from_raw(rig.skeleton, mm.mirror_clip(rig.skeleton, raw), true)
	}
	if clips.len == 0 {
		return error('${model_path} has no animations')
	}
	d.db = mm.Database.build(rig.skeleton, clips, rig.left_foot, rig.right_foot, weights_from_env())
	mut start := 0
	for i, c in clips {
		if c.name == 'Idle' {
			start = i
		}
	}
	d.matcher = mm.Matcher.new(d.db, start)
	d.rig = rig
	mut frames := 0
	for c in clips {
		frames += c.n
		if d.pilot.on {
			vel, turn := c.root_velocity(f32(c.n / 2))
			println('motion_matching: clip ${c.name}: ${c.n} frames, ${if c.looping {
				'loops'
			} else {
				'plays once'
			}}, mid speed ${vel.length():.2f} m/s (x ${vel.x:.2f}, z ${vel.z:.2f}), turn ${turn:.2f} rad/s')
		}
	}
	println('motion_matching: ${clips.len} clips, ${frames} frames, ${d.db.rows} rows of ${mm.feature_count} features, ${order.len} joints')
	return true
}

// track finds a node's sampler for one path in an animation.
fn track(a &gltf.GltfAnimation, node int, path string) ?&gltf.GltfAnimationSampler {
	for c in a.channels {
		if c.node == node && c.path == path {
			return &a.samplers[c.sampler]
		}
	}
	return none
}

// sample_track reads `width` values at time `t`, linearly interpolated
// (rotations are renormalised by the caller).
fn sample_track(s &gltf.GltfAnimationSampler, t f32, width int, mut out []f32) {
	times := s.input.values
	// CUBICSPLINE keys hold in-tangent, value, out-tangent.
	stride := if s.interpolation == 'CUBICSPLINE' { width * 3 } else { width }
	skip := if s.interpolation == 'CUBICSPLINE' { width } else { 0 }
	mut hi := 0
	for hi < times.len && f32(times[hi]) < t {
		hi++
	}
	if hi == 0 || times.len == 1 {
		for k in 0 .. width {
			out[k] = f32(s.output.values[skip + k])
		}
		return
	}
	if hi >= times.len {
		for k in 0 .. width {
			out[k] = f32(s.output.values[(times.len - 1) * stride + skip + k])
		}
		return
	}
	lo := hi - 1
	span := f32(times[hi] - times[lo])
	mut u := if span > 0 { (t - f32(times[lo])) / span } else { f32(0) }
	if s.interpolation == 'STEP' {
		u = 0
	}
	// Quaternions: take the shorter arc.
	mut sign := f32(1)
	if width == 4 {
		mut dot := f64(0)
		for k in 0 .. 4 {
			dot += s.output.values[lo * stride + skip + k] * s.output.values[hi * stride + skip + k]
		}
		if dot < 0 {
			sign = -1
		}
	}
	for k in 0 .. width {
		a := f32(s.output.values[lo * stride + skip + k])
		b := f32(s.output.values[hi * stride + skip + k]) * sign
		out[k] = a + (b - a) * u
	}
}

// bake samples an animation at `mm.fps` into model space.
fn (r &Rig) bake(g &gltf.Gltf, a &gltf.GltfAnimation, order []int) mm.RawClip {
	mut duration := f32(0)
	for s in a.samplers {
		if s.input.values.len > 0 {
			end := f32(s.input.values[s.input.values.len - 1])
			if end > duration {
				duration = end
			}
		}
	}
	frames := int(duration * mm.fps + 0.5) + 1
	mut rotations := []?&gltf.GltfAnimationSampler{}
	for node in order {
		rotations << track(a, node, 'rotation')
	}
	hips_track := track(a, order[0], 'translation')
	mut hips := []math.Vec3{cap: frames}
	mut rots := []math.Quat{cap: frames * order.len}
	mut v := []f32{len: 4}
	for f in 0 .. frames {
		t := f32(f) / mm.fps
		mut p := node_pos(&g.nodes[order[0]])
		if s := hips_track {
			sample_track(s, t, 3, mut v)
			p = math.vec3(v[0], v[1], v[2])
		}
		hips << r.base_rot.mul_vec3(p.mul_scalar(r.base_scale)) + r.base_pos
		for j in 0 .. order.len {
			mut q := r.skeleton.rest[j]
			if s := rotations[j] {
				sample_track(s, t, 4, mut v)
				q = math.quat(v[0], v[1], v[2], v[3]).normalize()
				if j == 0 {
					q = r.base_rot.mul_quat(q)
				}
			}
			rots << q
		}
	}
	return mm.RawClip{
		name: a.name
		hips: hips
		rots: rots
	}
}

// apply writes the matcher's root and pose to the scene's entities.
fn (r &Rig) apply(mut w ecs.World, character ecs.Entity, m &mm.Matcher) {
	if mut t := w.get_mut[transform.Transform](character) {
		t.get_mut().translation = m.root_pos
		t.get_mut().rotation = math.quat_from_rotation_y(m.root_yaw)
	}
	inv := r.base_rot.inverse()
	for j, e in r.entities {
		mut t := w.get_mut[transform.Transform](e) or { continue }
		if j == 0 {
			t.get_mut().translation = inv.mul_vec3(m.pose.hips - r.base_pos).mul_scalar(1 / r.base_scale)
			t.get_mut().rotation = inv.mul_quat(m.pose.rots[0])
		} else {
			t.get_mut().rotation = m.pose.rots[j]
		}
	}
}

// world_joints runs forward kinematics on the shown pose and returns the
// joints' positions in the world (valid until the next call).
fn (mut r Rig) world_joints(m &mm.Matcher) []math.Vec3 {
	r.skeleton.globals(m.pose.hips, m.pose.rots, mut r.gpos, mut r.grot)
	for j in 0 .. r.gpos.len {
		r.gpos[j] = mm.rotate_y(r.gpos[j], m.root_yaw) + m.root_pos
	}
	return r.gpos
}
