// Bevy 0.20's rect tests (bevy_math/src/rects/rect.rs:450-590, irect.rs:359-481,
// urect.rs:362-484), same values. The three Rust files reuse the same test
// names; here each is prefixed with its type (`test_irect_well_formed` is
// irect.rs's `well_formed`).
module math

fn rect_f32_close(a f32, b f32) bool {
	return s_abs(a - b) <= f32(1e-5)
}

// --- rect.rs ------------------------------------------------------------------

// rect.rs:456
fn test_rect_well_formed() {
	r := rect_from_center_size(vec2(3.0, -5.0), vec2(8.0, 11.0))
	assert r.min.abs_diff_eq(vec2(-1.0, -10.5), 1e-5)
	assert r.max.abs_diff_eq(vec2(7.0, 0.5), 1e-5)
	assert r.center().abs_diff_eq(vec2(3.0, -5.0), 1e-5)
	assert rect_f32_close(r.width(), 8.0)
	assert rect_f32_close(r.height(), 11.0)
	assert r.size().abs_diff_eq(vec2(8.0, 11.0), 1e-5)
	assert r.half_size().abs_diff_eq(vec2(4.0, 5.5), 1e-5)
	assert r.contains(vec2(3.0, -5.0))
	assert r.contains(vec2(-1.0, -10.5))
	assert r.contains(vec2(-1.0, 0.5))
	assert r.contains(vec2(7.0, -10.5))
	assert r.contains(vec2(7.0, 0.5))
	assert !r.contains(vec2(50.0, -5.0))
}

// rect.rs:478
fn test_rect_rect_union() {
	r := rect_from_center_size(vec2_zero, vec2_one) // [-0.5,-0.5] - [0.5,0.5]
	// overlapping
	mut r2 := Rect{
		min: vec2(-0.8, 0.3)
		max: vec2(0.1, 0.7)
	}
	mut u := r.union(r2)
	assert u.min.abs_diff_eq(vec2(-0.8, -0.5), 1e-5)
	assert u.max.abs_diff_eq(vec2(0.5, 0.7), 1e-5)
	// disjoint
	r2 = Rect{
		min: vec2(-1.8, -0.5)
		max: vec2(-1.5, 0.3)
	}
	u = r.union(r2)
	assert u.min.abs_diff_eq(vec2(-1.8, -0.5), 1e-5)
	assert u.max.abs_diff_eq(vec2(0.5, 0.5), 1e-5)
	// included
	r2 = rect_from_center_size(vec2_zero, vec2_splat(0.5))
	u = r.union(r2)
	assert u.min.abs_diff_eq(r.min, 1e-5)
	assert u.max.abs_diff_eq(r.max, 1e-5)
	// including
	r2 = rect_from_center_size(vec2_zero, vec2_splat(1.5))
	u = r.union(r2)
	assert u.min.abs_diff_eq(r2.min, 1e-5)
	assert u.max.abs_diff_eq(r2.max, 1e-5)
}

// rect.rs:513
fn test_rect_rect_union_pt() {
	r := rect_from_center_size(vec2_zero, vec2_one) // [-0.5,-0.5] - [0.5,0.5]
	// inside
	mut v := vec2(0.3, -0.2)
	mut u := r.union_point(v)
	assert u.min.abs_diff_eq(r.min, 1e-5)
	assert u.max.abs_diff_eq(r.max, 1e-5)
	// outside
	v = vec2(10.0, -3.0)
	u = r.union_point(v)
	assert u.min.abs_diff_eq(vec2(-0.5, -3.0), 1e-5)
	assert u.max.abs_diff_eq(vec2(10.0, 0.5), 1e-5)
}

// rect.rs:530
fn test_rect_rect_intersect() {
	r := rect_from_center_size(vec2_zero, vec2_one) // [-0.5,-0.5] - [0.5,0.5]
	// overlapping
	mut r2 := Rect{
		min: vec2(-0.8, 0.3)
		max: vec2(0.1, 0.7)
	}
	mut u := r.intersect(r2)
	assert u.min.abs_diff_eq(vec2(-0.5, 0.3), 1e-5)
	assert u.max.abs_diff_eq(vec2(0.1, 0.5), 1e-5)
	// disjoint
	r2 = Rect{
		min: vec2(-1.8, -0.5)
		max: vec2(-1.5, 0.3)
	}
	u = r.intersect(r2)
	assert u.is_empty()
	assert u.width() <= 1e-5
	// included
	r2 = rect_from_center_size(vec2_zero, vec2_splat(0.5))
	u = r.intersect(r2)
	assert u.min.abs_diff_eq(r2.min, 1e-5)
	assert u.max.abs_diff_eq(r2.max, 1e-5)
	// including
	r2 = rect_from_center_size(vec2_zero, vec2_splat(1.5))
	u = r.intersect(r2)
	assert u.min.abs_diff_eq(r.min, 1e-5)
	assert u.max.abs_diff_eq(r.max, 1e-5)
}

// rect.rs:565
fn test_rect_rect_inflate() {
	r := rect_from_center_size(vec2_zero, vec2_one) // [-0.5,-0.5] - [0.5,0.5]
	r2 := r.inflate(0.3)
	assert r2.min.abs_diff_eq(vec2(-0.8, -0.8), 1e-5)
	assert r2.max.abs_diff_eq(vec2(0.8, 0.8), 1e-5)
}

// rect.rs:574
fn test_rect_rect_translate() {
	r := rect(0.0, 1.0, 4.0, 3.0)
	r2 := r.translate(vec2(2.0, -5.0))
	assert r2.min.abs_diff_eq(vec2(2.0, -4.0), 1e-5)
	assert r2.max.abs_diff_eq(vec2(6.0, -2.0), 1e-5)
	assert r2.size().abs_diff_eq(r.size(), 1e-5)
}

// rect.rs:584
fn test_rect_rect_clamp_point() {
	r := rect(0.0, 1.0, 4.0, 3.0)
	assert r.clamp_point(vec2(2.0, 2.0)) == vec2(2.0, 2.0)
	assert r.clamp_point(vec2(-1.0, 5.0)) == vec2(0.0, 3.0)
}

// --- irect.rs -----------------------------------------------------------------

// irect.rs:365
fn test_irect_well_formed() {
	r := irect_from_center_size(ivec2(3, -5), ivec2(8, 12))
	assert r.min == ivec2(-1, -11)
	assert r.max == ivec2(7, 1)
	assert r.center() == ivec2(3, -5)
	assert s_abs(r.width()) == 8
	assert s_abs(r.height()) == 12
	assert r.size() == ivec2(8, 12)
	assert r.half_size() == ivec2(4, 6)
	assert r.contains(ivec2(3, -5))
	assert r.contains(ivec2(-1, -10))
	assert r.contains(ivec2(-1, 0))
	assert r.contains(ivec2(7, -10))
	assert r.contains(ivec2(7, 0))
	assert !r.contains(ivec2(50, -5))
}

// irect.rs:387
fn test_irect_rect_union() {
	r := irect_from_center_size(ivec2_zero, ivec2_splat(4)) // [-2, -2] - [2, 2]
	// overlapping
	mut r2 := IRect{
		min: ivec2(1, 1)
		max: ivec2(3, 3)
	}
	mut u := r.union(r2)
	assert u.min == ivec2(-2, -2)
	assert u.max == ivec2(3, 3)
	// disjoint
	r2 = IRect{
		min: ivec2(1, 4)
		max: ivec2(4, 6)
	}
	u = r.union(r2)
	assert u.min == ivec2(-2, -2)
	assert u.max == ivec2(4, 6)
	// included
	r2 = irect_from_center_size(ivec2_zero, ivec2_splat(2))
	u = r.union(r2)
	assert u.min == r.min
	assert u.max == r.max
	// including
	r2 = irect_from_center_size(ivec2_zero, ivec2_splat(6))
	u = r.union(r2)
	assert u.min == r2.min
	assert u.min == r2.min
}

// irect.rs:422
fn test_irect_rect_union_pt() {
	r := irect_from_center_size(ivec2_zero, ivec2_splat(4)) // [-2,-2] - [2,2]
	// inside
	mut v := ivec2(1, -1)
	mut u := r.union_point(v)
	assert u.min == r.min
	assert u.max == r.max
	// outside
	v = ivec2(10, -3)
	u = r.union_point(v)
	assert u.min == ivec2(-2, -3)
	assert u.max == ivec2(10, 2)
}

// irect.rs:439
fn test_irect_rect_intersect() {
	r := irect_from_center_size(ivec2_zero, ivec2_splat(8)) // [-4,-4] - [4,4]
	// overlapping
	mut r2 := IRect{
		min: ivec2(2, 2)
		max: ivec2(6, 6)
	}
	mut u := r.intersect(r2)
	assert u.min == ivec2(2, 2)
	assert u.max == ivec2(4, 4)
	// disjoint
	r2 = IRect{
		min: ivec2(-8, -2)
		max: ivec2(-6, 2)
	}
	u = r.intersect(r2)
	assert u.is_empty()
	assert u.width() == 0
	// included
	r2 = irect_from_center_size(ivec2_zero, ivec2_splat(2))
	u = r.intersect(r2)
	assert u.min == r2.min
	assert u.max == r2.max
	// including
	r2 = irect_from_center_size(ivec2_zero, ivec2_splat(10))
	u = r.intersect(r2)
	assert u.min == r.min
	assert u.max == r.max
}

// irect.rs:474
fn test_irect_rect_inflate() {
	r := irect_from_center_size(ivec2_zero, ivec2_splat(4)) // [-2,-2] - [2,2]
	r2 := r.inflate(2)
	assert r2.min == ivec2(-4, -4)
	assert r2.max == ivec2(4, 4)
}

// --- urect.rs -----------------------------------------------------------------

// urect.rs:368
fn test_urect_well_formed() {
	r := urect_from_center_size(uvec2(10, 16), uvec2(8, 12))
	assert r.min == uvec2(6, 10)
	assert r.max == uvec2(14, 22)
	assert r.center() == uvec2(10, 16)
	assert r.width() == 8
	assert r.height() == 12
	assert r.size() == uvec2(8, 12)
	assert r.half_size() == uvec2(4, 6)
	assert r.contains(uvec2(7, 10))
	assert r.contains(uvec2(14, 10))
	assert r.contains(uvec2(10, 22))
	assert r.contains(uvec2(6, 22))
	assert r.contains(uvec2(14, 22))
	assert !r.contains(uvec2(50, 5))
}

// urect.rs:390
fn test_urect_rect_union() {
	r := urect_from_center_size(uvec2_splat(4), uvec2_splat(4)) // [2, 2] - [6, 6]
	// overlapping
	mut r2 := URect{
		min: uvec2(0, 0)
		max: uvec2(3, 3)
	}
	mut u := r.union(r2)
	assert u.min == uvec2(0, 0)
	assert u.max == uvec2(6, 6)
	// disjoint
	r2 = URect{
		min: uvec2(4, 7)
		max: uvec2(8, 8)
	}
	u = r.union(r2)
	assert u.min == uvec2(2, 2)
	assert u.max == uvec2(8, 8)
	// included
	r2 = urect_from_center_size(uvec2_splat(4), uvec2_splat(2))
	u = r.union(r2)
	assert u.min == r.min
	assert u.max == r.max
	// including
	r2 = urect_from_center_size(uvec2_splat(4), uvec2_splat(6))
	u = r.union(r2)
	assert u.min == r2.min
	assert u.min == r2.min
}

// urect.rs:425
fn test_urect_rect_union_pt() {
	r := urect_from_center_size(uvec2_splat(4), uvec2_splat(4)) // [2, 2] - [6, 6]
	// inside
	mut v := uvec2(2, 5)
	mut u := r.union_point(v)
	assert u.min == r.min
	assert u.max == r.max
	// outside
	v = uvec2(10, 5)
	u = r.union_point(v)
	assert u.min == uvec2(2, 2)
	assert u.max == uvec2(10, 6)
}

// urect.rs:442
fn test_urect_rect_intersect() {
	r := urect_from_center_size(uvec2_splat(6), uvec2_splat(8)) // [2, 2] - [10, 10]
	// overlapping
	mut r2 := URect{
		min: uvec2(8, 8)
		max: uvec2(12, 12)
	}
	mut u := r.intersect(r2)
	assert u.min == uvec2(8, 8)
	assert u.max == uvec2(10, 10)
	// disjoint
	r2 = URect{
		min: uvec2(12, 12)
		max: uvec2(14, 18)
	}
	u = r.intersect(r2)
	assert u.is_empty()
	assert u.width() == 0
	// included
	r2 = urect_from_center_size(uvec2_splat(6), uvec2_splat(2))
	u = r.intersect(r2)
	assert u.min == r2.min
	assert u.max == r2.max
	// including
	r2 = urect_from_center_size(uvec2_splat(6), uvec2_splat(10))
	u = r.intersect(r2)
	assert u.min == r.min
	assert u.max == r.max
}

// urect.rs:477
fn test_urect_rect_inflate() {
	r := urect_from_center_size(uvec2_splat(6), uvec2_splat(6)) // [3, 3] - [9, 9]
	r2 := r.inflate(2)
	assert r2.min == uvec2(1, 1)
	assert r2.max == uvec2(11, 11)
}

// --- not in Bevy ----------------------------------------------------------------

// The rest of the API: empty constants, corners in any order, Rust's
// NaN-ignoring `f32::min`/`max`, normalize, area, the conversions, and
// URect's saturating inflate.
fn test_rect_rest_of_api() {
	assert rect(4, 3, 0, 1) == rect(0, 1, 4, 3)
	assert rect_empty.is_empty() && irect_empty.is_empty() && urect_empty.is_empty()
	assert rect_empty.union(rect(0, 0, 1, 2)) == rect(0, 0, 1, 2)
	assert irect_empty.union(irect(0, 0, 1, 2)) == irect(0, 0, 1, 2)
	assert urect_empty.union(urect(0, 0, 1, 2)) == urect(0, 0, 1, 2)
	// Rust's f32::min ignores a NaN operand.
	nan := f32_nan
	assert rect_from_corners(vec2(nan, 1), vec2(2, 3)) == rect(2, 1, 2, 3)
	r := rect(1, 2, 3, 6)
	assert r.area() == 8
	assert r.normalize(rect(0, 0, 4, 8)) == rect(0.25, 0.25, 0.75, 0.75)
	assert rect(-1.5, 2.7, 3.2, 4).as_irect() == irect(-1, 2, 3, 4)
	assert rect(-1.5, 2.7, 3.2, 4).as_urect() == urect(0, 2, 3, 4)
	assert irect(-1, 2, 3, 4).as_rect() == rect(-1, 2, 3, 4)
	assert irect(1, 2, 3, 4).as_urect() == urect(1, 2, 3, 4)
	assert urect(1, 2, 3, 4).as_irect() == irect(1, 2, 3, 4)
	assert urect(1, 2, 3, 4).as_rect() == rect(1, 2, 3, 4)
	// URect inflate saturates at 0 and collapses rather than inverting.
	assert urect(1, 1, 5, 5).inflate(3) == urect(0, 0, 8, 8)
	// min 4, max 2: min collapses onto max.
	assert urect(1, 1, 5, 5).inflate(-3) == URect{uvec2(2, 2), uvec2(2, 2)}
	assert irect(0, 0, 4, 4).inflate(-3) == IRect{ivec2(1, 1), ivec2(1, 1)}
	assert rect(0, 0, 4, 4).inflate(-3).width() == 0
	assert r.str() == 'Rect { min: [1, 2], max: [3, 6] }'
}
