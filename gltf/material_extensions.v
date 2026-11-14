module gltf

import x.json2

// Extension textures retain their Khronos channels and transforms, even when
// an engine converter cannot represent them. Absence differs from zero factors.
pub struct GltfAnisotropy {
pub:
	strength f32
	rotation f32
	texture  TextureInfo
}

pub struct GltfClearcoat {
pub:
	factor            f32
	roughness         f32
	texture           TextureInfo
	roughness_texture TextureInfo
	normal_texture    TextureInfo
	normal_scale      f32 = 1
}

pub struct GltfSpecular {
pub:
	factor        f32   = 1
	color         []f32 = [f32(1), 1, 1]
	texture       TextureInfo
	color_texture TextureInfo
}

fn read_material_extensions(ext map[string]json2.Any, count int, mut material GltfMaterial) ! {
	if 'KHR_materials_anisotropy' in ext {
		e := meta_obj(ext, 'KHR_materials_anisotropy')!
		value := GltfAnisotropy{
			strength: meta_float(e, 'anisotropyStrength', 0)!
			rotation: meta_float(e, 'anisotropyRotation', 0)!
			texture:  meta_texture(e, 'anisotropyTexture', count)!
		}
		meta_unit([value.strength], 'anisotropyStrength')!
		material.anisotropy = value
	}
	if 'KHR_materials_clearcoat' in ext {
		e := meta_obj(ext, 'KHR_materials_clearcoat')!
		value := GltfClearcoat{
			factor:            meta_float(e, 'clearcoatFactor', 0)!
			roughness:         meta_float(e, 'clearcoatRoughnessFactor', 0)!
			texture:           meta_texture(e, 'clearcoatTexture', count)!
			roughness_texture: meta_texture(e, 'clearcoatRoughnessTexture', count)!
			normal_texture:    meta_texture(e, 'clearcoatNormalTexture', count)!
			normal_scale:      meta_float(meta_obj(e, 'clearcoatNormalTexture')!, 'scale', 1)!
		}
		meta_unit([value.factor, value.roughness], 'clearcoat factors')!
		material.clearcoat = value
	}
	if 'KHR_materials_specular' in ext {
		e := meta_obj(ext, 'KHR_materials_specular')!
		value := GltfSpecular{
			factor:        meta_float(e, 'specularFactor', 1)!
			color:         meta_vector(e, 'specularColorFactor', [f32(1), 1, 1], 3)!
			texture:       meta_texture(e, 'specularTexture', count)!
			color_texture: meta_texture(e, 'specularColorTexture', count)!
		}
		meta_unit([value.factor], 'specularFactor')!
		meta_unit(value.color, 'specularColorFactor')!
		material.specular = value
	}
	if 'KHR_materials_ior' in ext {
		e := meta_obj(ext, 'KHR_materials_ior')!
		value := meta_float(e, 'ior', 1.5)!
		if value < 1 {
			return error('ior: must be at least 1')
		}
		material.ior = value
	}
}
