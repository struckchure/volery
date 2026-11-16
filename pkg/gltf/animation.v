module gltf

import math
import x.json2

// GltfSkin retains joint indices in the document's node index space.
// Absent inverse bind matrices mean identity matrices, as specified by glTF.
pub struct GltfSkin {
pub mut:
	name                  string
	joints                []int
	skeleton              int = -1
	inverse_bind_matrices ?AccessorData
	extras                ?json2.Any
}

// GltfAnimationSampler retains decoded samples, not renderer/runtime tracks.
// CUBICSPLINE output stores in-tangent, value, out-tangent for each key.
pub struct GltfAnimationSampler {
pub mut:
	input         AccessorData
	output        AccessorData
	interpolation string = 'LINEAR'
	extras        ?json2.Any
}

pub struct GltfAnimationChannel {
pub mut:
	sampler int
	node    int = -1
	path    string
	extras  ?json2.Any
}

pub struct GltfAnimation {
pub mut:
	name     string
	samplers []GltfAnimationSampler
	channels []GltfAnimationChannel
	extras   ?json2.Any
}

fn deform_float_accessor(data AccessorData, kind string, path string) ! {
	if data.component_type != 5126 || data.normalized || data.kind != kind {
		return error('${path}: expected non-normalized FLOAT ${kind} accessor')
	}
	deform_finite_samples(data, path)!
}

fn deform_finite_samples(data AccessorData, path string) ! {
	for value in data.values {
		if math.is_nan(value) || math.is_inf(value, 0) {
			return error('${path}: samples must be finite')
		}
	}
}

fn (r &Reader) deform_accessor(obj map[string]json2.Any, key string) !AccessorData {
	if key !in obj {
		return error('${key}: accessor is required')
	}
	return r.nonvertex_column(meta_int(obj, key, -1)!)
}

fn (r &Reader) deform_skin(obj map[string]json2.Any, nodes int) !GltfSkin {
	joints := meta_indices(obj, 'joints', nodes)!
	if joints.len == 0 {
		return error('skin.joints: at least one joint is required')
	}
	mut skin := GltfSkin{
		name:     meta_string(obj, 'name', '')!
		joints:   joints
		skeleton: meta_index(obj, 'skeleton', nodes)!
		extras:   meta_optional(obj, 'extras')
	}
	if 'inverseBindMatrices' in obj {
		matrices := r.deform_accessor(obj, 'inverseBindMatrices')!
		deform_float_accessor(matrices, 'MAT4', 'skin.inverseBindMatrices')!
		if matrices.count < joints.len {
			return error('skin.inverseBindMatrices: fewer matrices than joints')
		}
		skin.inverse_bind_matrices = matrices
	}
	return skin
}

fn (r &Reader) deform_sampler(obj map[string]json2.Any) !GltfAnimationSampler {
	sampler := GltfAnimationSampler{
		input:         r.deform_accessor(obj, 'input')!
		output:        r.deform_accessor(obj, 'output')!
		interpolation: meta_string(obj, 'interpolation', 'LINEAR')!
		extras:        meta_optional(obj, 'extras')
	}
	deform_validate_sampler(sampler)!
	return sampler
}

fn deform_validate_sampler(sampler GltfAnimationSampler) ! {
	if sampler.interpolation !in ['LINEAR', 'STEP', 'CUBICSPLINE'] {
		return error('animation sampler: invalid interpolation ${sampler.interpolation}')
	}
	deform_float_accessor(sampler.input, 'SCALAR', 'animation sampler input')!
	if sampler.input.count == 0 {
		return error('animation sampler input: at least one key is required')
	}
	if sampler.input.min.len != 1 || sampler.input.max.len != 1 {
		return error('animation sampler input: min and max are required')
	}
	mut previous := f64(-1)
	for time in sampler.input.values {
		if time < 0 || time <= previous {
			return error('animation sampler input: times must be nonnegative and strictly increasing')
		}
		previous = time
	}
	// Even unused samplers must not contain non-finite output values.
	deform_finite_samples(sampler.output, 'animation sampler output')!
}

fn deform_morph_count(node GltfNode, meshes []GltfMesh) !int {
	if node.mesh == -1 {
		// A target with no mesh has no known morph arity.
		return 0
	}
	meta_ref(node.mesh, meshes.len, 'animation target mesh')!
	count := mesh_morph_count(meshes[node.mesh])!
	if count == 0 {
		return error('animation weights: mesh has no morph targets')
	}
	return count
}

fn deform_channel_output(sampler GltfAnimationSampler, kind string, path string) ! {
	data := sampler.output
	if path in ['translation', 'scale'] {
		deform_float_accessor(data, kind, 'animation channel output')!
		return
	}
	is_float := data.component_type == 5126 && !data.normalized
	is_normalized := data.component_type in [5120, 5121, 5122, 5123] && data.normalized
	if data.kind != kind || (!is_float && !is_normalized) {
		return error('animation ${path}: expected FLOAT or normalized byte/short ${kind}')
	}
	deform_finite_samples(data, 'animation channel output')!
	if path != 'rotation' {
		return
	}
	// Integer normalization quantizes each component independently. Allow its
	// quantization error, but do not silently repair invalid authored rotations.
	tolerance := match data.component_type {
		5120, 5121 { 0.02 }
		5122, 5123 { 0.0002 }
		else { 0.0001 }
	}
	stride := if sampler.interpolation == 'CUBICSPLINE' { 12 } else { 4 }
	offset := if sampler.interpolation == 'CUBICSPLINE' { 4 } else { 0 }
	if i64(data.values.len) != i64(data.count) * 4 {
		return error('animation rotation: invalid quaternion sample length')
	}
	for start := offset; start < data.values.len; start += stride {
		mut norm := f64(0)
		for value in data.values[start..start + 4] {
			norm += value * value
		}
		if math.abs(norm - 1) > tolerance {
			return error('animation rotation: key values must be unit quaternions')
		}
	}
}

fn deform_channel(obj map[string]json2.Any, samplers []GltfAnimationSampler, nodes []GltfNode,
	meshes []GltfMesh) !GltfAnimationChannel {
	if 'sampler' !in obj || 'target' !in obj {
		return error('animation channel: sampler and target are required')
	}
	target := meta_obj(obj, 'target')!
	channel := GltfAnimationChannel{
		sampler: meta_index(obj, 'sampler', samplers.len)!
		node:    meta_index(target, 'node', nodes.len)!
		path:    meta_string(target, 'path', '')!
		extras:  meta_optional(obj, 'extras')
	}
	kind := match channel.path {
		'translation', 'scale' { 'VEC3' }
		'rotation' { 'VEC4' }
		'weights' { 'SCALAR' }
		else { return error('animation target: invalid path ${channel.path}') }
	}
	sampler := samplers[channel.sampler]
	deform_channel_output(sampler, kind, channel.path)!
	mut arity := 1
	if channel.node != -1 {
		node := nodes[channel.node]
		if channel.path == 'weights' {
			arity = deform_morph_count(node, meshes)!
		} else if node.matrix.len != 0 {
			return error('animation target: TRS animation cannot target a matrix node')
		}
	} else if channel.path == 'weights' {
		arity = 0
	}
	key_count := i64(sampler.input.count) * if sampler.interpolation == 'CUBICSPLINE' {
		3
	} else {
		1
	}
	if arity == 0 {
		// Without a mesh, retain ignored/unbound channels but require a whole,
		// nonempty number of morph weights per key.
		if sampler.output.count <= 0 || i64(sampler.output.count) % key_count != 0 {
			return error('animation weights: output count is not a whole number of weights per key')
		}
	} else if i64(sampler.output.count) != key_count * arity {
		return error('animation channel: output count does not match key count and target arity')
	}
	return channel
}

// read_deformation follows metadata decoding, so all node and mesh references
// can be checked. Accessors remain decoded data; this does not evaluate tracks.
fn (r &Reader) read_deformation(root map[string]json2.Any, mut out Gltf) ! {
	for value in meta_array(root, 'skins')! {
		out.skins << r.deform_skin(meta_object(value, 'skin')!, out.nodes.len)!
	}
	for value in meta_array(root, 'animations')! {
		obj := meta_object(value, 'animation')!
		mut animation := GltfAnimation{
			name:   meta_string(obj, 'name', '')!
			extras: meta_optional(obj, 'extras')
		}
		for sampler in meta_array(obj, 'samplers')! {
			animation.samplers << r.deform_sampler(meta_object(sampler, 'animation sampler')!)!
		}
		if animation.samplers.len == 0 {
			return error('animation: at least one sampler is required')
		}
		mut targets := map[string]bool{}
		for value_channel in meta_array(obj, 'channels')! {
			channel := deform_channel(meta_object(value_channel, 'animation channel')!,
				animation.samplers, out.nodes, out.meshes)!
			if channel.node != -1 {
				key := '${channel.node}:${channel.path}'
				if key in targets {
					return error('animation: duplicate channel for node ${channel.node} ${channel.path}')
				}
				targets[key] = true
			}
			animation.channels << channel
		}
		if animation.channels.len == 0 {
			return error('animation: at least one channel is required')
		}
		out.animations << animation
	}
}
