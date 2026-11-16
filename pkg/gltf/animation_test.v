module gltf

import x.json2

fn deform_test_object(text string) !map[string]json2.Any {
	return meta_object(json2.decode[json2.Any](text)!, 'test')
}

fn deform_test_sampler(times []f64, kind string, count int, interpolation string) GltfAnimationSampler {
	mut values := []f64{}
	if kind == 'VEC4' {
		for _ in 0 .. count {
			values << [f64(0), 0, 0, 1]
		}
	}
	return GltfAnimationSampler{
		input:         AccessorData{
			count:          times.len
			components:     1
			component_type: 5126
			kind:           'SCALAR'
			values:         times
			min:            if times.len > 0 { [times[0]] } else { []f64{} }
			max:            if times.len > 0 { [times[times.len - 1]] } else { []f64{} }
		}
		output:        AccessorData{
			count:          count
			component_type: 5126
			kind:           kind
			values:         values
		}
		interpolation: interpolation
	}
}

fn test_deformation_float_accessor_validation() ! {
	deform_float_accessor(AccessorData{
		component_type: 5126
		kind:           'MAT4'
	}, 'MAT4', 'test')!
	for invalid in [
		AccessorData{ component_type: 5123, kind: 'MAT4' },
		AccessorData{ component_type: 5126, kind: 'VEC4' },
		AccessorData{ component_type: 5126, kind: 'MAT4', normalized: true },
	] {
		mut rejected := false
		deform_float_accessor(invalid, 'MAT4', 'test') or { rejected = true }
		assert rejected
	}
}

fn test_deformation_skin_joints_and_skeleton() ! {
	reader := Reader{}
	skin := reader.deform_skin(deform_test_object('{"name":"rig","joints":[1,2],"skeleton":0,"extras":{"rig":true}}')!,
		3)!
	assert skin.joints == [1, 2]
	assert skin.skeleton == 0
	assert skin.inverse_bind_matrices == none
	assert (skin.extras or { panic('missing extras') }).as_map().len == 1
	without_root := reader.deform_skin(deform_test_object('{"joints":[0]}')!, 1)!
	assert without_root.skeleton == -1
	for text in [
		'{}',
		'{"joints":[]}',
		'{"joints":[0,0]}',
		'{"joints":[3]}',
		'{"joints":[0.5]}',
		'{"joints":[0],"skeleton":3}',
		'{"joints":[0],"inverseBindMatrices":-1}',
	] {
		mut rejected := false
		reader.deform_skin(deform_test_object(text)!, 3) or { rejected = true }
		assert rejected, text
	}
	mut out := Gltf{
		nodes: [GltfNode{}, GltfNode{}]
	}
	reader.read_deformation(deform_test_object('{"skins":[{"joints":[0,1]}]}')!, mut out)!
	assert out.skins.len == 1
	assert out.skins[0].joints == [0, 1]
}

fn test_deformation_sampler_times_and_interpolation() ! {
	for interpolation in ['LINEAR', 'STEP', 'CUBICSPLINE'] {
		deform_validate_sampler(deform_test_sampler([f64(0), 0.25, 1], 'VEC3', 3,
			interpolation))!
	}
	for times in [
		[]f64{},
		[f64(-1), 0],
		[f64(0), 0],
		[f64(1), 0],
	] {
		mut rejected := false
		deform_validate_sampler(deform_test_sampler(times, 'VEC3', 3, 'LINEAR')) or {
			rejected = true
		}
		assert rejected
	}
	mut rejected := false
	deform_validate_sampler(deform_test_sampler([f64(0)], 'VEC3', 1, 'BEZIER')) or {
		rejected = true
	}
	assert rejected
}

fn test_deformation_channel_shapes_and_counts() ! {
	nodes := [GltfNode{}]
	for path in ['translation', 'scale', 'rotation'] {
		kind := if path == 'rotation' { 'VEC4' } else { 'VEC3' }
		for interpolation in ['LINEAR', 'STEP', 'CUBICSPLINE'] {
			count := if interpolation == 'CUBICSPLINE' { 6 } else { 2 }
			samplers := [deform_test_sampler([f64(0), 1], kind, count, interpolation)]
			obj := deform_test_object('{"sampler":0,"target":{"node":0,"path":"${path}"}}')!
			channel := deform_channel(obj, samplers, nodes, []GltfMesh{})!
			assert channel.node == 0
			assert channel.path == path
			wrong := [deform_test_sampler([f64(0), 1], kind, count + 1, interpolation)]
			mut rejected := false
			deform_channel(obj, wrong, nodes, []GltfMesh{}) or { rejected = true }
			assert rejected
		}
	}
	for target in [
		'{"sampler":1,"target":{"node":0,"path":"translation"}}',
		'{"sampler":0,"target":{"node":1,"path":"translation"}}',
		'{"sampler":0,"target":{"node":0,"path":"unknown"}}',
		'{"target":{"node":0,"path":"translation"}}',
		'{"sampler":0}',
		'{"sampler":0,"target":{"node":0,"path":"rotation"}}',
	] {
		mut rejected := false
		deform_channel(deform_test_object(target)!,
			[deform_test_sampler([f64(0)], 'VEC3', 1, 'LINEAR')], nodes, []GltfMesh{}) or {
			rejected = true
		}
		assert rejected
	}
}

fn test_deformation_morph_arity_and_matrix_targets() ! {
	meshes := [
		GltfMesh{
			primitives: [GltfPrimitive{}, GltfPrimitive{
				targets: [map[string]AccessorData{}, map[string]AccessorData{}]
			}, GltfPrimitive{}]
		},
	]
	nodes := [GltfNode{ mesh: 0 }]
	obj := deform_test_object('{"sampler":0,"target":{"node":0,"path":"weights"}}')!
	deform_channel(obj, [deform_test_sampler([f64(0), 1], 'SCALAR', 12, 'CUBICSPLINE')],
		nodes, meshes)!
	mut rejected := false
	deform_channel(obj, [deform_test_sampler([f64(0), 1], 'SCALAR', 6, 'CUBICSPLINE')],
		nodes, meshes) or { rejected = true }
	assert rejected
	rejected = false
	deform_channel(deform_test_object('{"sampler":0,"target":{"node":0,"path":"translation"}}')!,
		[deform_test_sampler([f64(0)], 'VEC3', 1, 'LINEAR')],
		[GltfNode{ matrix: []f32{len: 16} }], []GltfMesh{}) or { rejected = true }
	assert rejected
	// A missing optional target.node is retained as an ignored channel.
	channel := deform_channel(deform_test_object('{"sampler":0,"target":{"path":"weights"}}')!,
		[deform_test_sampler([f64(0), 1], 'SCALAR', 4, 'LINEAR')], nodes, meshes)!
	assert channel.node == -1
}

fn test_deformation_timestamp_bounds_required() {
	sampler := deform_test_sampler([f64(0), 1], 'VEC3', 2, 'LINEAR')
	for input in [
		AccessorData{ ...sampler.input, min: []f64{} },
		AccessorData{ ...sampler.input, max: []f64{} },
	] {
		mut rejected := false
		deform_validate_sampler(GltfAnimationSampler{ ...sampler, input: input }) or {
			rejected = true
		}
		assert rejected
	}
}

fn test_deformation_normalized_channel_outputs() ! {
	for component_type in [5120, 5121, 5122, 5123] {
		for path in ['rotation', 'weights'] {
			kind := if path == 'rotation' { 'VEC4' } else { 'SCALAR' }
			base := deform_test_sampler([f64(0)], kind, 1, 'LINEAR')
			sampler := GltfAnimationSampler{
				...base
				output: AccessorData{ ...base.output, component_type: component_type, normalized: true }
			}
			deform_validate_sampler(sampler)!
			deform_channel_output(sampler, kind, path)!
			mut rejected := false
			deform_channel_output(GltfAnimationSampler{
				...sampler
				output: AccessorData{ ...sampler.output, normalized: false }
			}, kind, path) or { rejected = true }
			assert rejected
		}
		for path in ['translation', 'scale'] {
			base := deform_test_sampler([f64(0)], 'VEC3', 1, 'LINEAR')
			mut rejected := false
			deform_channel_output(GltfAnimationSampler{
				...base
				output: AccessorData{ ...base.output, component_type: component_type, normalized: true }
			}, 'VEC3', path) or { rejected = true }
			assert rejected
		}
	}
}

fn test_deformation_rotation_key_values_and_cubic_tangents() ! {
	for interpolation in ['LINEAR', 'STEP', 'CUBICSPLINE'] {
		count := if interpolation == 'CUBICSPLINE' { 3 } else { 1 }
		base := deform_test_sampler([f64(0)], 'VEC4', count, interpolation)
		valid := if interpolation == 'CUBICSPLINE' {
			// Tangents are derivatives and need not have unit length.
			[f64(10), 20, 30, 40, 0, 0, 0, 1, 0, 0, 0, 0]
		} else {
			[f64(0), 0, 0, 1]
		}
		deform_channel_output(GltfAnimationSampler{
			...base
			output: AccessorData{ ...base.output, values: valid }
		}, 'VEC4', 'rotation')!
		for invalid in [f64(0), 2] {
			mut values := valid.clone()
			values[if interpolation == 'CUBICSPLINE' { 7 } else { 3 }] = invalid
			mut rejected := false
			deform_channel_output(GltfAnimationSampler{
				...base
				output: AccessorData{ ...base.output, values: values }
			}, 'VEC4', 'rotation') or { rejected = true }
			assert rejected
		}
	}
	// Independent byte rounding perturbs the norm of a valid rotation.
	base := deform_test_sampler([f64(0)], 'VEC4', 1, 'LINEAR')
	deform_channel_output(GltfAnimationSampler{
		...base
		output: AccessorData{
			...base.output
			component_type: 5120
			normalized:     true
			values:         [f64(90) / 127, 0, 0, f64(90) / 127]
		}
	}, 'VEC4', 'rotation')!
}
