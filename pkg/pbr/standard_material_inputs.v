// Renderer-neutral input validation and UV ABI for the full material slice.
// Source-only continuation: the constant adapter switches to these helpers when
// canonical late image/raster/mesh binding APIs are pulled and integrated.
module pbr

import math as stdmath
import volery.pkg.math
import volery.pkg.mesh

// standard_texture_inputs follows the preserved thirteen-slot UV ABI. Slot7 is
// reserved for the PER-ENTITY lightmap and must never be baked into a material.
// Slots0..6 use independent filtered samplers; slots8..12 use manual filtering.
fn standard_texture_inputs(m &StandardMaterial) []?MaterialTexture {
	return [m.base_color_texture, m.emissive_texture, m.metallic_roughness_texture,
		m.normal_map_texture, m.occlusion_texture, m.specular_texture, m.depth_map, ?MaterialTexture(none),
		m.anisotropy_texture, m.clearcoat_texture, m.clearcoat_roughness_texture,
		m.clearcoat_normal_texture, m.specular_color_texture]
}

fn standard_needs_tangent(m &StandardMaterial) bool {
	if _ := m.normal_map_texture { return true }
	if _ := m.depth_map { return true }
	if _ := m.clearcoat_normal_texture { return true }
	return m.anisotropy_strength > 0
}

// standard_required_attributes is a REQUIRED subset, never a replacement
// layout. The canonical pipeline still retains every available mesh attribute.
fn standard_required_attributes(m &StandardMaterial) []mesh.MeshVertexAttributeId {
	mut attributes := [mesh.attribute_position.id]
	if !m.unlit || standard_needs_tangent(m) {
		attributes << mesh.attribute_normal.id
	}
	if standard_needs_tangent(m) {
		attributes << mesh.attribute_tangent.id
	}
	mut uv0 := false
	mut uv1 := false
	for slot in standard_texture_inputs(m) {
		if texture := slot {
			if texture.channel == .uv1 {
				uv1 = true
			} else {
				uv0 = true
			}
		}
	}
	if uv0 {
		attributes << mesh.attribute_uv_0.id
	}
	if uv1 {
		attributes << mesh.attribute_uv_1.id
	}
	return attributes
}

// standard_uv_rows composes slot transform FIRST, global material transform
// SECOND, then writes two vec4 rows. row0.w selects UV0/1; row1.w is presence.
// The entity lightmap occupies rows14/15 and is patched only by bind_mesh.
fn standard_uv_rows(m &StandardMaterial) ![26][4]f32 {
	if !m.uv_transform.is_finite() {
		return error('pbr: material UV transform must be finite')
	}
	mut rows := [26][4]f32{}
	for index, slot in standard_texture_inputs(m) {
		mut transform := math.affine2_identity
		mut channel := UvChannel.uv0
		mut present := f32(0)
		if texture := slot {
			if !texture.transform.is_finite() || texture.channel !in [.uv0, .uv1] {
				return error('pbr: texture UV transform must be finite')
			}
			transform = m.uv_transform * texture.transform
			channel = texture.channel
			present = 1
		} else if index != 7 {
			transform = m.uv_transform
		}
		columns := transform.to_cols_array()
		if !transform.is_finite() {
			return error('pbr: composed texture UV transform must be finite')
		}
		if index == 6 && present == 1 {
			determinant := columns[0] * columns[3] - columns[1] * columns[2]
			if determinant == 0 || !math.Vec2{determinant, 0}.is_finite() {
				return error('pbr: parallax requires a finite invertible depth UV transform')
			}
		}
		rows[index * 2] = [columns[0], columns[2], columns[4], f32(channel)]!
		rows[index * 2 + 1] = [columns[1], columns[3], columns[5], present]!
	}
	return rows
}

fn validate_standard_inputs(m &StandardMaterial) ! {
	base := m.base_color.to_linear()
	tint := m.specular_tint.to_linear()
	for value in [
		math.Vec4{base.red, base.green, base.blue, base.alpha},
		math.Vec4{tint.red, tint.green, tint.blue, tint.alpha},
		math.Vec4{m.emissive.red, m.emissive.green, m.emissive.blue, m.emissive.alpha},
		math.Vec4{m.perceptual_roughness, m.metallic, m.reflectance, m.alpha_cutoff},
		math.Vec4{m.normal_map_scale, m.occlusion_strength, m.depth_bias, m.clearcoat_normal_scale},
		math.Vec4{m.anisotropy_strength, m.anisotropy_rotation, m.clearcoat, m.clearcoat_perceptual_roughness},
		math.Vec4{m.parallax_depth_scale, m.max_parallax_layer_count, m.lightmap_exposure, 0},
		math.Vec4{m.diffuse_transmission, m.specular_transmission, m.thickness, m.ior},
	] {
		if !value.is_finite() {
			return error('pbr: StandardMaterial inputs must be finite')
		}
	}
	if m.anisotropy_strength < 0 || m.anisotropy_strength > 1 || m.clearcoat < 0 || m.clearcoat > 1 {
		return error('pbr: anisotropy and clearcoat strengths must be in 0..1')
	}
	if m.max_parallax_layer_count < 0 || m.max_parallax_layer_count > 256
		|| m.relief_mapping_search_steps > 32 {
		return error('pbr: parallax supports 0..256 layers and at most32 relief refinement steps')
	}
	// Bevy bounds reflectance below only: its specular maps hold [0, 0.5]
	// and expect `reflectance: 2.0` to span the full range (3d/specular_tint).
	if m.reflectance < 0 || m.emissive.red < 0 || m.emissive.green < 0 || m.emissive.blue < 0
		|| m.occlusion_strength < 0 || m.occlusion_strength > 1 {
		return error('pbr: occlusion must be in 0..1, reflectance and emissive nonnegative')
	}
	if m.diffuse_transmission < 0 || m.diffuse_transmission > 1 || m.specular_transmission < 0
		|| m.specular_transmission > 1 || m.thickness < 0 {
		return error('pbr: transmissions must be in 0..1 and thickness nonnegative')
	}
	if stdmath.is_nan(m.attenuation_distance) {
		return error('pbr: attenuation distance must not be NaN')
	}
	standard_uv_rows(m)!
}

// standard_manual_address implements the exact repeat/mirrored-repeat indexing
// used by extended textures. The sampler-mode encoding is patched from CURRENT
// GpuImage descriptors at draw, not cached borrowed sampler handles.
fn standard_manual_address(coordinate int, size int, mode int) !int {
	if size <= 0 || size > 536870911 {
		return error('pbr: invalid manual texture size')
	}
	return match mode {
		0 { stdmath.max(0, stdmath.min(coordinate, size - 1)) }
		1 { ((coordinate % size) + size) % size }
		2 {
			period := size * 2
			p := ((coordinate % period) + period) % period
			if p < size { p } else { period - 1 - p }
		}
		else { return error('pbr: unsupported manual texture address mode') }
	}
}
