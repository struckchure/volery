module pbr

import volery.pkg.light
import volery.pkg.math

fn bounds_physical_point() PhysicalLight {
	return PhysicalLight{
		kind:                  .point
		radiance:              math.Vec3{1, 1, 1}
		inverse_range_squared: 0.01
	}
}

fn bounds_physical_f32(bytes []u8, index int) f32 {
	return unsafe { *(&f32(&bytes[index * 4])) }
}

fn test_physical_mask_rows_do_not_alias_light_table_or_adjacent_cells() ! {
	mut lights := []PhysicalLight{}
	mut ids := []int{}
	for i in 0 .. 256 {
		lights << bounds_physical_point()
		ids << i
	}
	mut assignment := [][]int{len: 257}
	assignment[255] = [0]
	assignment[256] = [255]
	packed := pack_physical_lighting(PhysicalLighting{
		lights:   lights
		clusters: PhysicalClusters{
			dimensions: light.ClusterDimensions{257, 1, 1}
			near:       -1
			far:        1
			local_ids:  ids
			assignment: light.ClusterAssignment{ light_indices: assignment }
		}
	})!
	assert packed.texture.height == 3
	// Cell255 begins at row1's last sixteen floats; cell256 at row2.
	assert bounds_physical_f32(packed.texture.data, 4096 + 255 * 16) == 1
	assert bounds_physical_f32(packed.texture.data, 4096 + 255 * 16 + 15) == 0
	assert bounds_physical_f32(packed.texture.data, 8192) == 0
	assert bounds_physical_f32(packed.texture.data, 8192 + 15) == 32768
	assert packed.uniform[10] == 0 && packed.uniform[11] == 257
}

fn test_physical_texture_rejects_nonfinite_and_bad_grid_metadata() {
	for ambient in [math.Vec3{math.f32_nan, 0, 0}, math.Vec3{-1, 0, 0}] {
		if _ := pack_physical_lighting(PhysicalLighting{ ambient: ambient }) {
			assert false
		}
	}
	for clusters in [
		PhysicalClusters{
			dimensions: light.ClusterDimensions{65536, 65536, 65536}
		},
		PhysicalClusters{
			dimensions: light.ClusterDimensions{1, 1, 1}
			near:       1
			far:        1
			assignment: light.ClusterAssignment{ light_indices: [[]int{}] }
		},
		PhysicalClusters{
			dimensions:  light.ClusterDimensions{1, 1, 1}
			near:        0
			far:         1
			perspective: true
			assignment:  light.ClusterAssignment{ light_indices: [[]int{}] }
		},
	] {
		if _ := pack_physical_lighting(PhysicalLighting{ clusters: clusters }) {
			assert false
		}
	}
	if _ := pack_physical_lighting(PhysicalLighting{
		lights:   [PhysicalLight{ direction: math.Vec3{0, 0, 1} }]
		clusters: PhysicalClusters{
			dimensions: light.ClusterDimensions{1, 1, 1}
			near:       0
			far:        1
			local_ids:  [0]
			assignment: light.ClusterAssignment{ light_indices: [[0]] }
		}
	}) {
		assert false, 'directional lights bypass local cluster masks'
	}
}
