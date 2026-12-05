module pbr

import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.light
import volery.pkg.math
import volery.pkg.shader
import volery.pkg.transform
import volery.shaders.gen

// The view keeps its nearest decals (at most 64), visible ones only, with
// Bevy's local_from_world and the images in Bevy's order.
fn test_clustered_decal_extraction() ! {
	mut world := ecs.World.new()
	ids := register_physical_lighting_ids(mut world)
	base := asset.Handle[image.Image]{
		id: asset.AssetId[image.Image]{
			index: asset.AssetIndex{
				index: 3
			}
		}
	}
	for i in 0 .. 70 {
		e := world.spawn(light.ClusteredDecal{
			base_color_texture: base
			tag:                u32(i)
		})
		world.insert(e, transform.GlobalTransform{
			affine: math.affine3a_from_translation(math.Vec3{f32(80 - i), 0, 0})
		})!
	}
	hidden := world.spawn(light.ClusteredDecal{
		base_color_texture: base
	})
	world.insert(hidden, transform.GlobalTransform{})!
	world.insert(hidden, camera.Visibility.hidden)!
	decals := snapshot_clustered_decals(world, ids, camera.RenderLayers{}, math.Vec3{})
	assert decals.len == max_view_clustered_decals
	// Nearest first: tag 69 sits at x = 11.
	assert decals[0].tag == 69 && decals[63].tag == 6
	assert decals[0].images[0] == base.id
	assert decals[0].images[1] == asset.AssetId[image.Image]{}
	assert decals[0].local_from_world.transform_point3(math.Vec3{11, 0, 0}).abs_diff_eq(math.Vec3{},
		0.00001)
	assert !decals[0].has_layer()
}

// Records follow the probes' and volumes' in the last row: the count at
// texel 639, then local_from_world's rows, the layers, tag and sRGB bits;
// decals without a loaded image are left out.
fn test_clustered_decal_records() ! {
	m := math.mat4_from_affine3a(math.affine3a_from_translation(math.Vec3{1, 2, 3}).inverse())
	decals := [
		ClusteredDecalRecord{
			local_from_world: m
			tag:              7
			layers:           [2, -1, 0, -1]!
			srgb:             [true, false, false, false]!
		},
		ClusteredDecalRecord{},
		ClusteredDecalRecord{
			layers: [-1, -1, -1, 1]!
			srgb:   [false, false, false, true]!
		},
	]
	mut row := []f32{len: 4096}
	pack_clustered_decals(decals, mut row)!
	assert row[(clustered_decal_first_texel - 1) * 4] == 2
	o := clustered_decal_first_texel * 4
	// Row 0 of local_from_world: (1, 0, 0, -1).
	assert row[o..o + 4] == [f32(1), 0, 0, -1]
	assert row[o + 8..o + 12] == [f32(0), 0, 1, -3]
	assert row[o + 12..o + 18] == [f32(2), -1, 0, -1, 7, 1]
	o2 := (clustered_decal_first_texel + clustered_decal_texels) * 4
	assert row[o2 + 12..o2 + 18] == [f32(-1), -1, -1, 1, 0, 8]
	// The 64 records fit in the row.
	assert (clustered_decal_first_texel + max_view_clustered_decals * clustered_decal_texels) <= 1024
	assert irradiance_volume_first_texel + max_view_reflection_probes * reflection_probe_texels <= clustered_decal_first_texel - 1
}

// The layers are the images resampled to the largest one's size, bytes
// kept (sRGB stays encoded), other formats converted.
fn test_clustered_decal_layers() ! {
	mut a := image.Image.new(2, 2, .rgba8_unorm_srgb)
	for i in 0 .. 4 {
		a.data[i * 4], a.data[i * 4 + 3] = u8(i * 60), 255
	}
	mut b := image.Image.new(1, 1, .r8_unorm)
	b.data[0] = 128
	layers := build_clustered_decal_layers([&a, &b], 'k')!
	assert layers.size == 2 && layers.layers == 2
	assert layers.data[0..4] == [u8(0), 0, 0, 255]
	assert layers.data[12] == 180
	// The 1x1 image fills its 2x2 layer.
	for t in 0 .. 4 {
		assert layers.data[16 + t * 4..16 + t * 4 + 4] == [u8(128), 128, 128, 255]
	}
	empty := image.Image{
		width:  1
		height: 1
	}
	build_clustered_decal_layers([&empty], 'k') or { return }
	assert false
}

// The decal variant compiles on Metal, GLSL 4.3 and HLSL 5 with the array
// in view 12 (fragment); GL 4.1 never asks for it.
fn test_clustered_decal_variants() {
	t := gen.table()
	for d in shader.all_dialects() {
		if d == .glsl410 {
			continue
		}
		for tangents in [true, false] {
			mut defs := [shader.def_bool('VERTEX_POSITIONS', true),
				shader.def_bool('VERTEX_NORMALS', true), shader.def_bool('VERTEX_UVS_A', true),
				shader.def_bool('CLUSTERED_DECALS_ARE_USABLE', true)]
			if tangents {
				defs << shader.def_bool('VERTEX_TANGENTS', true)
			}
			v := t.get('pbr::render::standard_material', d, defs) or {
				panic('${d} ${tangents}: ${err}')
			}
			views := v.views.filter(it.slot == clustered_decal_view_slot)
			assert views.len == 1 && views[0].stage == .fragment
		}
	}
}
