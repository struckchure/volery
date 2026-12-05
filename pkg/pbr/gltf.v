module pbr

import x.json2
import volery.pkg.asset
import volery.pkg.color
import volery.pkg.gltf
import volery.pkg.image
import volery.pkg.math

// GltfMaterialHandler explicitly owns conversion of one material extension.
// It runs after core conversion, in registration order, before asset insertion.
// Payload is the extension object; source retains all original material data.
pub interface GltfMaterialHandler {
	name() string
	convert(source &gltf.GltfMaterial, payload map[string]json2.Any, mut material StandardMaterial) !
}

// GltfPbrAssets maps glTF material indices and deterministic image labels to
// real assets. Plain handles are not owners. Keep this result until consumers
// establish their own ownership, then call release. Copies share the leases.
pub struct GltfPbrAssets {
pub:
	materials       []asset.Handle[StandardMaterial]
	images          map[string]asset.Handle[image.Image]
	material_owners []asset.StrongHandle[StandardMaterial]
	image_owners    []asset.StrongHandle[image.Image]
}

// release relinquishes this result's explicit leases, not consumer ownership.
pub fn (result GltfPbrAssets) release() ! {
	for owner in result.material_owners {
		owner.release()!
	}
	for owner in result.image_owners {
		owner.release()!
	}
}

enum GltfSlot {
	base_color
	emissive
	metallic_roughness
	normal
	occlusion
	anisotropy
	clearcoat
	clearcoat_roughness
	clearcoat_normal
	specular
	specular_color
}

struct GltfTextureUse {
	slot      GltfSlot
	label     string
	channel   UvChannel
	transform math.Affine2
}

struct PreparedGltfMaterial {
mut:
	material StandardMaterial
	textures []GltfTextureUse
}

// insert_gltf_materials validates/converts the complete batch before inserting
// anything. Pass the App's registered Assets resources for automatic material
// -> image dependency ownership; standalone stores still have explicit owners.
// Images are shared by texture index + colour space, not by source index:
// this preserves different samplers and colour/data interpretations.
pub fn insert_gltf_materials(g &gltf.Gltf, mut materials asset.Assets[StandardMaterial], mut images asset.Assets[image.Image], handlers []GltfMaterialHandler) !GltfPbrAssets {
	mut names := ['KHR_materials_unlit', 'KHR_materials_emissive_strength', 'KHR_materials_anisotropy',
		'KHR_materials_clearcoat', 'KHR_materials_specular', 'KHR_materials_ior']
	for handler in handlers {
		name := handler.name()
		if name == '' || name in names {
			return error('pbr: empty or duplicate material handler `${name}`')
		}
		names << name
	}
	mut prepared := []PreparedGltfMaterial{}
	mut pixels := map[string]image.Image{}
	for source in g.materials {
		mut entry := PreparedGltfMaterial{ material: convert_gltf_factors(source)! }
		convert_gltf_extensions(source, mut entry.material)!
		if extensions := source.extensions {
			if extensions !is map[string]json2.Any {
				return error('pbr: material extensions must be an object')
			}
			for name, _ in extensions {
				if name !in names {
					return error('pbr: unsupported material extension `${name}`')
				}
			}
			for handler in handlers {
				if payload := extensions[handler.name()] {
					if payload !is map[string]json2.Any {
						return error('pbr: material extension payload must be an object')
					}
					handler.convert(&source, payload, mut entry.material)!
				}
			}
		}
		anisotropy := source.anisotropy or { gltf.GltfAnisotropy{} }
		clearcoat := source.clearcoat or { gltf.GltfClearcoat{} }
		specular := source.specular or { gltf.GltfSpecular{} }
		for slot, info in [source.base_color_texture, source.emissive_texture,
			source.metallic_roughness_texture, source.normal_texture, source.occlusion_texture,
			anisotropy.texture, clearcoat.texture, clearcoat.roughness_texture,
			clearcoat.normal_texture, specular.texture, specular.color_texture] {
			if info.index == -1 {
				continue
			}
			if info.index < 0 || info.index >= g.textures.len {
				return error('pbr: texture index out of range')
			}
			if extensions := g.textures[info.index].extensions {
				if extensions !is map[string]json2.Any || extensions.as_map().len != 0 {
					return error('pbr: unsupported texture source extension')
				}
			}
			if extensions := info.extensions {
				if extensions !is map[string]json2.Any {
					return error('pbr: texture extensions must be an object')
				}
				for name, _ in extensions {
					if name != 'KHR_texture_transform' {
						return error('pbr: unsupported texture extension `${name}`')
					}
				}
			}
			uv := if info.transform.tex_coord == -1 {
				info.tex_coord
			} else {
				info.transform.tex_coord
			}
			if uv !in [0, 1] {
				return error('pbr: TEXCOORD_${uv} is not supported by StandardMaterial')
			}
			if info.transform.offset.len != 2 || info.transform.scale.len != 2 {
				return error('pbr: texture transform requires two-component offset/scale')
			}
			if !math.Vec2{info.transform.offset[0], info.transform.offset[1]}.is_finite()
				|| !math.Vec2{info.transform.scale[0], info.transform.scale[1]}.is_finite()
				|| !math.Vec2{info.transform.rotation, 0}.is_finite() {
				return error('pbr: texture transform must be finite')
			}
			srgb := slot in [0, 1, 10]
			label := 'Texture${info.index}/${if srgb { 'sRGB' } else { 'Linear' }}'
			if label !in pixels {
				pixels[label] = g.texture_image(info.index, srgb)!
			}
			entry.textures << GltfTextureUse{
				slot:      [GltfSlot.base_color, .emissive, .metallic_roughness, .normal, .occlusion,
					.anisotropy, .clearcoat, .clearcoat_roughness, .clearcoat_normal, .specular,
					.specular_color][slot]
				label:     label
				channel:   if uv == 0 { .uv0 } else { .uv1 }
				transform: math.affine2_from_scale_angle_translation(math.Vec2{info.transform.scale[0], info.transform.scale[1]},
					info.transform.rotation,
					math.Vec2{info.transform.offset[0], info.transform.offset[1]})
			}
		}
		validate_converted_material(entry.material)!
		prepared << entry
	}
	mut handles := map[string]asset.Handle[image.Image]{}
	mut image_owners := []asset.StrongHandle[image.Image]{}
	for label in pixels.keys().sorted() {
		handle := images.add(pixels[label])
		handles[label] = handle
		image_owners << images.retain(handle)!
	}
	mut material_handles := []asset.Handle[StandardMaterial]{}
	mut material_owners := []asset.StrongHandle[StandardMaterial]{}
	for entry in prepared {
		mut material := entry.material
		for usage in entry.textures {
			texture := MaterialTexture{
				handle:    handles[usage.label]
				channel:   usage.channel
				transform: usage.transform
			}
			match usage.slot {
				.base_color { material.base_color_texture = texture }
				.emissive { material.emissive_texture = texture }
				.metallic_roughness { material.metallic_roughness_texture = texture }
				.normal { material.normal_map_texture = texture }
				.occlusion { material.occlusion_texture = texture }
				.anisotropy { material.anisotropy_texture = texture }
				.clearcoat { material.clearcoat_texture = texture }
				.clearcoat_roughness { material.clearcoat_roughness_texture = texture }
				.clearcoat_normal { material.clearcoat_normal_texture = texture }
				.specular { material.specular_texture = texture }
				.specular_color { material.specular_color_texture = texture }
			}
		}
		handle := materials.add(material)
		material_handles << handle
		material_owners << materials.retain(handle)!
	}
	return GltfPbrAssets{
		materials:       material_handles
		images:          handles
		material_owners: material_owners
		image_owners:    image_owners
	}
}

fn convert_gltf_factors(source gltf.GltfMaterial) !StandardMaterial {
	if source.base_color_factor.len != 4 || source.emissive_factor.len != 3 {
		return error('pbr: invalid glTF colour factor dimensions')
	}
	for factor in source.base_color_factor {
		if !finite_gltf_factor(factor) || factor < 0 || factor > 1 {
			return error('pbr: base colour factors must be in [0, 1]')
		}
	}
	for factor in source.emissive_factor {
		if !finite_gltf_factor(factor) || factor < 0 || factor > 1 {
			return error('pbr: emissive factors must be in [0, 1]')
		}
	}
	if !finite_gltf_factor(source.emissive_strength) || source.emissive_strength < 0 {
		return error('pbr: emissive strength must be finite and nonnegative')
	}
	alpha := match source.alpha_mode {
		'OPAQUE' { AlphaMode.opaque }
		'MASK' { AlphaMode.mask }
		'BLEND' { AlphaMode.blend }
		else { return error('pbr: unsupported glTF alpha mode `${source.alpha_mode}`') }
	}
	b := source.base_color_factor
	e := source.emissive_factor
	// The emissive alpha is the exposure weight, which Bevy's loader leaves
	// at 0: glTF emission is not scaled by the camera's exposure.
	return StandardMaterial{
		base_color:           color.linear_rgba(b[0], b[1], b[2], b[3])
		emissive:             color.linear_rgba(e[0] * source.emissive_strength,
			e[1] * source.emissive_strength, e[2] * source.emissive_strength, 0).to_linear()
		metallic:             source.metallic_factor
		perceptual_roughness: source.roughness_factor
		alpha_mode:           alpha
		alpha_cutoff:         source.alpha_cutoff
		double_sided:         source.double_sided
		cull_mode:            if source.double_sided { .none } else { .back }
		unlit:                source.unlit
		normal_map_scale:     source.normal_scale
		occlusion_strength:   source.occlusion_strength
	}
}

fn finite_gltf_factor(value f32) bool {
	return math.Vec2{value, 0}.is_finite()
}

// Extension callbacks can alter core values. Validate the final prepared batch
// before inserting even its first image or material.
fn validate_converted_material(material StandardMaterial) ! {
	$for field in StandardMaterial.fields {
		$if field.typ is f32 {
			// attenuation_distance is +infinity by default (Bevy's, and
			// KHR_materials_volume's `attenuationDistance`): no absorption.
			value := material.$(field.name)
			if !finite_gltf_factor(value) && !(field.name == 'attenuation_distance' && value > 0) {
				return error('pbr: converted ${field.name} must be finite')
			}
		}
	}
	base := material.base_color.to_linear()
	for factor in [base.red, base.green, base.blue, base.alpha, material.metallic,
		material.perceptual_roughness, material.occlusion_strength, material.clearcoat,
		material.clearcoat_perceptual_roughness, material.anisotropy_strength] {
		if !finite_gltf_factor(factor) || factor < 0 || factor > 1 {
			return error('pbr: converted material factors must be finite and in [0, 1]')
		}
	}
	for factor in [material.emissive.red, material.emissive.green, material.emissive.blue] {
		if !finite_gltf_factor(factor) || factor < 0 {
			return error('pbr: converted emissive colour must be finite and nonnegative')
		}
	}
	if !finite_gltf_factor(material.normal_map_scale) || !finite_gltf_factor(material.depth_bias)
		|| !finite_gltf_factor(material.anisotropy_rotation)
		|| !finite_gltf_factor(material.clearcoat_normal_scale)
		|| !finite_gltf_factor(material.reflectance) || material.reflectance < 0
		|| !finite_gltf_factor(material.alpha_cutoff) || material.alpha_cutoff < 0
		|| !material.uv_transform.is_finite() {
		return error('pbr: converted material contains invalid uniforms')
	}
	tint := material.specular_tint.to_linear()
	for factor in [tint.red, tint.green, tint.blue] {
		if !finite_gltf_factor(factor) || factor < 0 || factor > 1 {
			return error('pbr: converted specular tint must be finite and in [0, 1]')
		}
	}
	$for field in StandardMaterial.fields {
		$if field.typ is ?MaterialTexture {
			validate_gltf_texture(material.$(field.name))!
		}
	}
}

fn validate_gltf_texture(optional ?MaterialTexture) ! {
	if texture := optional {
		if !texture.transform.is_finite() {
			return error('pbr: converted texture transform must be finite')
		}
	}
}
