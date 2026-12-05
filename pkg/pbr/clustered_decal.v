// Clustered decals (Bevy's `bevy_pbr::decal::clustered`, Bevy 0.20.1, T11v).
//
// Bevy keeps the decals in a storage buffer, clusters them like lights and
// samples their images from a binding array. Volery, as for light textures
// and reflection probes (D16):
// - every view's decal images are layers of one rgba8 2D array in view 12,
//   sampled with the linear-clamp sampler 2, resampled to the largest
//   image's size; layers keep their bytes, and sRGB ones are decoded in the
//   shader;
// - each view's decals (the nearest `max_view_clustered_decals` to the
//   camera) are records in the light texture's last row, from texel
//   `clustered_decal_first_texel`, the count just before them;
// - the shader tests the view's decals per fragment instead of walking a
//   cluster's list (the CPU clusters lights only; Bevy's path without
//   storage buffers has no clustered decals at all).
// Off on GL 4.1, as Bevy's are on WebGL 2 (spec §3.2).
module pbr

import math as stdmath
import log
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.light
import volery.pkg.math
import volery.pkg.render
import volery.pkg.transform

// Binding of the decal array in the forward shader (spec §3.3).
pub const clustered_decal_view_slot = 12
pub const clustered_decal_sampler_slot = 2

// max_view_clustered_decals is how many decals a view keeps.
pub const max_view_clustered_decals = 64

// clustered_decal_first_texel is where the decal records start in the light
// texture's last row (after the probes' and volumes'); the count is in the
// texel before it.
pub const clustered_decal_first_texel = 640

// clustered_decal_texels is a decal record's size: local_from_world's three
// rows, the four image layers (-1 for none), then tag and the sRGB bits of
// the four images.
pub const clustered_decal_texels = 5

// The largest decal layer, in texels per side.
const clustered_decal_max_size = 2048

// ClusteredDecalRecord is a decal in a view (Bevy's `RenderClusteredDecal`).
pub struct ClusteredDecalRecord {
pub:
	local_from_world math.Mat4
	// images are the base colour, normal map, metallic-roughness and
	// emissive images; a zero id is none.
	images [4]asset.AssetId[image.Image]
	tag    u32
	// distance is from the camera, for choosing the nearest decals.
	distance f32
pub mut:
	// layers are the images' layers in the array, -1 for none or not
	// loaded yet.
	layers [4]int = [-1, -1, -1, -1]!
	// srgb marks the layers whose bytes are sRGB-encoded.
	srgb [4]bool
}

// has_layer reports whether any of the decal's images is in the array.
pub fn (r &ClusteredDecalRecord) has_layer() bool {
	return r.layers[0] >= 0 || r.layers[1] >= 0 || r.layers[2] >= 0 || r.layers[3] >= 0
}

fn decal_image_id(h ?asset.Handle[image.Image]) asset.AssetId[image.Image] {
	handle := h or { return asset.AssetId[image.Image]{} }
	return handle.id
}

// snapshot_clustered_decals returns the view's visible decals, nearest
// first, at most max_view_clustered_decals.
fn snapshot_clustered_decals(world &ecs.World, ids PhysicalLightingIds, view_layers camera.RenderLayers, camera_position math.Vec3) []ClusteredDecalRecord {
	mut out := []ClusteredDecalRecord{}
	for entity in world.entities_with_id(ids.clustered_decal) {
		decal := unsafe {
			&light.ClusteredDecal(world.get_by_id(entity, ids.clustered_decal) or {
				continue
			})
		}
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
		mut gt := transform.GlobalTransform{}
		if value := world.get_by_id(entity, ids.global_transform) {
			gt = unsafe { *&transform.GlobalTransform(value) }
		}
		if stdmath.abs(gt.affine.matrix3.determinant()) < 1e-12 {
			continue
		}
		position := gt.affine.translation.to_vec3()
		out << ClusteredDecalRecord{
			local_from_world: math.mat4_from_affine3a(gt.affine.inverse())
			images:           [decal_image_id(decal.base_color_texture),
				decal_image_id(decal.normal_map_texture),
				decal_image_id(decal.metallic_roughness_texture),
				decal_image_id(decal.emissive_texture)]!
			tag:              decal.tag
			distance:         position.distance(camera_position)
		}
	}
	out.sort(a.distance < b.distance)
	if out.len > max_view_clustered_decals {
		out = out[..max_view_clustered_decals].clone()
	}
	return out
}

// pack_clustered_decals writes the decals with a loaded image into `row`
// (the light texture's last row): their count at texel
// clustered_decal_first_texel - 1, then five texels each: local_from_world's
// rows; the four layers; tag and the four images' sRGB bits.
fn pack_clustered_decals(decals []ClusteredDecalRecord, mut row []f32) ! {
	packed := decals.filter(it.has_layer())
	if packed.len > max_view_clustered_decals {
		return error('pbr: more than ${max_view_clustered_decals} clustered decals in a view')
	}
	row[(clustered_decal_first_texel - 1) * 4] = f32(packed.len)
	for i, d in packed {
		o := (clustered_decal_first_texel + i * clustered_decal_texels) * 4
		m := d.local_from_world
		cols := [m.x_axis.to_array(), m.y_axis.to_array(), m.z_axis.to_array(), m.w_axis.to_array()]
		for r in 0 .. 3 {
			for c in 0 .. 4 {
				row[o + r * 4 + c] = cols[c][r]
			}
		}
		mut srgb := 0
		for k in 0 .. 4 {
			row[o + 12 + k] = f32(d.layers[k])
			if d.layers[k] >= 0 && d.srgb[k] {
				srgb |= 1 << k
			}
		}
		row[o + 16] = f32(d.tag)
		row[o + 17] = f32(srgb)
	}
}

// packed_clustered_decals returns how many of the view's decals are packed.
fn packed_clustered_decals(data &PhysicalLighting) int {
	return data.decals.filter(it.has_layer()).len
}

// ClusteredDecalLayers is the CPU side of the decal array: rgba8 layers of
// `size` x `size` texels.
pub struct ClusteredDecalLayers {
pub:
	key    string
	size   int
	layers int
	data   []u8
}

// decal_texel returns an image's texel (x, y) as 4 bytes, sRGB-encoded for
// sRGB images and linear otherwise.
fn decal_texel(img &image.Image, x int, y int) [4]u8 {
	i := y * int(img.width) + x
	return match img.format {
		.rgba8_unorm_srgb, .rgba8_unorm {
			[img.data[i * 4], img.data[i * 4 + 1], img.data[i * 4 + 2], img.data[i * 4 + 3]]!
		}
		.r8_unorm {
			[img.data[i], img.data[i], img.data[i], u8(255)]!
		}
		.rgba32_float {
			mut out := [4]u8{}
			for c in 0 .. 4 {
				v := unsafe { *(&f32(&img.data[i * 16 + c * 4])) }
				out[c] = u8(f32(stdmath.max(0, stdmath.min(1, v))) * 255 + 0.5)
			}
			out
		}
		else {
			// Formats this CPU resampler cannot read (compressed ones,
			// integers) come out opaque white.
			[u8(255), 255, 255, 255]!
		}
	}
}

// build_clustered_decal_layers resamples the decal images to one size (the
// largest, at most clustered_decal_max_size), nearest-texel, as the layers
// of an rgba8 array.
pub fn build_clustered_decal_layers(images []&image.Image, key string) !ClusteredDecalLayers {
	mut size := 1
	for img in images {
		expected := int(img.width * img.height) * img.format.bytes_per_pixel()
		if img.width == 0 || img.height == 0 || img.data.len != expected {
			return error('pbr: a clustered decal image has no pixel data in the main world')
		}
		size = int(stdmath.max(size, stdmath.max(int(img.width), int(img.height))))
	}
	size = int(stdmath.min(size, clustered_decal_max_size))
	mut data := []u8{len: images.len * size * size * 4}
	for layer, img in images {
		for y in 0 .. size {
			sy := int(stdmath.min(int(img.height) - 1, (y * int(img.height)) / size))
			for x in 0 .. size {
				sx := int(stdmath.min(int(img.width) - 1, (x * int(img.width)) / size))
				t := decal_texel(img, sx, sy)
				o := ((layer * size + y) * size + x) * 4
				data[o], data[o + 1], data[o + 2], data[o + 3] = t[0], t[1], t[2], t[3]
			}
		}
	}
	return ClusteredDecalLayers{
		key:    key
		size:   size
		layers: images.len
		data:   data
	}
}

// clustered_decals_usable reports whether the device can sample the decal
// array: not on GL 4.1 (Bevy's `clustered_decals_are_usable`, false on
// WebGL 2).
fn clustered_decals_usable() bool {
	if dialect := render.context().shader_dialect() {
		return dialect.has_storage()
	}
	return true
}

// assign_clustered_decal_layers gives every view's decal images their layers
// (one per distinct loaded image, in first-use order) and rebuilds the CPU
// layers when the images or their revisions change.
fn (mut st PhysicalLightingState) assign_clustered_decal_layers(main &ecs.World) {
	if !clustered_decals_usable() {
		mut any := false
		for _, data in st.cpu_snapshots {
			if data.decals.len > 0 {
				any = true
			}
		}
		if any && !st.decal_unusable_warned {
			st.decal_unusable_warned = true
			log.warn('pbr: clustered decals are not usable on GL 4.1 (too few image units); they are off, as Bevy has them off on WebGL 2')
		}
		return
	}
	images_ptr := main.get_resource[asset.Assets[image.Image]]() or { return }
	images := unsafe { &asset.Assets[image.Image](images_ptr) }
	mut layer_of := map[string]int{}
	mut key := ''
	mut sources := []&image.Image{}
	for _, mut data in st.cpu_snapshots {
		for mut record in data.decals {
			for k in 0 .. 4 {
				id := record.images[k]
				if id == asset.AssetId[image.Image]{} {
					continue
				}
				ck := images.cache_key(id)
				img := images.get(id) or { continue }
				if l := layer_of[ck] {
					record.layers[k] = l
					record.srgb[k] = img.format == .rgba8_unorm_srgb
					continue
				}
				if img.data.len == 0 {
					if !st.texture_warned[ck] {
						st.texture_warned[ck] = true
						log.warn('pbr: clustered decal image ${ck} has no main-world pixels (render-only asset); it is not projected')
					}
					continue
				}
				layer_of[ck] = sources.len
				record.layers[k] = sources.len
				record.srgb[k] = img.format == .rgba8_unorm_srgb
				sources << img
				revision := images.revision(id) or { u64(0) }
				key += '${ck}@${revision};'
			}
		}
	}
	if key == st.decal_layers.key {
		return
	}
	st.decal_layers = if sources.len == 0 {
		ClusteredDecalLayers{}
	} else {
		build_clustered_decal_layers(sources, key) or {
			log.error(err.msg())
			ClusteredDecalLayers{}
		}
	}
	st.decal_dirty = true
}

// prepare_clustered_decals uploads the decal array when its layers changed
// (outside any pass).
fn (mut st PhysicalLightingState) prepare_clustered_decals() {
	if !st.decal_dirty {
		return
	}
	st.decal_dirty = false
	if old := st.decal_texture {
		old.destroy()
		st.decal_texture = none
	}
	l := st.decal_layers
	if l.layers == 0 {
		return
	}
	st.decal_texture = render.create_texture(render.TextureDescriptor{
		label:     'clustered_decals'
		width:     l.size
		height:    l.size
		layers:    l.layers
		format:    .rgba8_unorm
		dimension: .d2_array
	}, l.data) or {
		log.error(err.msg())
		return
	}
}

// clustered_decals_view_key returns `mesh_key_clustered_decals` for a view
// with a decal whose image is loaded, where decals are usable.
fn clustered_decals_view_key(view u64) MeshPipelineKey {
	if !clustered_decals_usable() {
		return mesh_key_none
	}
	st := physical_lighting_state() or { return mesh_key_none }
	if st.decal_texture == none {
		return mesh_key_none
	}
	snapshot := st.cpu_snapshots[view] or { return mesh_key_none }
	if snapshot.decals.any(it.has_layer()) {
		return mesh_key_clustered_decals
	}
	return mesh_key_none
}
