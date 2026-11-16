module light

import volery.pkg.math

fn test_shadow_atlas_atomic_limits() {
	mut atlas := new_shadow_atlas(512, 10, 4096, 256) or { panic(err) }
	assert atlas.reserve(4) or { -1 } == 0
	assert atlas.reserve(6) or { -1 } == 4
	assert atlas.reserve(1) or { -1 } == -1
	assert atlas.used == 10
	if _ := new_shadow_atlas(8192, 1, 4096, 256) {
		assert false
	}
}

fn test_reverse_shadow_faces_and_spot() {
	matrices := point_shadow_matrices(math.Vec3{}, 0.1, 20) or { panic(err) }
	dirs := [math.Vec3{1, 0, 0}, math.Vec3{-1, 0, 0}, math.Vec3{0, 1, 0}, math.Vec3{0, -1, 0},
		math.Vec3{0, 0, 1}, math.Vec3{0, 0, -1}]
	for i, matrix in matrices {
		p := matrix.project_point3(dirs[i])
		assert p.abs_diff_eq(math.Vec3{0, 0, 0.1}, 0.00001)
	}
	spot := spot_shadow_matrix(math.Vec3{}, math.Vec3{0, 0, -1}, 0.5, 0.1, 10) or { panic(err) }
	assert spot.project_point3(math.Vec3{0, 0, -1}).abs_diff_eq(math.Vec3{0, 0, 0.1}, 0.00001)
}

fn test_cascade_bounds_and_stability() {
	c := CascadeShadowConfig{}
	bounds := c.bounds() or { panic(err) }
	assert bounds.len == 4
	assert bounds[0] == 10
	assert bounds[3] > 149.99
	mut corners := []math.Vec3{}
	for z in [-1, 1] {
		for y in [-1, 1] {
			for x in [-1, 1] {
				corners << math.Vec3{f32(x), f32(y), f32(z)}
			}
		}
	}
	a := stabilized_shadow_cascade(corners, math.Vec3{0, 0, -1}, 1024, 0.1, 10) or { panic(err) }
	for i in 0 .. corners.len { corners[i].x += a.texel_size * 0.1 }
	b := stabilized_shadow_cascade(corners, math.Vec3{0, 0, -1}, 1024, 0.1, 10) or { panic(err) }
	assert a.clip_from_world.abs_diff_eq(b.clip_from_world, 0.000001)
}
