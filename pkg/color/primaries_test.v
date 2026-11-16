module color

import volery.pkg.math

// Bevy testing.rs `assert_mat3_approx_eq`.
fn assert_mat3_approx_eq(a math.Mat3, b math.Mat3, tolerance f32) {
	for col in 0 .. 3 {
		for row in 0 .. 3 {
			x := a.col(col).get(row)
			y := b.col(col).get(row)
			assert x == x && y == y, 'NaN at column ${col}, row ${row}'
			d := if x > y { x - y } else { y - x }
			assert d < tolerance, 'matrices differ at column ${col}, row ${row}: ${a} != ${b}'
		}
	}
}

const all_primaries = [rgb_primaries_bt709, rgb_primaries_bt2020, rgb_primaries_display_p3,
	rgb_primaries_aces_cg]

// Bevy primaries.rs:174 `bt709_to_bt2020_matches_bt2087`: ITU-R BT.2087-0's
// published Rec.709 to Rec.2020 matrix (table in section 2.2.1).
fn test_bt709_to_bt2020_matches_bt2087() {
	expected := math.mat3_from_cols_array_2d([[f32(0.6274), 0.0691, 0.0164]!,
		[f32(0.3293), 0.9195, 0.0880]!, [f32(0.0433), 0.0114, 0.8956]!]!)
	m := rgb_primaries_bt709.matrix_to(rgb_primaries_bt2020)
	assert_mat3_approx_eq(m, expected, 1e-4)
}

// Bevy primaries.rs:186 `rgb_to_rgb_round_trip_is_identity`.
fn test_rgb_to_rgb_round_trip_is_identity() {
	for src in all_primaries {
		for dst in all_primaries {
			round_trip := dst.matrix_to(src) * src.matrix_to(dst)
			assert_mat3_approx_eq(round_trip, math.mat3_identity, 1e-6)
		}
	}
}

// Bevy primaries.rs:202 `white_maps_to_white_point`.
fn test_white_maps_to_white_point() {
	for p in all_primaries {
		white_xyz := p.rgb_to_xyz_dmat3().as_mat3().mul_vec3(math.vec3_one)
		expected := p.white.to_xyza(1.0)
		assert_approx_eq(white_xyz.x, expected.x, 1e-6)
		assert_approx_eq(white_xyz.y, expected.y, 1e-6)
		assert_approx_eq(white_xyz.z, expected.z, 1e-6)
	}
}

// Bevy primaries.rs:218 `bt709_matrix_matches_crate_srgb_matrix`: this
// module's sRGB matrices use Lindbloom's D65 (XYZ 0.95047, 1.0, 1.08883, ASTM
// E308); white from the BT.709 chromaticity differs by about 2e-4.
fn test_bt709_matrix_matches_crate_srgb_matrix() {
	expected := math.mat3_from_cols_array_2d([[f32(0.4124564), 0.2126729, 0.0193339]!,
		[f32(0.3575761), 0.7151522, 0.119192]!, [f32(0.1804375), 0.072175, 0.9503041]!]!)
	m := rgb_primaries_bt709.rgb_to_xyz_dmat3().as_mat3()
	assert_mat3_approx_eq(m, expected, 5e-4)
}

// Bevy primaries.rs:232 `chromaticity_to_xyza`.
fn test_chromaticity_to_xyza() {
	xyz := chromaticity_d65.to_xyza(1.0)
	assert_approx_eq(xyz.x, 0.9504559, 1e-6)
	assert_approx_eq(xyz.y, 1.0, 1e-6)
	assert_approx_eq(xyz.z, 1.0890578, 1e-6)
	assert_approx_eq(xyz.alpha, 1.0, 1e-6)

	xyz2 := chromaticity_d65.to_xyza(2.0)
	assert_approx_eq(xyz2.y, 2.0, 1e-6)
	assert_approx_eq(xyz2.x, 2.0 * 0.9504559, 1e-5)
}

// --- our own ------------------------------------------------------------------

// Converting to the same primaries is the identity; ACEScg differs from the
// D65 sets; the constants carry Bevy's values.
fn test_primaries_constants_and_self_matrix() {
	for p in all_primaries {
		assert_mat3_approx_eq(p.matrix_to(p), math.mat3_identity, 1e-6)
	}
	assert rgb_primaries_aces_cg.white == chromaticity_d60
	assert rgb_primaries_bt709.white == chromaticity_d65
	assert chromaticity_new(0.3127, 0.3290) == chromaticity_d65
	// BT.709 red in BT.2020 is still inside the gamut: all components >= 0.
	r := rgb_primaries_bt709.matrix_to(rgb_primaries_bt2020).mul_vec3(math.vec3(1.0, 0.0,
		0.0))
	assert r.x > 0 && r.y > 0 && r.z > 0
}
