module pbr

import math as stdmath
import x.json2
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.color
import volery.pkg.gltf
import volery.pkg.image
import volery.pkg.math

fn parsed_materials(materials string) !gltf.Gltf {
	png := image.encode_png(image.Image.new_fill(1, 1, [u8(128), 64, 32, 255], .rgba8_unorm))!
	return gltf.parse(('{"asset":{"version":"2.0"},"images":[{"uri":"pixel.png"}],
		"samplers":[{"wrapS":33071,"wrapT":33648,"minFilter":9728,"magFilter":9728}],
		"textures":[{"source":0,"sampler":0},{"source":0}],
		"materials":${materials}}').bytes(), {
		'pixel.png': png
	})
}

fn test_parsed_gltf_to_real_material_image_assets_and_ownership() ! {
	g := parsed_materials('[{
		"pbrMetallicRoughness":{"baseColorFactor":[0.5,0.25,0.125,0.75],
			"metallicFactor":0.3,"roughnessFactor":0.7,
			"baseColorTexture":{"index":0,"texCoord":0,"extensions":{"KHR_texture_transform":{
				"offset":[0.2,0.3],"scale":[2,3],"rotation":1.57079632679,"texCoord":1}}},
			"metallicRoughnessTexture":{"index":0}},
		"emissiveFactor":[0.5,0.25,0.125],"emissiveTexture":{"index":0},
		"normalTexture":{"index":0,"scale":0.4,"extensions":{"KHR_texture_transform":{"offset":[0.7,0.8]}}},
		"occlusionTexture":{"index":1,"strength":0.6},"doubleSided":true,
		"alphaMode":"MASK","alphaCutoff":0.2,
		"extensions":{"KHR_materials_unlit":{},"KHR_materials_emissive_strength":{"emissiveStrength":4}}
	}]')!
	mut application := app.App.new()
	application.add_plugins(asset.AssetPlugin{})
	asset.init_asset[image.Image](mut application)
	asset.init_asset[StandardMaterial](mut application)
	world := application.world()
	mut images := asset.Assets[image.Image]{ store: world.resource[asset.Assets[image.Image]]().store }
	mut materials := asset.Assets[StandardMaterial]{ store: world.resource[asset.Assets[StandardMaterial]]().store }
	result := insert_gltf_materials(&g, mut materials, mut images, [])!
	assert result.materials.len == 1
	assert result.images.len == 3
	m := materials.get(result.materials[0].id)?
	assert m.base_color.to_linear().red == 0.5 // No sRGB transfer on glTF factors.
	assert m.base_color.to_linear().alpha == 0.75
	assert m.emissive.red == 2 && m.emissive.green == 1 && m.emissive.blue == 0.5
	// Bevy's loader leaves `emissive_exposure_weight` at 0.
	assert m.emissive.alpha == 0
	assert m.metallic == 0.3 && m.perceptual_roughness == 0.7
	assert m.alpha_mode == .mask && m.alpha_cutoff == 0.2
	assert m.double_sided && m.cull_mode == .none && m.unlit
	assert m.normal_map_scale == 0.4 && m.occlusion_strength == 0.6
	assert !m.flip_normal_map_y
	base := m.base_color_texture?
	emissive := m.emissive_texture?
	normal := m.normal_map_texture?
	orm := m.metallic_roughness_texture?
	occlusion := m.occlusion_texture?
	assert base.channel == .uv1 && normal.channel == .uv0
	assert base.handle == emissive.handle && normal.handle == orm.handle
	assert base.handle != normal.handle && normal.handle != occlusion.handle
	point := base.transform.transform_point2(math.Vec2{1, 0})
	assert stdmath.abs(point.x - 0.2) < 0.00001 && stdmath.abs(point.y - 2.3) < 0.00001
	assert normal.transform.translation == math.Vec2{0.7, 0.8}
	assert orm.transform == math.affine2_identity
	srgb := images.get(base.handle.id)?
	linear := images.get(normal.handle.id)?
	assert srgb.format == .rgba8_unorm_srgb && linear.format == .rgba8_unorm
	assert srgb.data == [u8(128), 64, 32, 255] && linear.data == srgb.data
	assert linear.sampler.descriptor.address_mode_u == .clamp_to_edge
	assert linear.sampler.descriptor.address_mode_v == .mirror_repeat
	assert linear.sampler.descriptor.min_filter == .nearest
	assert linear.sampler.descriptor.lod_max_clamp == 0
	assert images.get(occlusion.handle.id)?.sampler.descriptor.address_mode_u == .repeat
	assert materials.reference_count(result.materials[0].id) == 1
	assert images.reference_count(base.handle.id) == 3 // Result + two material slots.
	result.release()!
	assert materials.reference_count(result.materials[0].id) == 0
	assert images.reference_count(base.handle.id) == 2 // Material still owns its inputs.
	materials.remove(result.materials[0].id)?
	assert images.reference_count(base.handle.id) == 0
	assert images.reference_count(normal.handle.id) == 0
}

struct TestMaterialHandler {}

fn (_ TestMaterialHandler) name() string {
	return 'TEST_clearcoat'
}

fn (_ TestMaterialHandler) convert(source &gltf.GltfMaterial, payload map[string]json2.Any, mut material StandardMaterial) ! {
	assert source.name == 'custom'
	value := payload['amount'] or { return error('missing amount') }
	if value !is f64 {
		return error('amount must be numeric')
	}
	material.clearcoat = f32(value)
}

fn test_material_handler_and_core_alpha_defaults() ! {
	g := parsed_materials('[{},{"alphaMode":"BLEND"},
		{"name":"custom","extensions":{"TEST_clearcoat":{"amount":0.8}}}]')!
	mut images := asset.Assets.new[image.Image]()
	mut materials := asset.Assets.new[StandardMaterial]()
	result := insert_gltf_materials(&g, mut materials, mut images, [GltfMaterialHandler(TestMaterialHandler{})])!
	defaults := materials.get(result.materials[0].id)?
	assert defaults.metallic == 1 && defaults.perceptual_roughness == 1
	assert defaults.alpha_mode == .opaque && defaults.cull_mode == .back
	assert defaults.normal_map_scale == 1 && defaults.occlusion_strength == 1
	assert materials.get(result.materials[1].id)?.alpha_mode == .blend
	assert materials.get(result.materials[2].id)?.clearcoat == 0.8
	result.release()!
}

fn test_unsupported_semantics_fail_before_any_insertion() ! {
	for material in [
		'{"extensions":{"KHR_materials_transmission":{"transmissionFactor":0.5}}}',
		'{"pbrMetallicRoughness":{"baseColorTexture":{"index":0,"texCoord":2}}}',
		'{"pbrMetallicRoughness":{"baseColorTexture":{"index":0,"extensions":{"KHR_texture_transform":{"texCoord":2}}}}}',
		'{"normalTexture":{"index":0,"extensions":{"TEST_texture":{}}}}',
		'{"name":"custom","extensions":{"TEST_clearcoat":{"amount":"bad"}}}',
	] {
		// A valid earlier entry must not be inserted on a later failure.
		g := parsed_materials('[{"emissiveTexture":{"index":0}},${material}]')!
		mut images := asset.Assets.new[image.Image]()
		mut materials := asset.Assets.new[StandardMaterial]()
		if _ := insert_gltf_materials(&g, mut materials, mut images, [GltfMaterialHandler(TestMaterialHandler{})]) {
			assert false
		}
		assert images.len() == 0 && materials.len() == 0
	}
}

struct InvalidMaterialHandler {
	kind int
}

fn (_ InvalidMaterialHandler) name() string {
	return 'TEST_bad'
}

fn (handler InvalidMaterialHandler) convert(source &gltf.GltfMaterial, payload map[string]json2.Any, mut material StandardMaterial) ! {
	_ = source
	_ = payload
	match handler.kind {
		0 { material.metallic = 2 }
		1 { material.normal_map_scale = f32(stdmath.inf(1)) }
		2 { material.uv_transform.translation = math.Vec2{f32(stdmath.nan()), 0} }
		3 { material.emissive.red = f32(stdmath.nan()) }
		4 { material.specular_tint = color.linear_rgb(f32(stdmath.nan()), 1, 1) }
		5 { material.anisotropy_rotation = f32(stdmath.nan()) }
		6 { material.clearcoat_normal_scale = f32(stdmath.inf(1)) }
		12 { material.parallax_depth_scale = f32(stdmath.nan()) }
		13 { material.max_parallax_layer_count = f32(stdmath.inf(1)) }
		14 { material.lightmap_exposure = f32(stdmath.nan()) }
		else {
			texture := MaterialTexture{
				transform: math.Affine2{
					...math.affine2_identity
					translation: math.Vec2{f32(stdmath.nan()), 0}
				}
			}
			match handler.kind {
				7 { material.anisotropy_texture = texture }
				8 { material.clearcoat_texture = texture }
				9 { material.clearcoat_roughness_texture = texture }
				10 { material.clearcoat_normal_texture = texture }
				else { material.specular_color_texture = texture }
			}
		}
	}
}

fn test_invalid_handler_outputs_and_source_transforms_are_transactional() ! {
	for kind in 0 .. 15 {
		g := parsed_materials('[{"emissiveTexture":{"index":0}},{"extensions":{"TEST_bad":{}}}]')!
		mut images := asset.Assets.new[image.Image]()
		mut materials := asset.Assets.new[StandardMaterial]()
		if _ := insert_gltf_materials(&g, mut materials, mut images, [
			GltfMaterialHandler(InvalidMaterialHandler{kind}),
		]) {
			assert false, 'invalid extension output must fail before insertion'
		}
		assert images.len() == 0 && materials.len() == 0
	}
	mut g := parsed_materials('[{"pbrMetallicRoughness":{"baseColorTexture":{"index":0}}}]')!
	g.materials[0].base_color_texture.transform.scale = [f32(stdmath.inf(1)), 1]
	mut images := asset.Assets.new[image.Image]()
	mut materials := asset.Assets.new[StandardMaterial]()
	if _ := insert_gltf_materials(&g, mut materials, mut images, []) {
		assert false, 'nonfinite texture transforms must fail before insertion'
	}
	assert images.len() == 0 && materials.len() == 0
}

fn test_khronos_extension_factors_preserve_dielectric_f0() ! {
	g := parsed_materials('[{"extensions":{
		"KHR_materials_anisotropy":{"anisotropyStrength":0.7,"anisotropyRotation":-0.4},
		"KHR_materials_clearcoat":{"clearcoatFactor":0.8,"clearcoatRoughnessFactor":0.2},
		"KHR_materials_specular":{"specularFactor":0.25,"specularColorFactor":[0.25,1,0]},
		"KHR_materials_ior":{"ior":2}}}, {"extensions":{"KHR_materials_clearcoat":{}}}]')!
	mut images := asset.Assets.new[image.Image]()
	mut materials := asset.Assets.new[StandardMaterial]()
	result := insert_gltf_materials(&g, mut materials, mut images, [])!
	m := materials.get(result.materials[0].id)?
	assert m.anisotropy_strength == 0.7 && m.anisotropy_rotation == -0.4
	assert m.clearcoat == 0.8 && m.clearcoat_perceptual_roughness == 0.2
	tint := m.specular_tint.to_linear()
	f0_red := 0.16 * m.reflectance * m.reflectance * tint.red * tint.red
	assert stdmath.abs(f0_red - f32(1.0 / 9.0 * 0.25 * 0.25)) < 0.000001
	assert tint.green == 1 && tint.blue == 0
	assert materials.get(result.materials[1].id)?.clearcoat_perceptual_roughness == 0
	assert m.depth_map == none // No unrelated thickness-to-parallax mapping.
	result.release()!
}

fn test_khronos_texture_channels_sampler_colorspace_and_ownership() ! {
	g := parsed_materials('[{"extensions":{
		"KHR_materials_anisotropy":{"anisotropyStrength":1,"anisotropyTexture":{"index":0,
			"extensions":{"KHR_texture_transform":{"texCoord":1,"offset":[0.2,0.4]}}}},
		"KHR_materials_clearcoat":{"clearcoatFactor":1,"clearcoatTexture":{"index":0},
			"clearcoatRoughnessTexture":{"index":0},"clearcoatNormalTexture":{"index":0,"scale":0.3}},
		"KHR_materials_specular":{"specularTexture":{"index":0},"specularColorTexture":{"index":0}}}}]')!
	mut application := app.App.new()
	application.add_plugins(asset.AssetPlugin{})
	asset.init_asset[image.Image](mut application)
	asset.init_asset[StandardMaterial](mut application)
	world := application.world()
	mut images := asset.Assets[image.Image]{ store: world.resource[asset.Assets[image.Image]]().store }
	mut materials := asset.Assets[StandardMaterial]{ store: world.resource[asset.Assets[StandardMaterial]]().store }
	result := insert_gltf_materials(&g, mut materials, mut images, [])!
	m := materials.get(result.materials[0].id)?
	linear := m.specular_texture?
	srgb := m.specular_color_texture?
	assert m.specular_texture_encoding == .khronos
	assert m.anisotropy_texture?.channel == .uv1
	assert m.anisotropy_texture?.transform.translation == math.Vec2{0.2, 0.4}
	assert m.clearcoat_texture?.handle == linear.handle
	assert m.clearcoat_roughness_texture?.handle == linear.handle
	assert m.clearcoat_normal_texture?.handle == linear.handle
	assert m.clearcoat_normal_scale == 0.3
	assert linear.handle != srgb.handle
	assert images.get(linear.handle.id)?.format == .rgba8_unorm
	assert images.get(srgb.handle.id)?.format == .rgba8_unorm_srgb
	assert images.reference_count(linear.handle.id) == 6 // result + five slots
	result.release()!
	materials.remove(result.materials[0].id)?
	assert images.reference_count(linear.handle.id) == 0
	assert images.reference_count(srgb.handle.id) == 0
}
