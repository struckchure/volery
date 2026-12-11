module light

import math as stdmath
import volery.pkg.camera
import volery.pkg.math

fn orthographic_grid(d ClusterDimensions) ClusterGrid {
	return cluster_grid(camera.Projection.from_orthographic(camera.OrthographicProjection{
		near: 1
		far:  5
		area: math.rect(-2, -2, 2, 2)
	}), d) or { panic(err) }
}

fn test_default_grid_and_flattening() {
	g := cluster_grid(camera.Projection{}, ClusterDimensions{})!
	assert g.cells.len == 16 * 9 * 24
	assert g.index(0, 0, 0)! == 0
	assert g.index(15, 8, 23)! == g.cells.len - 1
	assert g.index(1, 2, 3)! == 1 + 16 * (2 + 9 * 3)
	for xyz in [[-1, 0, 0], [16, 0, 0], [0, 9, 0], [0, 0, 24]] {
		if _ := g.index(xyz[0], xyz[1], xyz[2]) {
			assert false
		}
	}
	assert g.cells[0].max.z == -f64(f32(0.1))
	assert g.cells[g.cells.len - 1].min.z == -1000
	a := g.assign_lights([]camera.Sphere{})!
	assert a.light_indices.len == g.cells.len
	for entry in a.light_indices {
		assert entry.len == 0
	}
}

fn test_perspective_log_slices_and_conservative_corners() {
	p := camera.PerspectiveProjection{
		near:         1
		far:          16
		fov:          f32(stdmath.pi / 2)
		aspect_ratio: 2
	}
	g := cluster_grid(camera.Projection.from_perspective(p), ClusterDimensions{2, 2, 4})!
	for z in 0 .. 4 {
		depth := stdmath.pow(2, f64(z))
		for y in 0 .. 2 {
			for x in 0 .. 2 {
				i := g.index(x, y, z)!
				b := g.cells[i]
				assert stdmath.abs(b.max.z + depth) < 1e-12
				assert stdmath.abs(b.min.z + 2 * depth) < 1e-12
				// Interior samples of the actual perspective cell must not
				// disappear when tested against its enclosing AABB.
				for t in [0.0, 0.25, 0.5, 0.75, 1.0] {
					d := depth * (1 + t)
					h := d * stdmath.tan(f64(p.fov) / 2)
					px := (f64(x) - 0.5) * h * 2
					py := (f64(y) - 0.5) * h
					assert b.intersects(camera.Sphere{
						center: math.vec3a(f32(px), f32(py), f32(-d))
					})
				}
			}
		}
	}
}

fn test_orthographic_boundary_contacts_and_deterministic_indices() {
	g := orthographic_grid(ClusterDimensions{2, 2, 2})
	// Shared x/y/depth boundary belongs conservatively to all eight cells.
	lights := [
		camera.Sphere{math.vec3a(0, 0, -3), 0},
		camera.Sphere{math.vec3a(-1, -1, -2), 0.1},
		camera.Sphere{math.vec3a(3, -1, -2), 1}, // tangent to right face
		camera.Sphere{math.vec3a(3.01, -1, -2), 1},
		camera.Sphere{math.vec3a(0, 0, 1), 1}, // entirely before near plane
		camera.Sphere{math.vec3a(0, 0, -7), 1}, // entirely beyond far plane
		camera.Sphere{math.vec3a(0, 0, -3), 100}, // encloses the grid
	]
	a := g.assign_lights(lights)!
	assert a.light_indices[g.index(0, 0, 0)!] == [0, 1, 6]
	assert a.light_indices[g.index(1, 0, 0)!] == [0, 2, 6]
	for entry in a.light_indices {
		assert 0 in entry && 6 in entry
		assert 3 !in entry && 4 !in entry && 5 !in entry
	}
	assert g.assign_lights(lights)!.light_indices == a.light_indices
	// Tangent at near/far planes is included, not discarded by strict tests.
	touch := g.assign_lights([
		camera.Sphere{math.vec3a(-1, -1, 0), 1},
		camera.Sphere{math.vec3a(-1, -1, -6), 1},
	])!
	assert touch.light_indices[g.index(0, 0, 0)!] == [0]
	assert touch.light_indices[g.index(0, 0, 1)!] == [1]
}

fn test_sphere_box_corner_rejection_and_numeric_extremes() {
	g := orthographic_grid(ClusterDimensions{1, 1, 1})
	// Overlaps each axis slab but misses the box diagonally.
	assert g.assign_lights([camera.Sphere{math.vec3a(3, 3, -2), 1}])!.light_indices[0].len == 0
	// AABB overlap alone would incorrectly include the sphere above.
	assert g.assign_lights([camera.Sphere{math.vec3a(3, 3, -2), 2}])!.light_indices[0] == [0]
	assert g.assign_lights([camera.Sphere{math.vec3a(0, 0, -2), 1e-30}])!.light_indices[0] == [0]
	assert g.assign_lights([camera.Sphere{math.vec3a(3e38, 0, -2), 1e38}])!.light_indices[0].len == 0
	assert g.assign_lights([camera.Sphere{math.vec3a(0, 0, -2), 3e38}])!.light_indices[0] == [0]
	extreme := cluster_grid(camera.Projection.from_perspective(camera.PerspectiveProjection{
		near:         1e-38
		far:          3e38
		aspect_ratio: 3e38
		fov:          3
	}), ClusterDimensions{1, 1, 24})!
	for b in extreme.cells {
		assert b.min.is_finite() && b.max.is_finite()
		assert b.min.z < b.max.z
	}
}

fn test_invalid_cluster_inputs_fail_without_partial_results() {
	for d in [
		ClusterDimensions{0, 1, 1},
		ClusterDimensions{1, -1, 1},
		ClusterDimensions{65536, 65536, 65536},
		ClusterDimensions{2147483647, 1, 1},
	] {
		if _ := cluster_grid(camera.Projection{}, d) {
			assert false
		}
	}
	for p in [
		camera.PerspectiveProjection{ near: 0 },
		camera.PerspectiveProjection{ far: 0.01 },
		camera.PerspectiveProjection{ far: math.f32_infinity },
		camera.PerspectiveProjection{ aspect_ratio: math.f32_nan },
		camera.PerspectiveProjection{ fov: 0 },
		camera.PerspectiveProjection{ fov: 4 },
		camera.PerspectiveProjection{ near_clip_plane: math.vec4(math.f32_nan, 0, -1, -0.1) },
	] {
		if _ := cluster_grid(camera.Projection.from_perspective(p), ClusterDimensions{}) {
			assert false
		}
	}
	// An oblique near plane (a mirror camera's) gives the ordinary grid.
	oblique := cluster_grid(camera.Projection.from_perspective(camera.PerspectiveProjection{
		near_clip_plane: math.vec4(0.6, 0, -0.8, -5)
	}), ClusterDimensions{}) or { panic(err) }
	plain := cluster_grid(camera.Projection.from_perspective(camera.PerspectiveProjection{}),
		ClusterDimensions{}) or { panic(err) }
	assert oblique.cells == plain.cells
	if _ := cluster_grid(camera.Projection{ kind: .custom }, ClusterDimensions{}) {
		assert false
	}
	for p in [
		camera.OrthographicProjection{ near: 5, far: 5 },
		camera.OrthographicProjection{
			area: math.Rect{
				min: math.vec2(2, 0)
				max: math.vec2(1, 1)
			}
		},
		camera.OrthographicProjection{ area: math.rect(0, 0, 0, 1) },
		camera.OrthographicProjection{ far: math.f32_nan },
	] {
		if _ := cluster_grid(camera.Projection.from_orthographic(p), ClusterDimensions{}) {
			assert false
		}
	}
	g := orthographic_grid(ClusterDimensions{1, 1, 1})
	for s in [
		camera.Sphere{math.vec3a(0, 0, -2), -1},
		camera.Sphere{math.vec3a(math.f32_infinity, 0, 0), 1},
		camera.Sphere{math.vec3a(0, 0, 0), math.f32_nan},
		camera.Sphere{math.vec3a(0, 0, 0), math.f32_infinity},
	] {
		if _ := g.assign_lights([s]) {
			assert false
		}
	}
	assert g.assign_lights([]camera.Sphere{len: 256})!.light_indices.len == 1
	if _ := g.assign_lights([]camera.Sphere{len: 257}) {
		assert false
	}
	if _ := ClusterGrid{}.assign_lights([]camera.Sphere{}) {
		assert false
	}
	if _ := (ClusterGrid{
		dimensions: ClusterDimensions{1, 1, 1}
		cells:      [ClusterBounds{ min: math.dvec3(1, 0, 0) }]
	}).assign_lights([]camera.Sphere{}) {
		assert false
	}
}

fn test_orthographic_linear_slices_allow_depths_behind_eye() {
	g := cluster_grid(camera.Projection.from_orthographic(camera.OrthographicProjection{
		near: -2
		far:  2
	}), ClusterDimensions{1, 1, 4})!
	for z in 0 .. 4 {
		assert g.cells[z].max.z == 2 - z
		assert g.cells[z].min.z == 1 - z
	}
	assert g.assign_lights([camera.Sphere{math.vec3a(0, 0, 1.5), 0}])!.light_indices[0] == [0]
}
