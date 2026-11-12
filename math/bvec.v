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

// BVec3 is a 3-component boolean mask.
pub struct BVec3 {
pub mut:
	x bool
	y bool
	z bool
}

// bvec3 creates a BVec3.
pub fn bvec3(x bool, y bool, z bool) BVec3 {
	return BVec3{x, y, z}
}

// bvec3_splat creates a BVec3 with all components `v`.
pub fn bvec3_splat(v bool) BVec3 {
	return BVec3{v, v, v}
}

// bvec3_from_array creates a BVec3 from `[x, y, z]`.
pub fn bvec3_from_array(a [3]bool) BVec3 {
	return BVec3{a[0], a[1], a[2]}
}

pub const bvec3_false = BVec3{false, false, false}
pub const bvec3_true = BVec3{true, true, true}

// bitmask returns x in bit 0, y in bit 1 and z in bit 2.
pub fn (m BVec3) bitmask() u32 {
	return u32(m.x) | (u32(m.y) << 1) | (u32(m.z) << 2)
}

// any reports whether any component is true.
pub fn (m BVec3) any() bool {
	return m.x || m.y || m.z
}

// all reports whether every component is true.
pub fn (m BVec3) all() bool {
	return m.x && m.y && m.z
}

// test returns component `index` (0 to 2); other indices panic, as in glam.
pub fn (m BVec3) test(index int) bool {
	return match index {
		0 { m.x }
		1 { m.y }
		2 { m.z }
		else { panic('index out of bounds') }
	}
}

// set sets component `index` (0 to 2); other indices panic, as in glam.
pub fn (mut m BVec3) set(index int, value bool) {
	match index {
		0 { m.x = value }
		1 { m.y = value }
		2 { m.z = value }
		else { panic('index out of bounds') }
	}
}

// to_array returns `[x, y, z]`.
pub fn (m BVec3) to_array() [3]bool {
	return [m.x, m.y, m.z]!
}

// to_u32_array returns each component as an all-ones (true) or zero mask.
pub fn (m BVec3) to_u32_array() [3]u32 {
	return [bool_mask_u32(m.x), bool_mask_u32(m.y), bool_mask_u32(m.z)]!
}

fn bool_mask_u32(b bool) u32 {
	return if b { u32_max } else { u32(0) }
}

// bitand is the component-wise AND (glam's `&`).
pub fn (a BVec3) bitand(b BVec3) BVec3 {
	return BVec3{a.x && b.x, a.y && b.y, a.z && b.z}
}

// bitor is the component-wise OR (glam's `|`).
pub fn (a BVec3) bitor(b BVec3) BVec3 {
	return BVec3{a.x || b.x, a.y || b.y, a.z || b.z}
}

// bitxor is the component-wise XOR (glam's `^`).
pub fn (a BVec3) bitxor(b BVec3) BVec3 {
	return BVec3{a.x != b.x, a.y != b.y, a.z != b.z}
}

// not is the component-wise NOT (glam's `!`).
pub fn (a BVec3) not() BVec3 {
	return BVec3{!a.x, !a.y, !a.z}
}

// as_vec3 converts true to 1.0 and false to 0.0 (glam's `From<BVec3>`).
pub fn (m BVec3) as_vec3() Vec3 {
	return Vec3{f32(int(m.x)), f32(int(m.y)), f32(int(m.z))}
}

// as_vec3a converts true to 1.0 and false to 0.0 (glam's `From<BVec3> for Vec3A`).
pub fn (m BVec3) as_vec3a() Vec3A {
	return Vec3A{f32(int(m.x)), f32(int(m.y)), f32(int(m.z)), 0}
}

// as_dvec3 converts true to 1.0 and false to 0.0.
pub fn (m BVec3) as_dvec3() DVec3 {
	return DVec3{f64(int(m.x)), f64(int(m.y)), f64(int(m.z))}
}

// as_ivec3 converts true to 1 and false to 0.
pub fn (m BVec3) as_ivec3() IVec3 {
	return IVec3{i32(m.x), i32(m.y), i32(m.z)}
}

// as_uvec3 converts true to 1 and false to 0.
pub fn (m BVec3) as_uvec3() UVec3 {
	return UVec3{u32(m.x), u32(m.y), u32(m.z)}
}

// str formats like glam's `Display`: `[true, false, true]`.
pub fn (m BVec3) str() string {
	return '[${m.x}, ${m.y}, ${m.z}]'
}

// BVec4 is a 4-component boolean mask.
pub struct BVec4 {
pub mut:
	x bool
	y bool
	z bool
	w bool
}

// bvec4 creates a BVec4.
pub fn bvec4(x bool, y bool, z bool, w bool) BVec4 {
	return BVec4{x, y, z, w}
}

// bvec4_splat creates a BVec4 with all components `v`.
pub fn bvec4_splat(v bool) BVec4 {
	return BVec4{v, v, v, v}
}

// bvec4_from_array creates a BVec4 from `[x, y, z, w]`.
pub fn bvec4_from_array(a [4]bool) BVec4 {
	return BVec4{a[0], a[1], a[2], a[3]}
}

pub const bvec4_false = BVec4{false, false, false, false}
pub const bvec4_true = BVec4{true, true, true, true}

// bitmask returns x, y, z and w in bits 0 to 3.
pub fn (m BVec4) bitmask() u32 {
	return u32(m.x) | (u32(m.y) << 1) | (u32(m.z) << 2) | (u32(m.w) << 3)
}

// any reports whether any component is true.
pub fn (m BVec4) any() bool {
	return m.x || m.y || m.z || m.w
}

// all reports whether every component is true.
pub fn (m BVec4) all() bool {
	return m.x && m.y && m.z && m.w
}

// test returns component `index` (0 to 3); other indices panic, as in glam.
pub fn (m BVec4) test(index int) bool {
	return match index {
		0 { m.x }
		1 { m.y }
		2 { m.z }
		3 { m.w }
		else { panic('index out of bounds') }
	}
}

// set sets component `index` (0 to 3); other indices panic, as in glam.
pub fn (mut m BVec4) set(index int, value bool) {
	match index {
		0 { m.x = value }
		1 { m.y = value }
		2 { m.z = value }
		3 { m.w = value }
		else { panic('index out of bounds') }
	}
}

// to_array returns `[x, y, z, w]`.
pub fn (m BVec4) to_array() [4]bool {
	return [m.x, m.y, m.z, m.w]!
}

// to_u32_array returns each component as an all-ones (true) or zero mask.
pub fn (m BVec4) to_u32_array() [4]u32 {
	return [bool_mask_u32(m.x), bool_mask_u32(m.y), bool_mask_u32(m.z), bool_mask_u32(m.w)]!
}

// bitand is the component-wise AND (glam's `&`).
pub fn (a BVec4) bitand(b BVec4) BVec4 {
	return BVec4{a.x && b.x, a.y && b.y, a.z && b.z, a.w && b.w}
}

// bitor is the component-wise OR (glam's `|`).
pub fn (a BVec4) bitor(b BVec4) BVec4 {
	return BVec4{a.x || b.x, a.y || b.y, a.z || b.z, a.w || b.w}
}

// bitxor is the component-wise XOR (glam's `^`).
pub fn (a BVec4) bitxor(b BVec4) BVec4 {
	return BVec4{a.x != b.x, a.y != b.y, a.z != b.z, a.w != b.w}
}

// not is the component-wise NOT (glam's `!`).
pub fn (a BVec4) not() BVec4 {
	return BVec4{!a.x, !a.y, !a.z, !a.w}
}

// as_vec4 converts true to 1.0 and false to 0.0 (glam's `From<BVec4> for Vec4`).
pub fn (m BVec4) as_vec4() Vec4 {
	return Vec4{f32(int(m.x)), f32(int(m.y)), f32(int(m.z)), f32(int(m.w))}
}

// as_dvec4 converts true to 1.0 and false to 0.0 (glam's `From<BVec4>`).
pub fn (m BVec4) as_dvec4() DVec4 {
	return DVec4{f64(int(m.x)), f64(int(m.y)), f64(int(m.z)), f64(int(m.w))}
}

// as_ivec4 converts true to 1 and false to 0.
pub fn (m BVec4) as_ivec4() IVec4 {
	return IVec4{i32(m.x), i32(m.y), i32(m.z), i32(m.w)}
}

// as_uvec4 converts true to 1 and false to 0.
pub fn (m BVec4) as_uvec4() UVec4 {
	return UVec4{u32(m.x), u32(m.y), u32(m.z), u32(m.w)}
}

// str formats like glam's `Display`: `[true, false, true, false]`.
pub fn (m BVec4) str() string {
	return '[${m.x}, ${m.y}, ${m.z}, ${m.w}]'
}
