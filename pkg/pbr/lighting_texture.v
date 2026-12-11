module pbr

import volery.pkg.image
import volery.pkg.math
import volery.pkg.mesh

// I4 binding ABI: group0 light texture0/sampler0 and reserved uniform block6.
// Canonical view0/globals1/mesh2/material3 uniform slots are unchanged.
pub const physical_light_view_slot = 0
pub const physical_light_sampler_slot = 0
pub const physical_light_uniform_slot = 6

// PackedPhysicalLighting is CPU upload data, not GPU resource ownership.
// uniform is four std140 vec4s: ambient/count, grid/enabled,
// near/far/perspective/cell_count, and ambient-affects-lightmapped with the
// view's contact-shadow steps, thickness and length. Never a 256-light UBO.
pub struct PackedPhysicalLighting {
pub:
	texture image.Image
	uniform [16]f32
}

// uniform_bytes returns the four std140 metadata vec4s as upload bytes.
pub fn (p &PackedPhysicalLighting) uniform_bytes() []u8 {
	return mesh.float32(p.uniform[..]).data
}

// light_texel_flags is texel 3's y: bit 1 contact shadows, bit 2
// volumetric (Bevy's light flags), as an exact float.
fn light_texel_flags(l PhysicalLight) f32 {
	mut flags := f32(0)
	if l.contact_shadows {
		flags += 1
	}
	if l.volumetric {
		flags += 2
	}
	return flags
}

// pack_physical_lighting uses exactly one RGBA32F row for 256 four-texel light
// records (texel 3: spot offset, flags (`light_texel_flags`), 1 + light-texture record, radius) and zero or more mask rows starting at row1 on ALL backends. Four
// texels/cell store sixteen numeric u16 masks. Every integer is exactly
// representable as f32, including bit255 (word15 bit15).
// Default/empty data produces a valid zero-filled 1024x1 texture and zero count.
pub fn pack_physical_lighting(data PhysicalLighting) !PackedPhysicalLighting {
	mut values := []f32{}
	uniform := pack_physical_lighting_into(data, mut values)!
	return packed_physical_lighting(values, uniform)
}

// packed_physical_lighting wraps texels packed by `pack_physical_lighting_into`;
// the texture's bytes are `values`' own memory, not a copy.
fn packed_physical_lighting(values []f32, uniform [16]f32) PackedPhysicalLighting {
	return PackedPhysicalLighting{
		texture: image.Image{
			width:   1024
			height:  u32(values.len / 4096)
			format:  .rgba32_float
			data:    unsafe { voidptr(values.data).vbytes(values.len * 4) }
			sampler: image.ImageSampler{
				is_default: false
				descriptor: image.ImageSamplerDescriptor{
					min_filter: .nearest
					mag_filter: .nearest
				}
			}
		}
		uniform: uniform
	}
}

// f32_zeros makes `a` `n` zeros, reusing its storage.
fn f32_zeros(mut a []f32, n int) {
	a.clear()
	a.ensure_cap(n)
	unsafe {
		a.grow_len(n)
		vmemset(a.data, 0, n * 4)
	}
}

// pack_physical_lighting_into packs `data` as `pack_physical_lighting` does,
// into `values` (cleared first, its storage reused, so a view's texels need
// no new allocation once it has packed once), and returns the uniform.
pub fn pack_physical_lighting_into(data PhysicalLighting, mut values []f32) ![16]f32 {
	if data.lights.len > 256 || !data.ambient.is_finite() || data.ambient.min_element() < 0 {
		return error('pbr: invalid physical lighting snapshot')
	}
	f32_zeros(mut values, 4096)
	for i, l in data.lights {
		validate_physical_light(l)!
		if l.kind == .rect {
			// position, kind; right axis, 1/range²; luminance, up.x;
			// up.yz, width, height.
			record := [l.position.x, l.position.y, l.position.z, f32(l.kind), l.direction.x,
				l.direction.y, l.direction.z, l.inverse_range_squared, l.radiance.x, l.radiance.y,
				l.radiance.z, l.up.x, l.up.y, l.up.z, l.width, l.height]!
			for k in 0 .. 16 {
				values[i * 16 + k] = record[k]
			}
			continue
		}
		mut record := [l.position.x, l.position.y, l.position.z, f32(l.kind), l.direction.x,
			l.direction.y, l.direction.z, l.inverse_range_squared, l.radiance.x, l.radiance.y,
			l.radiance.z, l.spot_scale, l.spot_offset, light_texel_flags(l), f32(0), l.radius]!
		if l.kind == .directional {
			// A directional light has no cone: texel 2's w and texel 3's x
			// hold its sun disk's intensity and angular size (T11x).
			record[11], record[12] = l.sun_disk.intensity, l.sun_disk.angular_size
		}
		// Texel 3's z: 1 + the light's texture record (T11p), 0 for none.
		if l.texture >= 0 && l.texture < data.textures.len && data.textures[l.texture].layer >= 0 {
			record[14] = f32(l.texture + 1)
		}
		for k in 0 .. 16 {
			values[i * 16 + k] = record[k]
		}
	}
	mut uniform := [16]f32{}
	uniform[0], uniform[1], uniform[2] = data.ambient.x, data.ambient.y, data.ambient.z
	uniform[3] = f32(data.lights.len)
	uniform[12] = if data.ambient_affects_lightmapped { f32(1) } else { f32(0) }
	if cs := data.contact_shadows {
		if !math.Vec2{cs.thickness, cs.length}.is_finite() || cs.thickness < 0 || cs.length < 0 {
			return error('pbr: invalid ContactShadows settings')
		}
		// reserved.yzw: linear steps (0 is off), thickness, length.
		uniform[13], uniform[14], uniform[15] = f32(cs.linear_steps), cs.thickness, cs.length
	}
	if clusters := data.clusters {
		d := clusters.dimensions
		// Validate dimensions before any multiplication or allocation.
		if d.x <= 0 || d.y <= 0 || d.z <= 0 || d.x > 65536 || d.y > 65536 || d.z > 65536
			|| i64(d.x) * i64(d.y) * i64(d.z) > 65536
			|| !math.Vec2{clusters.near, clusters.far}.is_finite()
			|| clusters.far <= clusters.near || (clusters.perspective && clusters.near <= 0) {
			return error('pbr: invalid physical cluster grid')
		}
		cells := d.x * d.y * d.z
		if clusters.assignment.cell_count() != cells {
			return error('pbr: cluster assignment does not match dimensions')
		}
		mut seen := [256]bool{}
		for id in clusters.local_ids {
			if id < 0 || id >= data.lights.len || seen[id] {
				return error('pbr: invalid or duplicate global cluster light index')
			}
			if data.lights[id].kind == .directional {
				return error('pbr: directional light cannot occupy a local cluster index')
			}
			seen[id] = true
		}
		for id, l in data.lights {
			if l.kind != .directional && !seen[id] {
				return error('pbr: local light is missing from cluster index mapping')
			}
		}
		rows := (cells * 16 + 4095) / 4096
		// The masks are built as u16 words in place: every word is exact as
		// f32, so each is or-ed through its integer value.
		base := values.len
		values.ensure_cap(base + rows * 4096)
		unsafe {
			values.grow_len(rows * 4096)
			vmemset(&values[base], 0, rows * 4096 * 4)
		}
		// A flat assignment (what extraction makes) is read through its
		// offsets: a slice per cell costs more than the cell's work.
		a := clusters.assignment
		if a.offsets.len == cells + 1 {
			if a.offsets[0] < 0 || a.offsets[cells] > a.indices.len {
				return error('pbr: cluster assignment does not match dimensions')
			}
			for cell in 0 .. cells {
				for k in a.offsets[cell] .. a.offsets[cell + 1] {
					id := a.indices[k]
					if id < 0 || id >= clusters.local_ids.len {
						return error('pbr: local cluster light index out of range')
					}
					global := clusters.local_ids[id]
					w := base + cell * 16 + global / 16
					values[w] = f32(u32(values[w]) | (u32(1) << u32(global % 16)))
				}
			}
		} else {
			for cell in 0 .. cells {
				for id in a.cell(cell) {
					if id < 0 || id >= clusters.local_ids.len {
						return error('pbr: local cluster light index out of range')
					}
					global := clusters.local_ids[id]
					w := base + cell * 16 + global / 16
					values[w] = f32(u32(values[w]) | (u32(1) << u32(global % 16)))
				}
			}
		}
		uniform[4], uniform[5], uniform[6], uniform[7] = f32(d.x), f32(d.y), f32(d.z), 1
		uniform[8], uniform[9] = clusters.near, clusters.far
		uniform[10], uniform[11] = if clusters.perspective { f32(1) } else { f32(0) }, f32(cells)
	}
	// Light-texture records (T11p) follow the cluster masks, at row
	// 1 + ceil(cells * 16 / 4096), which the shader derives from the cell
	// count: four texels each, local_from_world's three rows, then layer,
	// tag, tan(outer angle).
	if data.textures.len > 256 {
		return error('pbr: more than 256 light textures')
	}
	if data.textures.any(it.layer >= 0) {
		mut rows := []f32{len: 4096}
		for i, t in data.textures {
			m := t.local_from_world
			cols := [m.x_axis.to_array(), m.y_axis.to_array(), m.z_axis.to_array(),
				m.w_axis.to_array()]
			for r in 0 .. 3 {
				for c in 0 .. 4 {
					rows[i * 16 + r * 4 + c] = cols[c][r]
				}
			}
			rows[i * 16 + 12] = f32(t.layer)
			rows[i * 16 + 13] = f32(t.tag)
			rows[i * 16 + 14] = t.tan_angle
		}
		values << rows
	}
	// Reflection-probe records (T11s), from texel 512 irradiance-volume
	// records (T11t), from texel 640 clustered-decal records (T11v) and from
	// texel 1016 the atmosphere's record (T11x) are the last row when the
	// view has any; the probe and volume counts are in block 6's
	// environment_map_info.w (probes + 16 × volumes), the decal count in
	// texel 639.
	mut has_atmosphere := false
	if _ := data.atmosphere {
		has_atmosphere = true
	}
	if data.probes.len > 0 || packed_irradiance_volumes(&data) > 0
		|| packed_clustered_decals(&data) > 0 || has_atmosphere {
		mut row := pack_reflection_probes(data.probes)!
		pack_irradiance_volumes(data.volumes, mut row)!
		pack_clustered_decals(data.decals, mut row)!
		if a := data.atmosphere {
			pack_atmosphere_record(a, mut row)
		}
		values << row
	}
	return uniform
}
