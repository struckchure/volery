// Bevy 0.20's compass directions (bevy_math/src/compass.rs): the four
// quadrants and eight octants of the plane, with +Y as north and +X as east.
// Conventions: math/README.md.
module math

// CompassQuadrant is one of the four 90° slices of the plane (Bevy's
// `CompassQuadrant`). The enum values are Bevy's indices (`to_index`).
pub enum CompassQuadrant {
	north // +Y
	east  // +X
	south // -Y
	west  // -X
}

// CompassOctant is one of the eight 45° slices of the plane (Bevy's
// `CompassOctant`). The enum values are Bevy's indices (`to_index`).
pub enum CompassOctant {
	north      // +Y
	north_east // +X +Y
	east       // +X
	south_east // +X -Y
	south      // -Y
	south_west // -X -Y
	west       // -X
	north_west // -X +Y
}

// --- CompassQuadrant -------------------------------------------------------------

// compass_quadrant_from_index returns the quadrant with index 0 to 3 (north,
// east, south, west), or none for any other index (Bevy's `from_index`).
pub fn compass_quadrant_from_index(index int) ?CompassQuadrant {
	return match index {
		0 { CompassQuadrant.north }
		1 { CompassQuadrant.east }
		2 { CompassQuadrant.south }
		3 { CompassQuadrant.west }
		else { none }
	}
}

// to_index returns 0 to 3 for north, east, south, west.
pub fn (q CompassQuadrant) to_index() int {
	return int(q)
}

// opposite returns the quadrant 180° away (Bevy's `opposite` and `Neg`).
pub fn (q CompassQuadrant) opposite() CompassQuadrant {
	return match q {
		.north { .south }
		.east { .west }
		.south { .north }
		.west { .east }
	}
}

// neg is Bevy's unary `-`: `opposite`.
pub fn (q CompassQuadrant) neg() CompassQuadrant {
	return q.opposite()
}

// is_in_direction reports whether `candidate` lies in this quadrant's
// direction from `origin` (a positive dot product with its unit vector).
pub fn (q CompassQuadrant) is_in_direction(origin Vec2, candidate Vec2) bool {
	dir := q.to_dir2()
	to_candidate := candidate - origin
	return to_candidate.dot(dir.Vec2) > 0
}

// to_dir2 returns the quadrant's unit direction (Bevy's `From<CompassQuadrant>
// for Dir2`).
pub fn (q CompassQuadrant) to_dir2() Dir2 {
	return match q {
		.north { dir2_north }
		.east { dir2_east }
		.south { dir2_south }
		.west { dir2_west }
	}
}

// compass_quadrant_from_dir2 returns the quadrant `dir` points into (Bevy's
// `From<Dir2>`). Boundaries at ±45° and ±135° belong to the quadrant listed
// first in Bevy's match: south, then east, north, west.
pub fn compass_quadrant_from_dir2(dir Dir2) CompassQuadrant {
	// `dir.Vec2.to_angle()`, not `dir.to_angle()`: a generic method reached
	// through the embedded field from here is missing from V's cached module
	// object (math/README.md, T6b).
	angle := f32_to_degrees(dir.Vec2.to_angle())
	if angle >= -135 && angle <= -45 {
		return .south
	} else if angle >= -45 && angle <= 45 {
		return .east
	} else if angle >= 45 && angle <= 135 {
		return .north
	} else if (angle >= 135 && angle <= 180) || (angle >= -180 && angle <= -135) {
		return .west
	}
	panic('compass_quadrant_from_dir2: the direction has no angle (${angle})')
}

// --- CompassOctant ---------------------------------------------------------------

// compass_octant_from_index returns the octant with index 0 to 7 (north,
// north-east, …, north-west, clockwise), or none for any other index.
pub fn compass_octant_from_index(index int) ?CompassOctant {
	return match index {
		0 { CompassOctant.north }
		1 { CompassOctant.north_east }
		2 { CompassOctant.east }
		3 { CompassOctant.south_east }
		4 { CompassOctant.south }
		5 { CompassOctant.south_west }
		6 { CompassOctant.west }
		7 { CompassOctant.north_west }
		else { none }
	}
}

// to_index returns 0 to 7, clockwise from north.
pub fn (o CompassOctant) to_index() int {
	return int(o)
}

// opposite returns the octant 180° away (Bevy's `opposite` and `Neg`).
pub fn (o CompassOctant) opposite() CompassOctant {
	return match o {
		.north { .south }
		.north_east { .south_west }
		.east { .west }
		.south_east { .north_west }
		.south { .north }
		.south_west { .north_east }
		.west { .east }
		.north_west { .south_east }
	}
}

// neg is Bevy's unary `-`: `opposite`.
pub fn (o CompassOctant) neg() CompassOctant {
	return o.opposite()
}

// is_in_direction reports whether `candidate` lies in this octant's
// direction from `origin` (a positive dot product with its unit vector).
pub fn (o CompassOctant) is_in_direction(origin Vec2, candidate Vec2) bool {
	dir := o.to_dir2()
	to_candidate := candidate - origin
	return to_candidate.dot(dir.Vec2) > 0
}

// to_dir2 returns the octant's unit direction (Bevy's `From<CompassOctant>
// for Dir2`).
pub fn (o CompassOctant) to_dir2() Dir2 {
	return match o {
		.north { dir2_north }
		.north_east { dir2_north_east }
		.east { dir2_east }
		.south_east { dir2_south_east }
		.south { dir2_south }
		.south_west { dir2_south_west }
		.west { dir2_west }
		.north_west { dir2_north_west }
	}
}

// compass_octant_from_dir2 returns the octant `dir` points into (Bevy's
// `From<Dir2>`). Boundaries belong to the octant listed first in Bevy's
// match (`compass.rs`): south, south-east, east, north-east, north,
// north-west, west, south-west.
pub fn compass_octant_from_dir2(dir Dir2) CompassOctant {
	angle := f32_to_degrees(dir.Vec2.to_angle())
	if angle >= -112.5 && angle <= -67.5 {
		return .south
	} else if angle >= -67.5 && angle <= -22.5 {
		return .south_east
	} else if angle >= -22.5 && angle <= 22.5 {
		return .east
	} else if angle >= 22.5 && angle <= 67.5 {
		return .north_east
	} else if angle >= 67.5 && angle <= 112.5 {
		return .north
	} else if angle >= 112.5 && angle <= 157.5 {
		return .north_west
	} else if (angle >= 157.5 && angle <= 180) || (angle >= -180 && angle <= -157.5) {
		return .west
	} else if angle >= -157.5 && angle <= -112.5 {
		return .south_west
	}
	panic('compass_octant_from_dir2: the direction has no angle (${angle})')
}
