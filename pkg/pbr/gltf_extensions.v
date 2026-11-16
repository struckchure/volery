module pbr

import math as stdmath
import volery.pkg.color
import volery.pkg.gltf

// Dielectric F0 is represented as 0.16 * (reflectance * tint)^2.
// Khronos factors multiply F0, not its square root. These conversions keep
// linear factors linear in F0, including the IOR baseline (default 1.5).
// No Khronos material extension defines a parallax height map; volume thickness
// is not a substitute for StandardMaterial.depth_map.
fn convert_gltf_extensions(source gltf.GltfMaterial, mut material StandardMaterial) ! {
	if value := source.anisotropy {
		material.anisotropy_strength = value.strength
		material.anisotropy_rotation = value.rotation
	}
	if value := source.clearcoat {
		material.clearcoat = value.factor
		material.clearcoat_perceptual_roughness = value.roughness
		material.clearcoat_normal_scale = value.normal_scale
	}
	ior := source.ior or { f32(1.5) }
	if !finite_gltf_factor(ior) || ior < 1 {
		return error('pbr: glTF IOR must be finite and at least 1')
	}
	material.reflectance = (ior - 1) / (ior + 1) / 0.4
	if value := source.specular {
		if value.color.len != 3 {
			return error('pbr: glTF specular color requires three components')
		}
		material.specular_texture_encoding = .khronos
		material.reflectance *= f32(stdmath.sqrt(value.factor))
		material.specular_tint = color.linear_rgb(f32(stdmath.sqrt(value.color[0])),
			f32(stdmath.sqrt(value.color[1])), f32(stdmath.sqrt(value.color[2])))
	}
}
