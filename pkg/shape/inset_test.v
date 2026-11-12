// Our own tests for inset.rs and Ring (Bevy has none): an inset by `d`
// moves every edge inward by `d`, so the inradius drops by exactly `d`.
module shape

import volery.pkg.math
import volery.pkg.math.ops

fn near(a f32, b f32) bool {
	return ops.abs(a - b) <= 1e-5
}

fn v2(x f32, y f32) math.Vec2 {
	return math.vec2(x, y)
}

// inradius of a triangle: 2 * area / perimeter.
fn triangle_inradius(t Triangle2d) f32 {
	return f32(2) * t.area() / t.perimeter()
}

fn test_inset_circle_capsule_rectangle() {
	assert circle(1.0).inset(0.25).radius == 0.75
	c := capsule2d(1.0, 4.0).inset(0.25)
	assert c.radius == 0.75 && c.half_length == 2.0
	assert rectangle(4.0, 2.0).inset(0.5).half_size == v2(1.5, 0.5)
}

fn test_inset_triangle_moves_edges_inward() {
	ccw := triangle2d(v2(7.0, 0.0), v2(1.0, 4.0), v2(-2.0, -1.0))
	assert ccw.winding_order() == .counter_clockwise
	inner := ccw.inset(0.5)
	assert near(triangle_inradius(inner), triangle_inradius(ccw) - 0.5)
	assert inner.winding_order() == ccw.winding_order()
}

// Bevy's triangle inset divides by the sine of a signed half angle
// (`angle_to`), so a clockwise triangle grows by the distance instead
// (inset.rs:31). Ported as is; see shape/README.md.
fn test_inset_clockwise_triangle_grows_as_in_bevy() {
	cw := triangle2d(v2(-2.0, -1.0), v2(1.0, 4.0), v2(7.0, 0.0))
	assert cw.winding_order() == .clockwise
	assert near(triangle_inradius(cw.inset(0.5)), triangle_inradius(cw) + 0.5)
}

fn test_inset_rhombus_moves_edges_inward() {
	r := rhombus(3.0, 4.0)
	assert near(r.inset(0.2).inradius(), r.inradius() - 0.2)
}

fn test_inset_regular_polygon_moves_edges_inward() {
	p := regular_polygon(3.0, 6)
	inner := p.inset(0.5)
	assert near(inner.inradius(), p.inradius() - 0.5)
	assert inner.sides == 6
}

fn test_inset_circular_segment() {
	s := circular_segment(2.0, frac_pi_2 / 2)
	inner := s.inset(0.1)
	assert near(inner.radius(), 1.9)
	// The chord moves inward too: the apothem grows by the distance.
	assert near(inner.apothem(), s.apothem() + 0.1)
}

fn test_ring_measurements() {
	r := circle(2.0).to_ring(0.5)
	assert r.outer_shape.radius == 2.0 && r.inner_shape.radius == 1.5
	assert r.area() == circle(2.0).area() - circle(1.5).area()
	assert r.perimeter() == circle(2.0).perimeter() + circle(1.5).perimeter()
	rr := ring(rectangle(4.0, 4.0), rectangle(2.0, 2.0))
	assert rr.area() == 12.0
	assert rr.perimeter() == 24.0
	assert regular_polygon(1.0, 5).to_ring(0.1).inner_shape.sides == 5
	assert triangle2d(v2(0, 0), v2(4, 0), v2(0, 3)).to_ring(0.25).area() > 0
	assert rhombus(2.0, 2.0).to_ring(0.1).area() > 0
	assert capsule2d(1.0, 2.0).to_ring(0.1).area() > 0
	assert circular_segment(1.0, frac_pi_2).to_ring(0.1).area() > 0
}
