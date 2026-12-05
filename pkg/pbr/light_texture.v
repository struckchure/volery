// Light textures (Bevy's `PointLightTexture`, `SpotLightTexture` and
// `DirectionalLightTexture`, `pbr_light_textures`, T11p).
//
// Bevy stores each mask as a clustered decal and samples it from a binding
// array. Volery packs the masks of every view into one 2D-array texture
// (D16) in view 9, sampled with the linear-clamp sampler 2, and gives each
// textured light a record (local_from_world and the array layer) in extra
// rows of the view's light table, after the cluster masks. The layers are
// rgba8 sRGB at the largest mask's size; only R is read, as in Bevy.
module pbr

import math as stdmath
import log
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.light
import volery.pkg.math
import volery.pkg.render
import volery.pkg.transform

// Binding of the light-texture array in the forward shader (spec §3.3).
pub const light_textures_view_slot = 9
pub const light_textures_sampler_slot = 2

// The largest layer, in texels per side.
const light_texture_max_size = 2048

// LightTextureRecord is a light's mask: Bevy's `RenderClusteredDecal` for a
// light texture.
pub struct LightTextureRecord {
pub:
	image            asset.AssetId[image.Image]
	local_from_world math.Mat4
	// tag is the point light's cubemap layout, or 1 for a tiled directional
	// texture (Bevy's decal tag).
	tag int
	// tan_angle is a spot light's tan(outer angle).
	tan_angle f32
pub mut:
	// layer is the mask's layer in the array; -1 until the image is loaded.
	layer int = -1
}

// light_texture_record returns the mask of a directional (kind 0), point (1)
// or spot (2) light, if it has one. `value` is the light component.
fn light_texture_record(world &ecs.World, ids PhysicalLightingIds, entity ecs.Entity, kind int, gt transform.GlobalTransform, value voidptr) ?LightTextureRecord {
	local_from_world := math.mat4_from_affine3a(gt.affine.inverse())
	if kind == 0 {
		p := world.get_by_id(entity, ids.dir_texture) or { return none }
		t := unsafe { &light.DirectionalLightTexture(p) }
		return LightTextureRecord{
			image:            t.image.id
			local_from_world: local_from_world
			tag:              if t.tiled { 1 } else { 0 }
		}
	}
	if kind == 1 {
		p := world.get_by_id(entity, ids.point_texture) or { return none }
		t := unsafe { &light.PointLightTexture(p) }
		return LightTextureRecord{
			image:            t.image.id
			local_from_world: local_from_world
			tag:              int(t.cubemap_layout)
		}
	}
	if kind == 2 {
		p := world.get_by_id(entity, ids.spot_texture) or { return none }
		t := unsafe { &light.SpotLightTexture(p) }
		spot := unsafe { &light.SpotLight(value) }
		return LightTextureRecord{
			image:            t.image.id
			local_from_world: local_from_world
			tan_angle:        f32(stdmath.tan(spot.outer_angle))
		}
	}
	return none
}

// LightTextureLayers is the CPU side of the array: rgba8 sRGB layers of
// `size` x `size` texels.
pub struct LightTextureLayers {
pub:
	key    string
	size   int
	layers int
	data   []u8
}

fn srgb_encode(linear f32) u8 {
	c := if linear <= 0 {
		f32(0)
	} else if linear >= 1 {
		f32(1)
	} else if linear <= 0.0031308 {
		linear * 12.92
	} else {
		f32(1.055 * stdmath.pow(linear, 1 / 2.4) - 0.055)
	}
	return u8(c * 255 + 0.5)
}

// mask_red returns a mask's R channel at texel (x, y) as an sRGB-encoded
// byte, whatever the image's format.
fn mask_red(img &image.Image, x int, y int) u8 {
	i := y * int(img.width) + x
	return match img.format {
		.rgba8_unorm_srgb { img.data[i * 4] }
		.rgba8_unorm { srgb_encode(f32(img.data[i * 4]) / 255) }
		.r8_unorm { srgb_encode(f32(img.data[i]) / 255) }
		.rgba32_float { srgb_encode(unsafe { *(&f32(&img.data[i * 16])) }) }
		else { u8(255) }
	}
}

// build_light_texture_layers resamples the masks to one size (the largest,
// at most light_texture_max_size) as layers of an rgba8 sRGB array,
// nearest-texel; R holds the mask.
pub fn build_light_texture_layers(images []&image.Image, key string) !LightTextureLayers {
	mut size := 1
	for img in images {
		expected := int(img.width * img.height) * img.format.bytes_per_pixel()
		if img.width == 0 || img.height == 0 || img.data.len != expected {
			return error('pbr: a light texture has no pixel data in the main world')
		}
		size = int(stdmath.max(size, stdmath.max(int(img.width), int(img.height))))
	}
	size = int(stdmath.min(size, light_texture_max_size))
	mut data := []u8{len: images.len * size * size * 4}
	for layer, img in images {
		for y in 0 .. size {
			sy := int(stdmath.min(int(img.height) - 1, (y * int(img.height)) / size))
			for x in 0 .. size {
				sx := int(stdmath.min(int(img.width) - 1, (x * int(img.width)) / size))
				r := mask_red(img, sx, sy)
				o := ((layer * size + y) * size + x) * 4
				data[o] = r
				data[o + 1] = r
				data[o + 2] = r
				data[o + 3] = 255
			}
		}
	}
	return LightTextureLayers{
		key:    key
		size:   size
		layers: images.len
		data:   data
	}
}

// assign_light_texture_layers gives every view's masks their layers (one per
// distinct loaded image, in first-use order) and rebuilds the CPU layers when
// the images or their revisions change. Masks whose image is not loaded keep
// layer -1 and do not texture their light yet.
fn (mut st PhysicalLightingState) assign_light_texture_layers(main &ecs.World) {
	images_ptr := main.get_resource[asset.Assets[image.Image]]() or { return }
	images := unsafe { &asset.Assets[image.Image](images_ptr) }
	mut order := []asset.AssetId[image.Image]{}
	mut layer_of := map[string]int{}
	mut key := ''
	mut sources := []&image.Image{}
	for _, mut data in st.cpu_snapshots {
		for mut record in data.textures {
			ck := images.cache_key(record.image)
			if l := layer_of[ck] {
				record.layer = l
				continue
			}
			img := images.get(record.image) or { continue }
			if img.data.len == 0 {
				if !st.texture_warned[ck] {
					st.texture_warned[ck] = true
					log.warn('pbr: light texture ${ck} has no main-world pixels (render-only asset); the light stays untextured')
				}
				continue
			}
			layer_of[ck] = order.len
			record.layer = order.len
			order << record.image
			sources << img
			revision := images.revision(record.image) or { u64(0) }
			key += '${ck}@${revision};'
		}
	}
	if key == st.texture_layers.key {
		return
	}
	st.texture_layers = if sources.len == 0 {
		LightTextureLayers{}
	} else {
		build_light_texture_layers(sources, key) or {
			log.error(err.msg())
			LightTextureLayers{}
		}
	}
	st.texture_dirty = true
}

// prepare_light_textures uploads the array when its layers changed (outside
// any pass).
fn (mut st PhysicalLightingState) prepare_light_textures() {
	if !st.texture_dirty {
		return
	}
	st.texture_dirty = false
	if old := st.light_textures {
		old.destroy()
		st.light_textures = none
	}
	l := st.texture_layers
	if l.layers == 0 {
		return
	}
	st.light_textures = render.create_texture(render.TextureDescriptor{
		label:     'light_textures'
		width:     l.size
		height:    l.size
		layers:    l.layers
		format:    .rgba8_unorm_srgb
		dimension: .d2_array
	}, l.data) or {
		log.error(err.msg())
		return
	}
}

// light_textures_view_key returns `mesh_key_light_textures` for a view
// with a textured light whose mask is loaded.
fn light_textures_view_key(view u64) MeshPipelineKey {
	st := physical_lighting_state() or { return mesh_key_none }
	snapshot := st.cpu_snapshots[view] or { return mesh_key_none }
	if snapshot.textures.any(it.layer >= 0) && st.light_textures != none {
		return mesh_key_light_textures
	}
	return mesh_key_none
}
