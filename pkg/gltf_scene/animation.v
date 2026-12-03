module gltf_scene

import volery.pkg.animation
import volery.pkg.curve
import volery.pkg.gltf
import volery.pkg.math
import volery.pkg.transform

// node_name is a node's `Name` (Bevy's `node_name`): its glTF name, or
// `GltfNode<index>` when it has none.
pub fn node_name(g &gltf.Gltf, index int) string {
	name := g.nodes[index].name
	return if name == '' { 'GltfNode${index}' } else { name }
}

// AnimationPath is a node's top-level scene node and the names from there
// down to the node (Bevy's `paths`).
pub struct AnimationPath {
pub:
	root  int
	names []string
}

// animation_paths returns every scene node's path (Bevy's `collect_path`
// over all scenes; a node reached twice keeps its first path).
pub fn animation_paths(g &gltf.Gltf) map[int]AnimationPath {
	mut paths := map[int]AnimationPath{}
	for scene in g.scenes {
		for root in scene.nodes {
			collect_path(g, root, root, [], mut paths)
		}
	}
	return paths
}

fn collect_path(g &gltf.Gltf, index int, root int, parent []string, mut paths map[int]AnimationPath) {
	if index < 0 || index >= g.nodes.len || index in paths {
		return
	}
	mut names := parent.clone()
	names << node_name(g, index)
	paths[index] = AnimationPath{root, names}
	for child in g.nodes[index].children {
		collect_path(g, child, root, names, mut paths)
	}
}

// animation_roots returns the top-level nodes whose hierarchies the
// animations target; each gets an `AnimationPlayer` when spawned.
pub fn animation_roots(g &gltf.Gltf) map[int]bool {
	paths := animation_paths(g)
	mut roots := map[int]bool{}
	for a in g.animations {
		for c in a.channels {
			if p := paths[c.node] {
				roots[p.root] = true
			}
		}
	}
	return roots
}

fn sampler_times(s gltf.GltfAnimationSampler) []f32 {
	return s.input.values.map(f32(it))
}

fn sampler_values(s gltf.GltfAnimationSampler) []f32 {
	return s.output.values.map(f32(it))
}

fn interpolation_of(s gltf.GltfAnimationSampler) animation.Interpolation {
	return match s.interpolation {
		'STEP' { .step }
		'CUBICSPLINE' { .cubic }
		else { .linear }
	}
}

// channel_curve converts one channel to a clip curve (Bevy's glTF loader:
// a single key is a constant curve over all times; LINEAR, STEP and
// CUBICSPLINE become linear, stepped and cubic keyframe curves, rotations
// slerped and cubic rotations normalized; weights become wide curves).
fn channel_curve(c gltf.GltfAnimationChannel, s gltf.GltfAnimationSampler) !animation.VariableCurve {
	times := sampler_times(s)
	values := sampler_values(s)
	interp := interpolation_of(s)
	if c.path == 'weights' {
		if times.len == 1 {
			per := if interp == .cubic { values.len / 3 } else { values.len }
			start := if interp == .cubic { per } else { 0 }
			return animation.weights_curve(animation.wide_constant_curve(values[start..start + per]))
		}
		return animation.weights_curve(animation.wide_keyframe_curve(interp, times, values)!)
	}
	kind, name := match c.path {
		'translation' { animation.ValueKind.vec3, 'translation' }
		'rotation' { animation.ValueKind.quat, 'rotation' }
		'scale' { animation.ValueKind.vec3, 'scale' }
		else { return error('gltf_scene: unknown animation path ${c.path}') }
	}
	field := if kind == .quat {
		animation.animated_field[transform.Transform, math.Quat](name)
	} else {
		animation.animated_field[transform.Transform, math.Vec3](name)
	}
	if times.len == 1 {
		w := kind.width()
		start := if interp == .cubic { w } else { 0 }
		mut v := animation.AnimValue{
			kind: kind
		}
		for i in 0 .. w {
			v.v[i] = values[start + i]
		}
		return animation.animatable_curve(field, animation.ConstantCurve{curve.interval_everywhere, v})
	}
	return animation.animatable_curve(field, animation.keyframes_from_flat(kind, interp, times,
		values)!)
}

// animation_clips converts the document's animations to clips (Bevy's
// glTF loader), with each animation's name. Channels whose node is not
// in any scene are skipped, as Bevy warns and skips them.
pub fn animation_clips(g &gltf.Gltf) !([]animation.AnimationClip, []string) {
	paths := animation_paths(g)
	mut clips := []animation.AnimationClip{}
	mut names := []string{}
	for a in g.animations {
		mut clip := animation.AnimationClip{}
		for c in a.channels {
			p := paths[c.node] or { continue }
			vc := channel_curve(c, a.samplers[c.sampler])!
			clip.add_curve_to_target(animation.target_id_from_names(p.names), vc)
		}
		clips << clip
		names << a.name
	}
	return clips, names
}

// inverse_bindposes returns a skin's inverse bind matrices, identity when
// absent (glTF's rule).
pub fn inverse_bindposes(skin gltf.GltfSkin) []math.Mat4 {
	mut out := []math.Mat4{cap: skin.joints.len}
	for i in 0 .. skin.joints.len {
		if m := skin.inverse_bind_matrices {
			mut cols := [16]f32{}
			for k in 0 .. 16 {
				cols[k] = f32(m.values[i * 16 + k])
			}
			out << math.mat4_from_cols_array(cols)
		} else {
			out << math.mat4_identity
		}
	}
	return out
}
