// Inset (Bevy 0.20 `bevy_shape/src/inset.rs`): shrink a 2D primitive's
// boundary inward by a distance, keeping its shape. `to_ring` (Bevy's
// `ToRing`) hollows the primitive into a `Ring`.
module shape

import volery.pkg.math
import volery.pkg.math.ops

// inset shrinks the radius by `distance`.
pub fn (c Circle) inset(distance f32) Circle {
	return Circle{c.radius - distance}
}

fn find_inset_point(a math.Vec2, b math.Vec2, c math.Vec2, distance f32) math.Vec2 {
	unit_vector_ab := (b - a).normalize()
	unit_vector_ac := (c - a).normalize()
	half_angle_bac := unit_vector_ab.angle_to(unit_vector_ac) / f32(2)
	mean := (unit_vector_ab + unit_vector_ac).div_scalar(f32(2))
	direction := mean.normalize()
	magnitude := distance / ops.sin(half_angle_bac)
	return a + direction.mul_scalar(magnitude)
}

// inset moves every edge inward by `distance`.
pub fn (t Triangle2d) inset(distance f32) Triangle2d {
	a, b, c := t.vertices[0], t.vertices[1], t.vertices[2]
	new_a := find_inset_point(a, b, c, distance)
	new_b := find_inset_point(b, c, a, distance)
	new_c := find_inset_point(c, a, b, distance)
	return triangle2d(new_a, new_b, new_c)
}

// inset moves every edge inward by `distance`.
pub fn (r Rhombus) inset(distance f32) Rhombus {
	half_width, half_height := r.half_diagonals.x, r.half_diagonals.y
	angle := ops.atan(half_height / half_width)
	x_offset := distance / ops.sin(angle)
	y_offset := distance / ops.cos(angle)
	return Rhombus{r.half_diagonals - math.Vec2{x_offset, y_offset}}
}

// inset shrinks the radius by `distance`.
pub fn (c Capsule2d) inset(distance f32) Capsule2d {
	return Capsule2d{c.radius - distance, c.half_length}
}

// inset moves every edge inward by `distance`.
pub fn (r Rectangle) inset(distance f32) Rectangle {
	return Rectangle{r.half_size - math.vec2_splat(distance)}
}

// inset moves the arc and the chord inward by `distance`.
pub fn (s CircularSegment) inset(distance f32) CircularSegment {
	old_arc := s.arc
	radius := old_arc.radius - distance
	apothem := old_arc.apothem() + distance
	// https://en.wikipedia.org/wiki/Circular_segment
	half_angle := ops.acos(apothem / radius)
	return circular_segment(radius, half_angle)
}

// inset moves every edge inward by `distance`.
pub fn (p RegularPolygon) inset(distance f32) RegularPolygon {
	half_angle := p.internal_angle_radians() / f32(2)
	offset := distance / ops.sin(half_angle)
	return RegularPolygon{Circle{p.circumcircle.radius - offset}, p.sides}
}

// to_ring hollows the circle into a ring `thickness` wide (Bevy's `ToRing`).
pub fn (c Circle) to_ring(thickness f32) Ring[Circle] {
	return ring_from_primitive_and_thickness(c, thickness)
}

// to_ring hollows the triangle into a ring `thickness` wide.
pub fn (t Triangle2d) to_ring(thickness f32) Ring[Triangle2d] {
	return ring_from_primitive_and_thickness(t, thickness)
}

// to_ring hollows the rhombus into a ring `thickness` wide.
pub fn (r Rhombus) to_ring(thickness f32) Ring[Rhombus] {
	return ring_from_primitive_and_thickness(r, thickness)
}

// to_ring hollows the capsule into a ring `thickness` wide.
pub fn (c Capsule2d) to_ring(thickness f32) Ring[Capsule2d] {
	return ring_from_primitive_and_thickness(c, thickness)
}

// to_ring hollows the rectangle into a ring `thickness` wide.
pub fn (r Rectangle) to_ring(thickness f32) Ring[Rectangle] {
	return ring_from_primitive_and_thickness(r, thickness)
}

// to_ring hollows the circular segment into a ring `thickness` wide.
pub fn (s CircularSegment) to_ring(thickness f32) Ring[CircularSegment] {
	return ring_from_primitive_and_thickness(s, thickness)
}

// to_ring hollows the regular polygon into a ring `thickness` wide.
pub fn (p RegularPolygon) to_ring(thickness f32) Ring[RegularPolygon] {
	return ring_from_primitive_and_thickness(p, thickness)
}
