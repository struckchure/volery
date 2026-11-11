// Bevy 0.20's compass tests (bevy_math/src/compass.rs:321-653), same values.
// Bevy's two test modules reuse the same test names; here each is prefixed
// with its module (`test_compass_quadrant_cardinal_directions` is
// `test_compass_quadrant::test_cardinal_directions`). `Dir2::new(…).unwrap()`
// is `dir2(…) or { panic(err) }`.
module math

struct QuadrantCase {
	dir      Dir2
	quadrant CompassQuadrant
}

struct OctantCase {
	dir    Dir2
	octant CompassOctant
}

fn compass_dir(x f32, y f32) Dir2 {
	return dir2(vec2(x, y)) or { panic(err) }
}

// compass.rs:326
fn test_compass_quadrant_cardinal_directions() {
	tests := [
		QuadrantCase{compass_dir(1.0, 0.0), CompassQuadrant.east},
		QuadrantCase{compass_dir(0.0, 1.0), CompassQuadrant.north},
		QuadrantCase{compass_dir(-1.0, 0.0), CompassQuadrant.west},
		QuadrantCase{compass_dir(0.0, -1.0), CompassQuadrant.south},
	]
	for c in tests {
		assert compass_quadrant_from_dir2(c.dir) == c.quadrant
	}
}

// compass.rs:352
fn test_compass_quadrant_north_pie_slice() {
	tests := [
		QuadrantCase{compass_dir(-0.1, 0.9), CompassQuadrant.north},
		QuadrantCase{compass_dir(0.1, 0.9), CompassQuadrant.north},
	]
	for c in tests {
		assert compass_quadrant_from_dir2(c.dir) == c.quadrant
	}
}

// compass.rs:370
fn test_compass_quadrant_east_pie_slice() {
	tests := [
		QuadrantCase{compass_dir(0.9, 0.1), CompassQuadrant.east},
		QuadrantCase{compass_dir(0.9, -0.1), CompassQuadrant.east},
	]
	for c in tests {
		assert compass_quadrant_from_dir2(c.dir) == c.quadrant
	}
}

// compass.rs:388
fn test_compass_quadrant_south_pie_slice() {
	tests := [
		QuadrantCase{compass_dir(-0.1, -0.9), CompassQuadrant.south},
		QuadrantCase{compass_dir(0.1, -0.9), CompassQuadrant.south},
	]
	for c in tests {
		assert compass_quadrant_from_dir2(c.dir) == c.quadrant
	}
}

// compass.rs:406
fn test_compass_quadrant_west_pie_slice() {
	tests := [
		QuadrantCase{compass_dir(-0.9, -0.1), CompassQuadrant.west},
		QuadrantCase{compass_dir(-0.9, 0.1), CompassQuadrant.west},
	]
	for c in tests {
		assert compass_quadrant_from_dir2(c.dir) == c.quadrant
	}
}

// compass.rs:424
fn test_compass_quadrant_out_of_bounds_indexes_return_none() {
	assert compass_quadrant_from_index(4) == none
	assert compass_quadrant_from_index(5) == none
	// usize::MAX in Bevy; V indexes with int.
	assert compass_quadrant_from_index(max_int) == none
}

// compass.rs:431
fn test_compass_quadrant_compass_indexes_are_reversible() {
	for i in 0 .. 4 {
		c := compass_quadrant_from_index(i) or { panic('index \${i}') }
		assert c.to_index() == i
	}
}

// compass.rs:439
fn test_compass_quadrant_opposite_directions_reverse_themselves() {
	for i in 0 .. 4 {
		c := compass_quadrant_from_index(i) or { panic('index \${i}') }
		assert c.neg().neg() == c
	}
}

// compass.rs:452
fn test_compass_octant_cardinal_directions() {
	tests := [
		OctantCase{compass_dir(-0.5, 0.5), CompassOctant.north_west},
		OctantCase{compass_dir(0.0, 1.0), CompassOctant.north},
		OctantCase{compass_dir(0.5, 0.5), CompassOctant.north_east},
		OctantCase{compass_dir(1.0, 0.0), CompassOctant.east},
		OctantCase{compass_dir(0.5, -0.5), CompassOctant.south_east},
		OctantCase{compass_dir(0.0, -1.0), CompassOctant.south},
		OctantCase{compass_dir(-0.5, -0.5), CompassOctant.south_west},
		OctantCase{compass_dir(-1.0, 0.0), CompassOctant.west},
	]
	for c in tests {
		assert compass_octant_from_dir2(c.dir) == c.octant
	}
}

// compass.rs:491
fn test_compass_octant_north_pie_slice() {
	tests := [
		OctantCase{compass_dir(-0.1, 0.9), CompassOctant.north},
		OctantCase{compass_dir(0.1, 0.9), CompassOctant.north},
	]
	for c in tests {
		assert compass_octant_from_dir2(c.dir) == c.octant
	}
}

// compass.rs:509
fn test_compass_octant_north_east_pie_slice() {
	tests := [
		OctantCase{compass_dir(0.4, 0.6), CompassOctant.north_east},
		OctantCase{compass_dir(0.6, 0.4), CompassOctant.north_east},
	]
	for c in tests {
		assert compass_octant_from_dir2(c.dir) == c.octant
	}
}

// compass.rs:527
fn test_compass_octant_east_pie_slice() {
	tests := [
		OctantCase{compass_dir(0.9, 0.1), CompassOctant.east},
		OctantCase{compass_dir(0.9, -0.1), CompassOctant.east},
	]
	for c in tests {
		assert compass_octant_from_dir2(c.dir) == c.octant
	}
}

// compass.rs:542
fn test_compass_octant_south_east_pie_slice() {
	tests := [
		OctantCase{compass_dir(0.4, -0.6), CompassOctant.south_east},
		OctantCase{compass_dir(0.6, -0.4), CompassOctant.south_east},
	]
	for c in tests {
		assert compass_octant_from_dir2(c.dir) == c.octant
	}
}

// compass.rs:560
fn test_compass_octant_south_pie_slice() {
	tests := [
		OctantCase{compass_dir(-0.1, -0.9), CompassOctant.south},
		OctantCase{compass_dir(0.1, -0.9), CompassOctant.south},
	]
	for c in tests {
		assert compass_octant_from_dir2(c.dir) == c.octant
	}
}

// compass.rs:578
fn test_compass_octant_south_west_pie_slice() {
	tests := [
		OctantCase{compass_dir(-0.4, -0.6), CompassOctant.south_west},
		OctantCase{compass_dir(-0.6, -0.4), CompassOctant.south_west},
	]
	for c in tests {
		assert compass_octant_from_dir2(c.dir) == c.octant
	}
}

// compass.rs:596
fn test_compass_octant_west_pie_slice() {
	tests := [
		OctantCase{compass_dir(-0.9, -0.1), CompassOctant.west},
		OctantCase{compass_dir(-0.9, 0.1), CompassOctant.west},
	]
	for c in tests {
		assert compass_octant_from_dir2(c.dir) == c.octant
	}
}

// compass.rs:614
fn test_compass_octant_north_west_pie_slice() {
	tests := [
		OctantCase{compass_dir(-0.4, 0.6), CompassOctant.north_west},
		OctantCase{compass_dir(-0.6, 0.4), CompassOctant.north_west},
	]
	for c in tests {
		assert compass_octant_from_dir2(c.dir) == c.octant
	}
}

// compass.rs:632
fn test_compass_octant_out_of_bounds_indexes_return_none() {
	assert compass_octant_from_index(8) == none
	assert compass_octant_from_index(9) == none
	// usize::MAX in Bevy; V indexes with int.
	assert compass_octant_from_index(max_int) == none
}

// compass.rs:639
fn test_compass_octant_compass_indexes_are_reversible() {
	for i in 0 .. 8 {
		c := compass_octant_from_index(i) or { panic('index \${i}') }
		assert c.to_index() == i
	}
}

// compass.rs:647
fn test_compass_octant_opposite_directions_reverse_themselves() {
	for i in 0 .. 8 {
		c := compass_octant_from_index(i) or { panic('index \${i}') }
		assert c.neg().neg() == c
	}
}

// Not in Bevy: `to_dir2` (Bevy's `From<CompassQuadrant> for Dir2`) round-trips
// through `*_from_dir2`, opposites point the other way, and
// `is_in_direction` follows the dot product.
fn test_compass_to_dir2_and_is_in_direction() {
	for i in 0 .. 4 {
		q := compass_quadrant_from_index(i) or { panic('index ${i}') }
		assert compass_quadrant_from_dir2(q.to_dir2()) == q
		assert q.opposite().to_dir2().Vec2 == q.to_dir2().Vec2.neg()
	}
	for i in 0 .. 8 {
		o := compass_octant_from_index(i) or { panic('index ${i}') }
		assert compass_octant_from_dir2(o.to_dir2()) == o
		assert o.opposite().to_dir2().Vec2.abs_diff_eq(o.to_dir2().Vec2.neg(), 0)
	}
	assert compass_quadrant_from_index(-1) == none
	assert CompassQuadrant.north.is_in_direction(vec2(0, 0), vec2(0.5, 1))
	assert !CompassQuadrant.north.is_in_direction(vec2(0, 0), vec2(1, 0))
	assert CompassOctant.south_west.is_in_direction(vec2(1, 1), vec2(0, 0.5))
	assert !CompassOctant.south_west.is_in_direction(vec2(1, 1), vec2(2, 1))
}
