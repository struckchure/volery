// Bevy 0.20's `Affine3Ext` (bevy_math/src/affine3.rs), which packs an
// `Affine3` for GPU buffers, and `reflection_matrix` (bevy_math/src/mat3.rs).
// Bevy's extension trait becomes methods on the `Affine3` alias and a
// module-level constructor. Conventions: math/README.md.
module math

// affine3_from_transpose builds an `Affine3` from the 3×4 transposed form
// that `to_transpose` produces (Bevy's `Affine3Ext::from_transpose`).
pub fn affine3_from_transpose(transposed [3]Vec4) Affine3 {
	transpose_3x3 := mat3_from_cols(transposed[0].xyz(), transposed[1].xyz(), transposed[2].xyz())
	translation := vec3(transposed[0].w, transposed[1].w, transposed[2].w)
	return affine3_from_mat3_translation(transpose_3x3.transpose(), translation)
}

// to_transpose returns the affine 4×3 matrix transposed to 3×4, as three
// rows (x, y, z of the matrix, then the translation in w), for packing into
// GPU buffers (Bevy's `Affine3Ext::to_transpose`).
pub fn (a Affine3) to_transpose() [3]Vec4 {
	transpose_3x3 := a.matrix3.transpose()
	return [
		transpose_3x3.x_axis.extend(a.translation.x).as_vec4(),
		transpose_3x3.y_axis.extend(a.translation.y).as_vec4(),
		transpose_3x3.z_axis.extend(a.translation.z).as_vec4(),
	]!
}

// inverse_transpose_3x3 returns the inverse transpose of the 3×3 part packed
// for GPU buffers: two `Vec4`s holding its first eight elements in column
// order, and the ninth (Bevy's `Affine3Ext::inverse_transpose_3x3`, used
// for normal matrices).
pub fn (a Affine3) inverse_transpose_3x3() ([2]Vec4, f32) {
	inverse_transpose_3x3 := Affine3T[f32](a).to_affine3a().inverse().matrix3.transpose()
	x := inverse_transpose_3x3.x_axis
	y := inverse_transpose_3x3.y_axis
	z := inverse_transpose_3x3.z_axis
	y_yz := y.yz()
	z_xy := z.xy()
	return [vec4(x.x, x.y, x.z, y.x), vec4(y_yz.x, y_yz.y, z_xy.x, z_xy.y)]!, z.z
}

// reflection_matrix returns the 3×3 matrix that reflects points across the
// plane through the origin with unit normal `plane_normal`: the Householder
// matrix I − 2NNᵀ (Bevy's `reflection_matrix`).
pub fn reflection_matrix(plane_normal Vec3) Mat3A {
	// N times Nᵀ.
	n := plane_normal.to_vec3a()
	n_nt := mat3a_from_cols(n.mul_scalar(plane_normal.x), n.mul_scalar(plane_normal.y),
		n.mul_scalar(plane_normal.z))
	return mat3a_identity - n_nt.mul_scalar(2.0)
}
