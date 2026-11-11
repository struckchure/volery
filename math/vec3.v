// 3-component vectors. T2b completes this family; T2a needs the type for
// `Vec2.extend`.
module math

// Vec3T is glam's 3-component vector over f32, f64, i32 or u32; use the
// aliases `Vec3`, `DVec3`, `IVec3`, `UVec3`.
pub struct Vec3T[T] {
pub mut:
	x T
	y T
	z T
}

// Vec3 is glam's `Vec3` (f32, 12 bytes).
pub type Vec3 = Vec3T[f32]

// DVec3 is glam's `DVec3` (f64).
pub type DVec3 = Vec3T[f64]

// IVec3 is glam's `IVec3` (i32).
pub type IVec3 = Vec3T[i32]

// UVec3 is glam's `UVec3` (u32).
pub type UVec3 = Vec3T[u32]

// vec3 creates a Vec3.
pub fn vec3(x f32, y f32, z f32) Vec3 {
	return Vec3{x, y, z}
}

// dvec3 creates a DVec3.
pub fn dvec3(x f64, y f64, z f64) DVec3 {
	return DVec3{x, y, z}
}

// ivec3 creates an IVec3.
pub fn ivec3(x i32, y i32, z i32) IVec3 {
	return IVec3{x, y, z}
}

// uvec3 creates a UVec3.
pub fn uvec3(x u32, y u32, z u32) UVec3 {
	return UVec3{x, y, z}
}
