// Boolean vectors: the result of component-wise comparisons (glam
// src/bool/bvec*.rs). V cannot overload `&`, `|`, `^` or `!`, so they are
// the methods `bitand`, `bitor`, `bitxor` and `not` (Rust's trait names).
module math

// BVec2 is a 2-component boolean mask.
pub struct BVec2 {
pub mut:
	x bool
	y bool
}

// bvec2 creates a BVec2.
pub fn bvec2(x bool, y bool) BVec2 {
	return BVec2{x, y}
}

// bvec2_splat creates a BVec2 with both components `v`.
pub fn bvec2_splat(v bool) BVec2 {
	return BVec2{v, v}
}

// bvec2_from_array creates a BVec2 from `[x, y]`.
pub fn bvec2_from_array(a [2]bool) BVec2 {
	return BVec2{a[0], a[1]}
}

pub const bvec2_false = BVec2{false, false}
pub const bvec2_true = BVec2{true, true}

// bitmask returns x in bit 0 and y in bit 1.
pub fn (m BVec2) bitmask() u32 {
	return u32(m.x) | (u32(m.y) << 1)
}

// any reports whether any component is true.
pub fn (m BVec2) any() bool {
	return m.x || m.y
}

// all reports whether every component is true.
pub fn (m BVec2) all() bool {
	return m.x && m.y
}

// test returns component `index` (0 or 1); other indices panic, as in glam.
pub fn (m BVec2) test(index int) bool {
	return match index {
		0 { m.x }
		1 { m.y }
		else { panic('index out of bounds') }
	}
}

// set sets component `index` (0 or 1); other indices panic, as in glam.
pub fn (mut m BVec2) set(index int, value bool) {
	match index {
		0 { m.x = value }
		1 { m.y = value }
		else { panic('index out of bounds') }
	}
}

// to_array returns `[x, y]`.
pub fn (m BVec2) to_array() [2]bool {
	return [m.x, m.y]!
}

// to_u32_array returns each component as an all-ones (true) or zero mask.
pub fn (m BVec2) to_u32_array() [2]u32 {
	return [if m.x { u32_max } else { u32(0) }, if m.y { u32_max } else { u32(0) }]!
}

// bitand is the component-wise AND (glam's `&`).
pub fn (a BVec2) bitand(b BVec2) BVec2 {
	return BVec2{a.x && b.x, a.y && b.y}
}

// bitor is the component-wise OR (glam's `|`).
pub fn (a BVec2) bitor(b BVec2) BVec2 {
	return BVec2{a.x || b.x, a.y || b.y}
}

// bitxor is the component-wise XOR (glam's `^`).
pub fn (a BVec2) bitxor(b BVec2) BVec2 {
	return BVec2{a.x != b.x, a.y != b.y}
}

// not is the component-wise NOT (glam's `!`).
pub fn (a BVec2) not() BVec2 {
	return BVec2{!a.x, !a.y}
}

// as_vec2 converts true to 1.0 and false to 0.0 (glam's `From<BVec2>`).
pub fn (m BVec2) as_vec2() Vec2 {
	return Vec2{f32(int(m.x)), f32(int(m.y))}
}

// as_dvec2 converts true to 1.0 and false to 0.0.
pub fn (m BVec2) as_dvec2() DVec2 {
	return DVec2{f64(int(m.x)), f64(int(m.y))}
}

// as_ivec2 converts true to 1 and false to 0.
pub fn (m BVec2) as_ivec2() IVec2 {
	return IVec2{i32(m.x), i32(m.y)}
}

// as_uvec2 converts true to 1 and false to 0.
pub fn (m BVec2) as_uvec2() UVec2 {
	return UVec2{u32(m.x), u32(m.y)}
}

// str formats like glam's `Display`: `[true, false]`.
pub fn (m BVec2) str() string {
	return '[${m.x}, ${m.y}]'
}
