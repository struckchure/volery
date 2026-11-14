module gltf

import x.json2

fn meta_test_root(text string) !map[string]json2.Any {
	return meta_object(json2.decode[json2.Any](text)!, 'root')
}

fn test_metadata_defaults() ! {
	mut out := Gltf{}
	read_metadata(meta_test_root('{"materials":[{}],"nodes":[{}],"scenes":[{"nodes":[0]}]}')!,
		mut out)!
	assert out.default_scene == -1
	assert out.materials[0].base_color_factor == [f32(1), 1, 1, 1]
	assert out.materials[0].normal_texture.index == -1
	assert out.nodes[0].mesh == -1
	assert out.nodes[0].camera == -1
	assert out.nodes[0].skin == -1
	assert out.nodes[0].light == -1
	assert out.nodes[0].matrix.len == 0
	assert out.nodes[0].rotation == [f32(0), 0, 0, 1]
}

fn test_metadata_extensions_and_channels() ! {
	root := meta_test_root('{
		"samplers":[{"magFilter":9729,"minFilter":9987}],
		"textures":[{"sampler":0}],
		"materials":[{
			"pbrMetallicRoughness":{"baseColorTexture":{"index":0,"texCoord":1,
				"extensions":{"KHR_texture_transform":{"offset":[0.2,0.3],"rotation":0.5,"scale":[2,3],"texCoord":2}}}},
			"normalTexture":{"index":0,"scale":0.25},
			"occlusionTexture":{"index":0,"strength":0.5},
			"emissiveTexture":{"index":0},"emissiveFactor":[1,0.5,0],
			"alphaMode":"MASK","doubleSided":true,"extras":{"label":"kept"},
			"extensions":{"KHR_materials_unlit":{},"KHR_materials_emissive_strength":{"emissiveStrength":4},"vendor":{"x":1}}
		}],
		"extensions":{"KHR_lights_punctual":{"lights":[{"type":"spot","intensity":3,"range":10,"spot":{"innerConeAngle":0.1,"outerConeAngle":0.4}}]}},
		"nodes":[{"extensions":{"KHR_lights_punctual":{"light":0},"vendor":{}}}],
		"scenes":[{"nodes":[0]}],"scene":0,"extras":[1,2]
	}')!
	mut out := Gltf{}
	read_metadata(root, mut out)!
	material := out.materials[0]
	assert material.unlit
	assert material.emissive_strength == 4
	assert material.normal_scale == 0.25
	assert material.occlusion_strength == 0.5
	assert material.base_color_texture.tex_coord == 1
	assert material.base_color_texture.transform.tex_coord == 2
	assert material.base_color_texture.transform.scale == [f32(2), 3]
	assert (material.extensions or { panic('missing extensions') }).as_map()['vendor']!.as_map().len == 1
	assert (material.extras or { panic('missing extras') }).as_map().len == 1
	assert out.nodes[0].light == 0
	assert out.lights[0].range or { f32(0) } == 10
	assert out.default_scene == 0
}

fn test_metadata_camera_projections() ! {
	mut out := Gltf{}
	read_metadata(meta_test_root('{"cameras":[
		{"type":"perspective","perspective":{"yfov":1,"znear":0.1}},
		{"type":"orthographic","orthographic":{"xmag":2,"ymag":3,"znear":0,"zfar":100}}
	]}')!, mut out)!
	assert out.cameras[0].zfar == none
	assert out.cameras[0].aspect_ratio == none
	assert out.cameras[1].zfar or { f32(0) } == 100
}

fn test_metadata_rejects_invalid_values() ! {
	cases := [
		'{"materials":[{"doubleSided":1}]}',
		'{"materials":[{"pbrMetallicRoughness":{"metallicFactor":"1"}}]}',
		'{"materials":[{"pbrMetallicRoughness":{"roughnessFactor":2}}]}',
		'{"materials":[{"alphaMode":"unknown"}]}',
		'{"materials":[{"normalTexture":{}}]}',
		'{"materials":[{"normalTexture":{"index":0}}]}',
		'{"textures":[{"source":0}]}',
		'{"samplers":[{"wrapS":0}]}',
		'{"nodes":[{"mesh":0}]}',
		'{"nodes":[{"camera":-1}]}',
		'{"nodes":[{"children":[0]}]}',
		'{"nodes":[{"children":[1]},{"children":[0]}]}',
		'{"nodes":[{"children":[2]},{"children":[2]},{}]}',
		'{"nodes":[{"children":[1,1]},{}]}',
		'{"nodes":[{"children":[1]},{}],"scenes":[{"nodes":[1]}]}',
		'{"nodes":[{"translation":[0,0]}]}',
		'{"nodes":[{"rotation":[0,0,0,0]}]}',
		'{"nodes":[{"matrix":[1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1],"translation":[0,0,0]}]}',
		'{"scene":0}',
		'{"scenes":[{"nodes":[0.5]}]}',
		'{"cameras":[{"type":"perspective","perspective":{"yfov":1,"znear":1,"zfar":0.5}}]}',
		'{"cameras":[{"type":"orthographic","orthographic":{"xmag":1,"ymag":1,"zfar":2}}]}',
		'{"extensions":{"KHR_lights_punctual":{"lights":[{"type":"spot","range":0}]}}}',
		'{"extensions":{"KHR_lights_punctual":{"lights":[{"type":"spot","spot":{"innerConeAngle":0.5,"outerConeAngle":0.1}}]}}}',
		'{"nodes":[{"extensions":{"KHR_lights_punctual":{}}}]}',
		'{"materials":null}',
	]
	for text in cases {
		mut out := Gltf{}
		mut rejected := false
		read_metadata(meta_test_root(text)!, mut out) or { rejected = true }
		assert rejected, text
	}
}

fn test_metadata_scene_roots_can_be_shared_between_scenes() ! {
	mut out := Gltf{}
	read_metadata(meta_test_root('{"nodes":[{"children":[1]},{}],"scenes":[{"nodes":[0]},{"nodes":[0]}]}')!,
		mut out)!
	assert out.scenes.len == 2
}
