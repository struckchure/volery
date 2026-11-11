// 4-component vectors. T2c completes this family; T2b needs the type for
// `Vec3T.extend` and `to_homogeneous`. glam's f32 `Vec4` is one of the eight
// 16-byte SIMD-layout types (T4a), built on `Vec4T[f32]`.
module math

// Vec4T is glam's 4-component vector over f32, f64, i32 or u32; use the
// aliases `DVec4`, `IVec4`, `UVec4` (glam's f32 `Vec4` is the SIMD-layout type).
pub struct Vec4T[T] {
pub mut:
	x T
	y T
	z T
	w T
}

// DVec4 is glam's `DVec4` (f64).
pub type DVec4 = Vec4T[f64]

// IVec4 is glam's `IVec4` (i32).
pub type IVec4 = Vec4T[i32]

// UVec4 is glam's `UVec4` (u32).
pub type UVec4 = Vec4T[u32]

// dvec4 creates a DVec4.
pub fn dvec4(x f64, y f64, z f64, w f64) DVec4 {
	return DVec4{x, y, z, w}
}

// ivec4 creates an IVec4.
pub fn ivec4(x i32, y i32, z i32, w i32) IVec4 {
	return IVec4{x, y, z, w}
}

// uvec4 creates a UVec4.
pub fn uvec4(x u32, y u32, z u32, w u32) UVec4 {
	return UVec4{x, y, z, w}
}
