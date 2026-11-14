module gltf

fn test_typed_required_material_extensions_and_defaults() ! {
	g := parse('{"asset":{"version":"2.0"},
		"extensionsUsed":["KHR_materials_anisotropy","KHR_materials_clearcoat","KHR_materials_specular","KHR_materials_ior"],
		"extensionsRequired":["KHR_materials_anisotropy","KHR_materials_clearcoat","KHR_materials_specular","KHR_materials_ior"],
		"materials":[{"extensions":{"KHR_materials_anisotropy":{"anisotropyStrength":0.8,"anisotropyRotation":-1.2},
		"KHR_materials_clearcoat":{},"KHR_materials_specular":{},"KHR_materials_ior":{}}}]}'.bytes(), {})!
	m := g.materials[0]
	assert m.anisotropy?.strength == 0.8
	assert m.anisotropy?.rotation == -1.2
	assert m.anisotropy?.texture.index == -1
	assert m.clearcoat?.factor == 0
	assert m.clearcoat?.roughness == 0
	assert m.specular?.factor == 1
	assert m.specular?.color == [f32(1), 1, 1]
	assert m.ior? == 1.5
}

fn test_material_extension_payload_validation() {
	for payload in [
		'"KHR_materials_anisotropy":{"anisotropyStrength":1.1}',
		'"KHR_materials_anisotropy":{"anisotropyRotation":"bad"}',
		'"KHR_materials_clearcoat":{"clearcoatRoughnessFactor":-1}',
		'"KHR_materials_clearcoat":{"clearcoatNormalTexture":{"index":0}}',
		'"KHR_materials_specular":{"specularColorFactor":[1,2,1]}',
		'"KHR_materials_specular":{"specularFactor":false}',
		'"KHR_materials_ior":{"ior":0.5}',
		'"KHR_materials_ior":null',
	] {
		if _ := parse(('{"asset":{"version":"2.0"},"materials":[{"extensions":{${payload}}}]}').bytes(), {}) {
			assert false, payload
		}
	}
}

fn test_extension_declarations_are_unique_and_required_is_subset_of_used() {
	for declarations in [
		'"extensionsUsed":["KHR_materials_ior","KHR_materials_ior"]',
		'"extensionsUsed":["KHR_materials_ior"],"extensionsRequired":["KHR_materials_ior","KHR_materials_ior"]',
		'"extensionsRequired":["KHR_materials_ior"]',
		'"extensionsUsed":[""]',
		'"extensionsUsed":[7]',
		'"extensionsUsed":[]',
		'"extensionsRequired":[]',
	] {
		if _ := parse(('{"asset":{"version":"2.0"},${declarations}}').bytes(), {}) {
			assert false, declarations
		}
	}
}
