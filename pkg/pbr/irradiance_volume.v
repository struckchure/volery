module pbr

import math as stdmath
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.light
import volery.pkg.math
import volery.pkg.render
import volery.pkg.transform
import log

// Irradiance volumes (Bevy's `bevy_pbr::light_probe::irradiance_volume`,
// Bevy 0.20.1): a `light.LightProbe` with a `light.IrradianceVolume` gives
// the fragments inside its box diffuse light from its voxels' ambient cubes
// (Valve's basis), blended with overlapping volumes by their falloff
// weights. As in Bevy, a view with irradiance volumes takes no diffuse light
// from environment maps; lightmaps take precedence over both.
//
// Volery differences (D16): Bevy binds each volume's 3D texture in a binding
// array; Volery packs the voxels of every view's volumes side by side along
// X into one rgba32 float 3D atlas on the CPU (view 11, the environment's
// linear-clamp sampler 2), rebuilt when an image changes, like the light
// textures. Records (eight texels each, from texel 512 of the light
// texture's last row) hold the volume's atlas offset and resolution; block
// 6's `environment_map_info.w` holds 16 × the count, added to the reflection
// probes'. As Bevy on WebGL2, irradiance volumes are off on GL 4.1. Volumes
// are tested per fragment, not clustered, as reflection probes are.

// irradiance_volume_view_slot is the atlas's view slot (spec §3.3).
pub const irradiance_volume_view_slot = 11

// irradiance_volume_first_texel is where the volume records start in the
// light texture's last row (after the reflection probes').
pub const irradiance_volume_first_texel = 512

// IrradianceVolumeRecord is one irradiance volume of a view.
pub struct IrradianceVolumeRecord {
pub:
	light_from_world    math.Mat4
	falloff             math.Vec3
	intensity           f32
	affects_lightmapped bool
	image               asset.AssetId[image.Image]
	distance            f32
pub mut:
	// offset is the volume's first column in the atlas (-1 until its
	// voxels are packed); resolution its voxel grid.
	offset     int = -1
	resolution [3]int
}

// IrradianceAtlas is every view's volumes in one 3D image.
struct IrradianceAtlas {
	key    string
	width  int
	height int
	depth  int
	data   []u8
}

// snapshot_irradiance_volumes returns the view's visible irradiance volumes,
// nearest first, at most `max_view_reflection_probes` (Bevy's
// `MAX_VIEW_LIGHT_PROBES` for each kind).
fn snapshot_irradiance_volumes(world &ecs.World, ids PhysicalLightingIds, view_layers camera.RenderLayers, camera_position math.Vec3) []IrradianceVolumeRecord {
	mut out := []IrradianceVolumeRecord{}
	for entity in world.entities_with_id(ids.irradiance_volume) {
		vp := world.get_by_id(entity, ids.irradiance_volume) or { continue }
		if value := world.get_by_id(entity, ids.inherited) {
			if !unsafe { &camera.InheritedVisibility(value) }.get() {
				continue
			}
		}
		if value := world.get_by_id(entity, ids.visibility) {
			if unsafe { *&camera.Visibility(value) } == .hidden {
				continue
			}
		}
		mut layers := camera.RenderLayers{}
		if value := world.get_by_id(entity, ids.layers) {
			layers = unsafe { *&camera.RenderLayers(value) }
		}
		if !view_layers.intersects(&layers) {
			continue
		}
		volume := unsafe { &light.IrradianceVolume(vp) }
		mut falloff := math.Vec3{}
		if value := world.get_by_id(entity, ids.light_probe) {
			falloff = unsafe { &light.LightProbe(value) }.falloff
		}
		mut gt := transform.GlobalTransform{}
		if value := world.get_by_id(entity, ids.global_transform) {
			gt = unsafe { *&transform.GlobalTransform(value) }
		}
		if stdmath.abs(gt.affine.matrix3.determinant()) < 1e-12 {
			continue
		}
		out << IrradianceVolumeRecord{
			light_from_world:    math.mat4_from_affine3a(gt.affine.inverse())
			falloff:             falloff
			intensity:           volume.intensity
			affects_lightmapped: volume.affects_lightmapped_meshes
			image:               volume.voxels.id
			distance:            gt.affine.translation.to_vec3().distance(camera_position)
		}
	}
	out.sort(a.distance < b.distance)
	if out.len > max_view_reflection_probes {
		out = out[..max_view_reflection_probes].clone()
	}
	return out
}

// irradiance_voxel reads voxel (x, y, z) of a volume image as linear RGB.
fn irradiance_voxel(img &image.Image, x int, y int, z int) [3]f32 {
	i := (z * int(img.height) + y) * int(img.width) + x
	mut out := [3]f32{}
	if img.format == .rgba32_float {
		p := unsafe { &f32(&img.data[i * 16]) }
		for c in 0 .. 3 {
			out[c] = unsafe { p[c] }
		}
	} else if img.format == .r8_unorm {
		v := f32(img.data[i]) / 255
		out = [v, v, v]!
	} else {
		// rgba8: linear bytes (sRGB volumes are not meaningful light).
		for c in 0 .. 3 {
			out[c] = f32(img.data[i * 4 + c]) / 255
		}
	}
	return out
}

// irradiance_volume_resolution validates a volume image in Bevy's layout and
// returns its voxel grid.
fn irradiance_volume_resolution(img &image.Image) ![3]int {
	if img.dimension != .d3 || img.height % 2 != 0 || img.depth % 3 != 0 || img.width == 0
		|| img.height == 0 || img.depth == 0 {
		return error('pbr: irradiance volume voxels must be a 3D image x wide, 2y high, 3z deep')
	}
	if img.data.len < int(img.width * img.height * img.depth) * img.format.bytes_per_pixel() {
		return error('pbr: irradiance volume image has too little data')
	}
	return [int(img.width), int(img.height) / 2, int(img.depth) / 3]!
}

// build_irradiance_atlas packs the volume images side by side along X.
fn build_irradiance_atlas(sources []&image.Image, key string) !IrradianceAtlas {
	mut width, mut height, mut depth := 0, 0, 0
	for img in sources {
		irradiance_volume_resolution(img)!
		width += int(img.width)
		height = int(stdmath.max(height, int(img.height)))
		depth = int(stdmath.max(depth, int(img.depth)))
	}
	if width > 2048 || height > 2048 || depth > 2048 {
		return error('pbr: irradiance volume atlas ${width}x${height}x${depth} is too large')
	}
	mut values := []f32{len: width * height * depth * 4}
	mut offset := 0
	for img in sources {
		for z in 0 .. int(img.depth) {
			for y in 0 .. int(img.height) {
				for x in 0 .. int(img.width) {
					v := irradiance_voxel(img, x, y, z)
					o := ((z * height + y) * width + offset + x) * 4
					values[o], values[o + 1], values[o + 2], values[o + 3] = v[0], v[1], v[2], 1
				}
			}
		}
		offset += int(img.width)
	}
	return IrradianceAtlas{
		key:    key
		width:  width
		height: height
		depth:  depth
		data:   unsafe { (&u8(values.data)).vbytes(values.len * 4).clone() }
	}
}

// assign_irradiance_atlas places every view's volumes in the shared atlas
// (one column range per image) and rebuilds it when an image changed.
fn (mut st PhysicalLightingState) assign_irradiance_atlas(main &ecs.World) {
	images_ptr := main.get_resource[asset.Assets[image.Image]]() or { return }
	images := unsafe { &asset.Assets[image.Image](images_ptr) }
	mut offset_of := map[string]int{}
	mut resolution_of := map[string][3]int{}
	mut key := ''
	mut sources := []&image.Image{}
	mut next := 0
	for _, mut data in st.cpu_snapshots {
		for mut record in data.volumes {
			ck := images.cache_key(record.image)
			if o := offset_of[ck] {
				record.offset = o
				record.resolution = resolution_of[ck] or { [0, 0, 0]! }
				continue
			}
			img := images.get(record.image) or { continue }
			res := irradiance_volume_resolution(img) or {
				if !st.texture_warned['irradiance:${ck}'] {
					st.texture_warned['irradiance:${ck}'] = true
					log.warn('${err.msg()} (${ck}); the volume is ignored')
				}
				continue
			}
			offset_of[ck] = next
			resolution_of[ck] = res
			record.offset = next
			record.resolution = res
			next += res[0]
			sources << img
			revision := images.revision(record.image) or { u64(0) }
			key += '${ck}@${revision};'
		}
	}
	if key == st.irradiance_atlas.key {
		return
	}
	st.irradiance_atlas = if sources.len == 0 {
		IrradianceAtlas{}
	} else {
		build_irradiance_atlas(sources, key) or {
			log.error(err.msg())
			IrradianceAtlas{
				key: key
			}
		}
	}
	st.irradiance_dirty = true
}

// prepare_irradiance_atlas uploads the atlas when it changed.
fn (mut st PhysicalLightingState) prepare_irradiance_atlas() {
	if !st.irradiance_dirty {
		return
	}
	st.irradiance_dirty = false
	if old := st.irradiance_texture {
		old.destroy()
		st.irradiance_texture = none
	}
	a := st.irradiance_atlas
	if a.width == 0 {
		return
	}
	st.irradiance_texture = render.create_texture(render.TextureDescriptor{
		label:     'irradiance_volume_atlas'
		width:     a.width
		height:    a.height
		layers:    a.depth
		format:    .rgba32_float
		dimension: .d3
	}, a.data) or {
		log.error(err.msg())
		return
	}
}

// pack_irradiance_volumes writes the packed volumes' records into the last
// row from texel 512, eight texels each: light_from_world's rows; falloff
// and intensity; atlas offset and resolution; 1 when it affects lightmapped
// meshes. It returns the number written.
fn pack_irradiance_volumes(volumes []IrradianceVolumeRecord, mut row []f32) !int {
	mut n := 0
	for v in volumes {
		if v.offset < 0 {
			continue
		}
		if !v.falloff.is_finite() || !math.Vec2{v.intensity, 0}.is_finite() || v.intensity < 0 {
			return error('pbr: invalid irradiance volume')
		}
		o := (irradiance_volume_first_texel + n * reflection_probe_texels) * 4
		m := v.light_from_world
		cols := [m.x_axis.to_array(), m.y_axis.to_array(), m.z_axis.to_array(), m.w_axis.to_array()]
		for r in 0 .. 3 {
			for c in 0 .. 4 {
				row[o + r * 4 + c] = cols[c][r]
			}
		}
		row[o + 12], row[o + 13], row[o + 14], row[o + 15] = v.falloff.x, v.falloff.y, v.falloff.z, v.intensity
		row[o + 16], row[o + 17], row[o + 18], row[o + 19] = f32(v.offset), f32(v.resolution[0]), f32(v.resolution[1]), f32(v.resolution[2])
		row[o + 20] = if v.affects_lightmapped { f32(1) } else { f32(0) }
		n++
	}
	return n
}

// irradiance_volume_view_key returns `mesh_key_irradiance_volume` for a view
// with packed irradiance volumes, except on GL 4.1 (Bevy's WebGL2 rule).
fn irradiance_volume_view_key(view u64) MeshPipelineKey {
	if dialect := render.context().shader_dialect() {
		if !dialect.has_storage() {
			return mesh_key_none
		}
	}
	st := physical_lighting_state() or { return mesh_key_none }
	if st.irradiance_texture == none {
		return mesh_key_none
	}
	snapshot := st.cpu_snapshots[view] or { return mesh_key_none }
	if snapshot.volumes.any(it.offset >= 0) {
		return mesh_key_irradiance_volume
	}
	return mesh_key_none
}

// packed_irradiance_volumes returns how many of the view's volumes are
// packed (their records written).
fn packed_irradiance_volumes(data &PhysicalLighting) int {
	return data.volumes.filter(it.offset >= 0).len
}
