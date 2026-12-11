module solari

import volery.pkg.image
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.shape
import volery.pkg.asset
import volery.pkg.pbr

// A cuboid packs 24 vertices of 12 floats (position, normal, uv, tangent)
// and 12 whole triangles.
fn test_snapshot_mesh_packs_vertices() {
	mut m := mesh.cuboid(shape.Cuboid{})
	m.generate_tangents()!
	s := snapshot_mesh(&m)!
	assert s.positions.len == 24
	assert s.packed.len == 24 * 12
	assert s.indices.len == 36
	assert s.packed[0] == s.positions[0].x && s.packed[2] == s.positions[0].z
	// the normal is unit length
	n := math.vec3(s.packed[3], s.packed[4], s.packed[5])
	assert n.length() > 0.99 && n.length() < 1.01
}

fn test_snapshot_mesh_rejects_lines() {
	mut m := mesh.Mesh{
		primitive_topology: .line_list
	}
	snapshot_mesh(&m) or {
		assert err.msg().contains('triangle list')
		return
	}
	assert false
}

// Material textures become layers of texture_size², resampled nearest.
fn test_snapshot_image_resamples_to_layer() {
	mut images := asset.Assets.new[image.Image]()
	mut img := image.Image.new(2, 2, .rgba8_unorm_srgb)
	img.data = [u8(255), 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255, 255, 255, 255, 255]
	h := images.add(img)
	mut snap := SceneSnapshot{
		size: 4
	}
	key := snap.snapshot_image(pbr.MaterialTexture{
		handle: h
	}, &images)
	assert key != ''
	layer := snap.images[key]
	assert layer.len == 4 * 4 * 4
	assert layer[..4] == [u8(255), 0, 0, 255] // top left is the red texel
	assert layer[(3 * 4 + 3) * 4..(3 * 4 + 3) * 4 + 4] == [u8(255), 255, 255, 255]
	// a second request reuses the layer
	assert snap.snapshot_image(pbr.MaterialTexture{ handle: h }, &images) == key
	assert snap.textures == 1
	assert snap.snapshot_image(none, &images) == ''
}

fn test_packing_is_little_endian() {
	mut b := []u8{}
	put_u32s(mut b, [u32(0x04030201)])
	put_f32s(mut b, [f32(1)])
	assert b == [u8(1), 2, 3, 4, 0, 0, 0x80, 0x3f]
}

// Asset ids become map keys without strings: index ids by generation and
// index, UUID ids by a number of their own that never meets an index key.
fn test_id_key_separates_ids() {
	mut uuids := map[string]u64{}
	a := asset.AssetId[mesh.Mesh]{
		index: asset.AssetIndex{
			generation: 1
			index:      2
		}
	}
	b := asset.AssetId[mesh.Mesh]{
		index: asset.AssetIndex{
			generation: 2
			index:      1
		}
	}
	u := asset.AssetId[mesh.Mesh]{
		uuid: 'some-uuid'
	}
	assert id_key(a, mut uuids) != id_key(b, mut uuids)
	ku := id_key(u, mut uuids)
	assert ku >> 63 == 1
	assert id_key(u, mut uuids) == ku
}

// A still instance compares equal; a moved one or a new material revision
// does not (the scene is rebuilt only then).
fn test_same_instance() {
	a := InstanceSnap{
		mesh:         1
		material:     2
		material_rev: 3
		rows:         [f32(1), 0, 0, 5, 0, 1, 0, 0, 0, 0, 1, 0]!
	}
	assert same_instance(a, InstanceSnap{ ...a })
	assert !same_instance(a, InstanceSnap{
		...a
		rows: [f32(1), 0, 0, 6, 0, 1, 0, 0, 0, 0, 1, 0]!
	})
	assert !same_instance(a, InstanceSnap{ ...a, material_rev: 4 })
}
