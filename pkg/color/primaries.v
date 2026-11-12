module color

import volery.pkg.math

// Chromaticity is a position in the CIE 1931 xy chromaticity diagram: a
// colour's hue and saturation without its luminance (Bevy's `Chromaticity`,
// `primaries.rs`). Bevy's `Default` is D65; a V zero value is (0, 0), so use
// `chromaticity_d65`.
pub struct Chromaticity {
pub mut:
	// x is the x chromaticity coordinate; physical colours are in [0.0, 0.8].
	x f32
	// y is the y chromaticity coordinate; physical colours are in (0.0, 0.9].
	y f32
}

// chromaticity_new creates a Chromaticity from CIE 1931 xy coordinates
// (Bevy's `Chromaticity::new`).
pub fn chromaticity_new(x f32, y f32) Chromaticity {
	return Chromaticity{x, y}
}

// chromaticity_d65 is CIE Standard Illuminant D65, the white point of
// BT.709, BT.2020 and sRGB.
pub const chromaticity_d65 = Chromaticity{0.3127, 0.3290}

// chromaticity_d60 is the ACES white point, about CIE Standard Illuminant D60.
pub const chromaticity_d60 = Chromaticity{0.32168, 0.33767}

// to_xyza converts the chromaticity and a luminance to CIE 1931 XYZ, with
// alpha 1. A luminance of 1 is the reference white.
pub fn (c Chromaticity) to_xyza(luminance f32) Xyza {
	d := c.to_dxyz()
	return xyza_new(f32(d.x * f64(luminance)), luminance, f32(d.z * f64(luminance)),
		1.0)
}

// to_dxyz is the XYZ tristimulus value at luminance 1, in f64 for deriving
// matrices.
fn (c Chromaticity) to_dxyz() math.DVec3 {
	x := f64(c.x)
	y := f64(c.y)
	return math.dvec3(x / y, 1.0, (1.0 - x - y) / y)
}

// RgbPrimaries is a set of RGB primaries and a white point, which together
// define what a linear RGB colour looks like apart from brightness (Bevy's
// `RgbPrimaries`). Bevy's `Default` is BT.709; a V zero value is all zeros,
// so use `rgb_primaries_bt709`.
pub struct RgbPrimaries {
pub mut:
	red   Chromaticity
	green Chromaticity
	blue  Chromaticity
	// white is the chromaticity that (1, 1, 1) produces.
	white Chromaticity
}

// rgb_primaries_bt709 is ITU-R BT.709 with a D65 white point, the primaries
// of sRGB and `LinearRgba`.
pub const rgb_primaries_bt709 = RgbPrimaries{
	red:   Chromaticity{0.640, 0.330}
	green: Chromaticity{0.300, 0.600}
	blue:  Chromaticity{0.150, 0.060}
	white: chromaticity_d65
}

// rgb_primaries_bt2020 is ITU-R BT.2020 (Rec. 2020), wide gamut, D65 white.
pub const rgb_primaries_bt2020 = RgbPrimaries{
	red:   Chromaticity{0.708, 0.292}
	green: Chromaticity{0.170, 0.797}
	blue:  Chromaticity{0.131, 0.046}
	white: chromaticity_d65
}

// rgb_primaries_display_p3 is Display P3: the DCI-P3 primaries with a D65 white.
pub const rgb_primaries_display_p3 = RgbPrimaries{
	red:   Chromaticity{0.680, 0.320}
	green: Chromaticity{0.265, 0.690}
	blue:  Chromaticity{0.150, 0.060}
	white: chromaticity_d65
}

// rgb_primaries_aces_cg is ACEScg (AP1) with the ACES white point, for
// scene-linear rendering.
pub const rgb_primaries_aces_cg = RgbPrimaries{
	red:   Chromaticity{0.713, 0.293}
	green: Chromaticity{0.165, 0.830}
	blue:  Chromaticity{0.128, 0.044}
	white: chromaticity_d60
}

// matrix_to returns the matrix that converts linear RGB from these primaries
// to `dst`'s. White points are not adapted, so converting between sets with
// different whites (ACEScg and a D65 set) leaves a small shift in white. The
// matrix is computed in f64 and rounded to f32, as Bevy's is.
pub fn (p RgbPrimaries) matrix_to(dst RgbPrimaries) math.Mat3 {
	return dmat3_to_mat3(dst.rgb_to_xyz_dmat3().inverse() * p.rgb_to_xyz_dmat3())
}

// dmat3_to_mat3 is glam's `DMat3::as_mat3` (each element cast to f32). It is
// written out because `volery.pkg.math` never instantiates the generic
// `Mat3T[f64].as_mat3` itself: called from this module, V leaves the
// instance out of both cached objects and programs importing `volery.pkg.color`
// fail to link under `-cc cc` (math/README.md, V module-cache bug).
fn dmat3_to_mat3(d math.DMat3) math.Mat3 {
	return math.mat3(math.vec3(f32(d.x_axis.x), f32(d.x_axis.y), f32(d.x_axis.z)), math.vec3(f32(d.y_axis.x),
		f32(d.y_axis.y), f32(d.y_axis.z)), math.vec3(f32(d.z_axis.x), f32(d.z_axis.y),
		f32(d.z_axis.z)))
}

// rgb_to_xyz_dmat3 derives the RGB to XYZ matrix in f64 (Lindbloom's
// method): (1, 1, 1) maps to the white point at luminance 1.
fn (p RgbPrimaries) rgb_to_xyz_dmat3() math.DMat3 {
	primaries := math.dmat3_from_cols(p.red.to_dxyz(), p.green.to_dxyz(), p.blue.to_dxyz())
	// Scale each column so that (1, 1, 1) maps to the white point at Y = 1.
	scale := primaries.inverse().mul_vec3(p.white.to_dxyz())
	return primaries * math.dmat3_from_diagonal(scale)
}
