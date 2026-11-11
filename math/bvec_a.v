// SIMD-layout boolean masks: glam 0.33's `BVec3A` and `BVec4A` as glam
// defines them without SIMD (src/bool/scalar/bvec3a.rs, bvec4a.rs): one u32
// per lane, all ones for true and zero for false, 16-byte aligned. They are
// the results of comparisons on `Vec3A` and `Vec4`. `test`, `bitmask`, `any`
// and `all` read bit 0 of each lane, as glam's do.
module math

const bool_lane = [u32(0), u32(0xffff_ffff)]!

fn lane(b bool) u32 {
	return bool_lane[int(b)]
}

// BVec3A is a 3-lane u32 mask (glam's `BVec3A`, 16 bytes, 16-byte aligned).
@[aligned: 16]
pub struct BVec3A {
pub mut:
	x u32
	y u32
	z u32
}

// bvec3a creates a BVec3A.
pub fn bvec3a(x bool, y bool, z bool) BVec3A {
	return BVec3A{lane(x), lane(y), lane(z)}
}

// bvec3a_splat creates a BVec3A with all lanes `v`.
pub fn bvec3a_splat(v bool) BVec3A {
	return bvec3a(v, v, v)
}

// bvec3a_from_array creates a BVec3A from `[x, y, z]`.
pub fn bvec3a_from_array(a [3]bool) BVec3A {
	return bvec3a(a[0], a[1], a[2])
}

fn bvec3a_from_bool(m BVec3) BVec3A {
	return bvec3a(m.x, m.y, m.z)
}

pub const bvec3a_false = BVec3A{0, 0, 0}
pub const bvec3a_true = BVec3A{0xffff_ffff, 0xffff_ffff, 0xffff_ffff}

// bitmask returns x in bit 0, y in bit 1 and z in bit 2.
pub fn (m BVec3A) bitmask() u32 {
	return (m.x & 1) | ((m.y & 1) << 1) | ((m.z & 1) << 2)
}

// any reports whether any lane is true.
pub fn (m BVec3A) any() bool {
	return ((m.x | m.y | m.z) & 1) != 0
}

// all reports whether every lane is true.
pub fn (m BVec3A) all() bool {
	return ((m.x & m.y & m.z) & 1) != 0
}

// test returns lane `index` (0 to 2); other indices panic, as in glam.
pub fn (m BVec3A) test(index int) bool {
	return match index {
		0 { (m.x & 1) != 0 }
		1 { (m.y & 1) != 0 }
		2 { (m.z & 1) != 0 }
		else { panic('index out of bounds') }
	}
}

// set sets lane `index` (0 to 2); other indices panic, as in glam.
pub fn (mut m BVec3A) set(index int, value bool) {
	match index {
		0 { m.x = lane(value) }
		1 { m.y = lane(value) }
		2 { m.z = lane(value) }
		else { panic('index out of bounds') }
	}
}

// to_array returns the lanes as bools (glam's `From<BVec3A> for [bool; 3]`).
pub fn (m BVec3A) to_array() [3]bool {
	return [(m.x & 1) != 0, (m.y & 1) != 0, (m.z & 1) != 0]!
}

// to_u32_array returns the raw lanes (glam's `From<BVec3A> for [u32; 3]`).
pub fn (m BVec3A) to_u32_array() [3]u32 {
	return [m.x, m.y, m.z]!
}

// bitand is the lane-wise AND (glam's `&`).
pub fn (a BVec3A) bitand(b BVec3A) BVec3A {
	return BVec3A{a.x & b.x, a.y & b.y, a.z & b.z}
}

// bitor is the lane-wise OR (glam's `|`).
pub fn (a BVec3A) bitor(b BVec3A) BVec3A {
	return BVec3A{a.x | b.x, a.y | b.y, a.z | b.z}
}

// bitxor is the lane-wise XOR (glam's `^`).
pub fn (a BVec3A) bitxor(b BVec3A) BVec3A {
	return BVec3A{a.x ^ b.x, a.y ^ b.y, a.z ^ b.z}
}

// not is the lane-wise NOT (glam's `!`).
pub fn (a BVec3A) not() BVec3A {
	return BVec3A{~a.x, ~a.y, ~a.z}
}

// as_vec3a converts true to 1.0 and false to 0.0 (glam's `From<BVec3A> for Vec3A`).
pub fn (m BVec3A) as_vec3a() Vec3A {
	a := m.to_array()
	return Vec3A{f32(int(a[0])), f32(int(a[1])), f32(int(a[2])), 0}
}

// str formats like glam's `Display`: `[true, false, true]`.
pub fn (m BVec3A) str() string {
	a := m.to_array()
	return '[${a[0]}, ${a[1]}, ${a[2]}]'
}

// BVec4A is a 4-lane u32 mask (glam's `BVec4A`, 16 bytes, 16-byte aligned).
@[aligned: 16]
pub struct BVec4A {
pub mut:
	x u32
	y u32
	z u32
	w u32
}

// bvec4a creates a BVec4A.
pub fn bvec4a(x bool, y bool, z bool, w bool) BVec4A {
	return BVec4A{lane(x), lane(y), lane(z), lane(w)}
}

// bvec4a_splat creates a BVec4A with all lanes `v`.
pub fn bvec4a_splat(v bool) BVec4A {
	return bvec4a(v, v, v, v)
}

// bvec4a_from_array creates a BVec4A from `[x, y, z, w]`.
pub fn bvec4a_from_array(a [4]bool) BVec4A {
	return bvec4a(a[0], a[1], a[2], a[3])
}

fn bvec4a_from_bool(m BVec4) BVec4A {
	return bvec4a(m.x, m.y, m.z, m.w)
}

pub const bvec4a_false = BVec4A{0, 0, 0, 0}
pub const bvec4a_true = BVec4A{0xffff_ffff, 0xffff_ffff, 0xffff_ffff, 0xffff_ffff}

// bitmask returns x, y, z and w in bits 0 to 3.
pub fn (m BVec4A) bitmask() u32 {
	return (m.x & 1) | ((m.y & 1) << 1) | ((m.z & 1) << 2) | ((m.w & 1) << 3)
}

// any reports whether any lane is true.
pub fn (m BVec4A) any() bool {
	return ((m.x | m.y | m.z | m.w) & 1) != 0
}

// all reports whether every lane is true.
pub fn (m BVec4A) all() bool {
	return ((m.x & m.y & m.z & m.w) & 1) != 0
}

// test returns lane `index` (0 to 3); other indices panic, as in glam.
pub fn (m BVec4A) test(index int) bool {
	return match index {
		0 { (m.x & 1) != 0 }
		1 { (m.y & 1) != 0 }
		2 { (m.z & 1) != 0 }
		3 { (m.w & 1) != 0 }
		else { panic('index out of bounds') }
	}
}

// set sets lane `index` (0 to 3); other indices panic, as in glam.
pub fn (mut m BVec4A) set(index int, value bool) {
	match index {
		0 { m.x = lane(value) }
		1 { m.y = lane(value) }
		2 { m.z = lane(value) }
		3 { m.w = lane(value) }
		else { panic('index out of bounds') }
	}
}

// to_array returns the lanes as bools (glam's `From<BVec4A> for [bool; 4]`).
pub fn (m BVec4A) to_array() [4]bool {
	return [(m.x & 1) != 0, (m.y & 1) != 0, (m.z & 1) != 0, (m.w & 1) != 0]!
}

// to_u32_array returns the raw lanes (glam's `From<BVec4A> for [u32; 4]`).
pub fn (m BVec4A) to_u32_array() [4]u32 {
	return [m.x, m.y, m.z, m.w]!
}

// bitand is the lane-wise AND (glam's `&`).
pub fn (a BVec4A) bitand(b BVec4A) BVec4A {
	return BVec4A{a.x & b.x, a.y & b.y, a.z & b.z, a.w & b.w}
}

// bitor is the lane-wise OR (glam's `|`).
pub fn (a BVec4A) bitor(b BVec4A) BVec4A {
	return BVec4A{a.x | b.x, a.y | b.y, a.z | b.z, a.w | b.w}
}

// bitxor is the lane-wise XOR (glam's `^`).
pub fn (a BVec4A) bitxor(b BVec4A) BVec4A {
	return BVec4A{a.x ^ b.x, a.y ^ b.y, a.z ^ b.z, a.w ^ b.w}
}

// not is the lane-wise NOT (glam's `!`).
pub fn (a BVec4A) not() BVec4A {
	return BVec4A{~a.x, ~a.y, ~a.z, ~a.w}
}

// as_vec4 converts true to 1.0 and false to 0.0 (glam's `From<BVec4A> for Vec4`).
pub fn (m BVec4A) as_vec4() Vec4 {
	a := m.to_array()
	return Vec4{f32(int(a[0])), f32(int(a[1])), f32(int(a[2])), f32(int(a[3]))}
}

// str formats like glam's `Display`: `[true, false, true, false]`.
pub fn (m BVec4A) str() string {
	a := m.to_array()
	return '[${a[0]}, ${a[1]}, ${a[2]}, ${a[3]}]'
}
