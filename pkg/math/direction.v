// Bevy 0.20's direction types (bevy_math/src/direction.rs): `Dir2`, `Dir3`,
// `Dir3A`, `Dir4`, unit vectors that can only be built through a
// normalising constructor (`dir3(v) !Dir3`) or an unchecked one that checks
// the length in debug builds.
//
// Each type embeds its vector, which is V's analogue of Bevy's `Deref`:
// `d.x`, `d.dot(v)`, `d.length()` work on a direction. Unlike Bevy's
// read-only `Deref`, V lets code holding a `mut` direction assign to the
// embedded components; don't, or the direction stops being unit length.
module math

// FRAC_1_SQRT_2 as f32 (Rust's `core::f32::consts::FRAC_1_SQRT_2`).
const frac_1_sqrt_2_f32 = f32(0.707106781186547524400844362104849039)

// Bevy's `Dir3::FRAC_1_SQRT_3`.
const frac_1_sqrt_3_f32 = f32(0.577350269189625764509148780501957456)

// InvalidDirectionKind is why a vector cannot become a direction (Bevy's
// `InvalidDirectionError` variants).
pub enum InvalidDirectionKind {
	zero     // the length is zero or very close to zero
	infinite // the length is infinite
	nan      // the length is NaN
}

// InvalidDirectionError is returned by the direction constructors (Bevy's
// `InvalidDirectionError`); match it with `err is InvalidDirectionError`.
pub struct InvalidDirectionError {
	Error
pub:
	kind InvalidDirectionKind
}

// msg returns Bevy's message for the error kind.
pub fn (e InvalidDirectionError) msg() string {
	return match e.kind {
		.zero { 'The length of the direction vector is zero or very close to zero' }
		.infinite { 'The length of the direction vector is `std::f32::INFINITY`' }
		.nan { 'The length of the direction vector is `NaN`' }
	}
}

// invalid_direction_error_from_length classifies the length of an invalid
// direction vector as Bevy does (`direction.rs:34-44`): NaN, then infinite,
// otherwise zero.
pub fn invalid_direction_error_from_length(length f32) InvalidDirectionError {
	kind := if s_is_nan(length) {
		InvalidDirectionKind.nan
	} else if !s_is_finite(length) {
		InvalidDirectionKind.infinite
	} else {
		InvalidDirectionKind.zero
	}
	return InvalidDirectionError{
		kind: kind
	}
}

// assert_is_normalized is Bevy's debug-build check (`direction.rs:55-78`):
// it panics when |length² − 1| > 2e-2 (or is NaN) and warns on stderr when
// it is above 2e-4. `-prod` builds skip it, as Bevy's release builds do.
fn assert_is_normalized(message string, length_squared f32) {
	$if !prod {
		length_error_squared := s_abs(length_squared - f32(1))
		if length_error_squared > f32(2e-2) || s_is_nan(length_error_squared) {
			panic('Error: ${message} The length is ${s_sqrt(length_squared)}.')
		} else if length_error_squared > f32(2e-4) {
			eprintln('Warning: ${message} The length is ${s_sqrt(length_squared)}.')
		}
	}
}

// --- Dir2 ------------------------------------------------------------------------

// Dir2 is a unit vector in 2D space (Bevy's `Dir2`).
pub struct Dir2 {
	Vec2
}

pub const dir2_x = Dir2{vec2_x}
pub const dir2_y = Dir2{vec2_y}
pub const dir2_neg_x = Dir2{vec2_neg_x}
pub const dir2_neg_y = Dir2{vec2_neg_y}
pub const dir2_axes = [dir2_x, dir2_y]!
pub const dir2_cardinals = [dir2_x, dir2_neg_x, dir2_y, dir2_neg_y]!
pub const dir2_north = Dir2{vec2_y}
pub const dir2_south = Dir2{vec2_neg_y}
pub const dir2_east = Dir2{vec2_x}
pub const dir2_west = Dir2{vec2_neg_x}
pub const dir2_north_east = Dir2{Vec2{frac_1_sqrt_2_f32, frac_1_sqrt_2_f32}}
pub const dir2_north_west = Dir2{Vec2{-frac_1_sqrt_2_f32, frac_1_sqrt_2_f32}}
pub const dir2_south_east = Dir2{Vec2{frac_1_sqrt_2_f32, -frac_1_sqrt_2_f32}}
pub const dir2_south_west = Dir2{Vec2{-frac_1_sqrt_2_f32, -frac_1_sqrt_2_f32}}
pub const dir2_diagonals = [dir2_north_east, dir2_north_west, dir2_south_east, dir2_south_west]!
pub const dir2_all_neighbors = [dir2_x, dir2_neg_x, dir2_y, dir2_neg_y, dir2_north_east,
	dir2_north_west, dir2_south_east, dir2_south_west]!

// dir2 normalises a finite, non-zero `v` into a direction (Bevy's
// `Dir2::new` and `TryFrom<Vec2>`).
pub fn dir2(v Vec2) !Dir2 {
	d, _ := dir2_new_and_length(v)!
	return d
}

// dir2_unchecked wraps an already normalised `v`; debug builds check the
// length (Bevy's `Dir2::new_unchecked`).
pub fn dir2_unchecked(v Vec2) Dir2 {
	assert_is_normalized('The vector given to `Dir2::new_unchecked` is not normalized.',
		v.length_squared())
	return Dir2{v}
}

// dir2_new_and_length normalises `v` and also returns its original length.
pub fn dir2_new_and_length(v Vec2) !(Dir2, f32) {
	length := v.length()
	if s_is_finite(length) && length > 0 {
		return Dir2{v.div_scalar(length)}, length
	}
	return invalid_direction_error_from_length(length)
}

// dir2_from_xy builds a direction from its components, normalising them.
pub fn dir2_from_xy(x f32, y f32) !Dir2 {
	return dir2(vec2(x, y))
}

// dir2_from_xy_unchecked builds a direction from already normalised components.
pub fn dir2_from_xy_unchecked(x f32, y f32) Dir2 {
	return dir2_unchecked(vec2(x, y))
}

// dir2_from_angle returns the direction `[cos(angle), sin(angle)]`.
pub fn dir2_from_angle(angle f32) Dir2 {
	return Dir2{vec2_from_angle(angle)}
}

// as_vec2 returns the direction as a Vec2 (Bevy's `as_vec2`, `From<Dir2> for Vec2`).
pub fn (d Dir2) as_vec2() Vec2 {
	return d.Vec2
}

// slerp interpolates toward `rhs` at a constant angular velocity: `s = 0`
// gives `d`, `s = 1` gives `rhs`.
pub fn (d Dir2) slerp(rhs Dir2, s f32) Dir2 {
	angle := d.Vec2.angle_to(rhs.Vec2)
	return rot2_radians(angle * s).mul_dir2(d)
}

// rotation_to returns the rotation that turns `d` into `other`.
pub fn (d Dir2) rotation_to(other Dir2) Rot2 {
	// Rotate `d` to the X axis, then the X axis to `other`.
	return other.rotation_from_x() * d.rotation_to_x()
}

// rotation_from returns the rotation that turns `other` into `d`.
pub fn (d Dir2) rotation_from(other Dir2) Rot2 {
	return other.rotation_to(d)
}

// rotation_from_x returns the rotation that turns the X axis into `d`.
pub fn (d Dir2) rotation_from_x() Rot2 {
	return rot2_from_sin_cos(d.y, d.x)
}

// rotation_to_x returns the rotation that turns `d` into the X axis.
pub fn (d Dir2) rotation_to_x() Rot2 {
	return d.rotation_from_x().inverse()
}

// rotation_from_y returns the rotation that turns the Y axis into `d`.
pub fn (d Dir2) rotation_from_y() Rot2 {
	return rot2_from_sin_cos(-d.x, d.y)
}

// rotation_to_y returns the rotation that turns `d` into the Y axis.
pub fn (d Dir2) rotation_to_y() Rot2 {
	return d.rotation_from_y().inverse()
}

// fast_renormalize approximately renormalises a nearly unit direction
// (`v * (0.5 * (3 − len²))`), to stop rounding error accumulating.
pub fn (d Dir2) fast_renormalize() Dir2 {
	length_squared := d.Vec2.length_squared()
	return Dir2{d.Vec2.mul_scalar(f32(0.5) * (f32(3) - length_squared))}
}

// perpendicular returns the direction rotated 90° counter-clockwise.
pub fn (d Dir2) perpendicular() Dir2 {
	return dir2_unchecked(d.as_vec2().perp())
}

// neg returns the opposite direction (Bevy's `-d`).
pub fn (d Dir2) neg() Dir2 {
	return Dir2{d.Vec2.neg()}
}

// str formats like Bevy's `Display`: the vector's `[x, y]`.
pub fn (d Dir2) str() string {
	return d.Vec2.str()
}

// --- Dir3 ------------------------------------------------------------------------

// Dir3 is a unit vector in 3D space (Bevy's `Dir3`).
pub struct Dir3 {
	Vec3
}

pub const dir3_x = Dir3{vec3_x}
pub const dir3_y = Dir3{vec3_y}
pub const dir3_z = Dir3{vec3_z}
pub const dir3_neg_x = Dir3{vec3_neg_x}
pub const dir3_neg_y = Dir3{vec3_neg_y}
pub const dir3_neg_z = Dir3{vec3_neg_z}
pub const dir3_axes = [dir3_x, dir3_y, dir3_z]!
pub const dir3_cardinals = [dir3_x, dir3_neg_x, dir3_y, dir3_neg_y, dir3_z, dir3_neg_z]!

// dir3_all_vertices points at the vertices of a cube centred on the origin.
pub const dir3_all_vertices = [
	Dir3{Vec3{frac_1_sqrt_3_f32, frac_1_sqrt_3_f32, frac_1_sqrt_3_f32}},
	Dir3{Vec3{-frac_1_sqrt_3_f32, frac_1_sqrt_3_f32, frac_1_sqrt_3_f32}},
	Dir3{Vec3{frac_1_sqrt_3_f32, -frac_1_sqrt_3_f32, frac_1_sqrt_3_f32}},
	Dir3{Vec3{-frac_1_sqrt_3_f32, -frac_1_sqrt_3_f32, frac_1_sqrt_3_f32}},
	Dir3{Vec3{frac_1_sqrt_3_f32, frac_1_sqrt_3_f32, -frac_1_sqrt_3_f32}},
	Dir3{Vec3{-frac_1_sqrt_3_f32, frac_1_sqrt_3_f32, -frac_1_sqrt_3_f32}},
	Dir3{Vec3{frac_1_sqrt_3_f32, -frac_1_sqrt_3_f32, -frac_1_sqrt_3_f32}},
	Dir3{Vec3{-frac_1_sqrt_3_f32, -frac_1_sqrt_3_f32, -frac_1_sqrt_3_f32}},
]!

// dir3_all_edges points at the centres of the edges of a cube.
pub const dir3_all_edges = [
	Dir3{Vec3{frac_1_sqrt_2_f32, frac_1_sqrt_2_f32, 0}},
	Dir3{Vec3{-frac_1_sqrt_2_f32, frac_1_sqrt_2_f32, 0}},
	Dir3{Vec3{frac_1_sqrt_2_f32, -frac_1_sqrt_2_f32, 0}},
	Dir3{Vec3{-frac_1_sqrt_2_f32, -frac_1_sqrt_2_f32, 0}},
	Dir3{Vec3{frac_1_sqrt_2_f32, 0, frac_1_sqrt_2_f32}},
	Dir3{Vec3{-frac_1_sqrt_2_f32, 0, frac_1_sqrt_2_f32}},
	Dir3{Vec3{frac_1_sqrt_2_f32, 0, -frac_1_sqrt_2_f32}},
	Dir3{Vec3{-frac_1_sqrt_2_f32, 0, -frac_1_sqrt_2_f32}},
	Dir3{Vec3{0, frac_1_sqrt_2_f32, frac_1_sqrt_2_f32}},
	Dir3{Vec3{0, -frac_1_sqrt_2_f32, frac_1_sqrt_2_f32}},
	Dir3{Vec3{0, frac_1_sqrt_2_f32, -frac_1_sqrt_2_f32}},
	Dir3{Vec3{0, -frac_1_sqrt_2_f32, -frac_1_sqrt_2_f32}},
]!

// dir3_all_neighbors is the 26-neighbourhood of a cell on a cube grid:
// the cardinals, then the edges, then the vertices.
pub const dir3_all_neighbors = [
	dir3_x,
	dir3_neg_x,
	dir3_y,
	dir3_neg_y,
	dir3_z,
	dir3_neg_z,
	Dir3{Vec3{frac_1_sqrt_2_f32, frac_1_sqrt_2_f32, 0}},
	Dir3{Vec3{-frac_1_sqrt_2_f32, frac_1_sqrt_2_f32, 0}},
	Dir3{Vec3{frac_1_sqrt_2_f32, -frac_1_sqrt_2_f32, 0}},
	Dir3{Vec3{-frac_1_sqrt_2_f32, -frac_1_sqrt_2_f32, 0}},
	Dir3{Vec3{frac_1_sqrt_2_f32, 0, frac_1_sqrt_2_f32}},
	Dir3{Vec3{-frac_1_sqrt_2_f32, 0, frac_1_sqrt_2_f32}},
	Dir3{Vec3{frac_1_sqrt_2_f32, 0, -frac_1_sqrt_2_f32}},
	Dir3{Vec3{-frac_1_sqrt_2_f32, 0, -frac_1_sqrt_2_f32}},
	Dir3{Vec3{0, frac_1_sqrt_2_f32, frac_1_sqrt_2_f32}},
	Dir3{Vec3{0, -frac_1_sqrt_2_f32, frac_1_sqrt_2_f32}},
	Dir3{Vec3{0, frac_1_sqrt_2_f32, -frac_1_sqrt_2_f32}},
	Dir3{Vec3{0, -frac_1_sqrt_2_f32, -frac_1_sqrt_2_f32}},
	Dir3{Vec3{frac_1_sqrt_3_f32, frac_1_sqrt_3_f32, frac_1_sqrt_3_f32}},
	Dir3{Vec3{-frac_1_sqrt_3_f32, frac_1_sqrt_3_f32, frac_1_sqrt_3_f32}},
	Dir3{Vec3{frac_1_sqrt_3_f32, -frac_1_sqrt_3_f32, frac_1_sqrt_3_f32}},
	Dir3{Vec3{-frac_1_sqrt_3_f32, -frac_1_sqrt_3_f32, frac_1_sqrt_3_f32}},
	Dir3{Vec3{frac_1_sqrt_3_f32, frac_1_sqrt_3_f32, -frac_1_sqrt_3_f32}},
	Dir3{Vec3{-frac_1_sqrt_3_f32, frac_1_sqrt_3_f32, -frac_1_sqrt_3_f32}},
	Dir3{Vec3{frac_1_sqrt_3_f32, -frac_1_sqrt_3_f32, -frac_1_sqrt_3_f32}},
	Dir3{Vec3{-frac_1_sqrt_3_f32, -frac_1_sqrt_3_f32, -frac_1_sqrt_3_f32}},
]!

// dir3 normalises a finite, non-zero `v` into a direction (Bevy's
// `Dir3::new` and `TryFrom<Vec3>`); the error says why it could not.
pub fn dir3(v Vec3) !Dir3 {
	d, _ := dir3_new_and_length(v)!
	return d
}

// dir3_unchecked wraps an already normalised `v`; debug builds check the
// length (Bevy's `Dir3::new_unchecked`).
pub fn dir3_unchecked(v Vec3) Dir3 {
	assert_is_normalized('The vector given to `Dir3::new_unchecked` is not normalized.',
		v.length_squared())
	return Dir3{v}
}

// dir3_new_and_length normalises `v` and also returns its original length.
pub fn dir3_new_and_length(v Vec3) !(Dir3, f32) {
	length := v.length()
	if s_is_finite(length) && length > 0 {
		return Dir3{v.div_scalar(length)}, length
	}
	return invalid_direction_error_from_length(length)
}

// dir3_from_xyz builds a direction from its components, normalising them.
pub fn dir3_from_xyz(x f32, y f32, z f32) !Dir3 {
	return dir3(vec3(x, y, z))
}

// dir3_from_xyz_unchecked builds a direction from already normalised components.
pub fn dir3_from_xyz_unchecked(x f32, y f32, z f32) Dir3 {
	return dir3_unchecked(vec3(x, y, z))
}

// as_vec3 returns the direction as a Vec3 (Bevy's `as_vec3`, `From<Dir3> for Vec3`).
pub fn (d Dir3) as_vec3() Vec3 {
	return d.Vec3
}

// to_dir3a converts to the 16-byte aligned `Dir3A` (Bevy's `From<Dir3>`).
pub fn (d Dir3) to_dir3a() Dir3A {
	return Dir3A{d.Vec3.to_vec3a()}
}

// slerp interpolates toward `rhs` at a constant angular velocity: `s = 0`
// gives `d`, `s = 1` gives `rhs`.
pub fn (d Dir3) slerp(rhs Dir3, s f32) Dir3 {
	q := quat_identity.slerp(quat_from_rotation_arc(d.Vec3, rhs.Vec3), s)
	return Dir3{q.mul_vec3(d.Vec3)}
}

// fast_renormalize approximately renormalises a nearly unit direction
// (`v * (0.5 * (3 − len²))`), to stop rounding error accumulating.
pub fn (d Dir3) fast_renormalize() Dir3 {
	length_squared := d.Vec3.length_squared()
	return Dir3{d.Vec3.mul_scalar(f32(0.5) * (f32(3) - length_squared))}
}

// neg returns the opposite direction (Bevy's `-d`).
pub fn (d Dir3) neg() Dir3 {
	return Dir3{d.Vec3.neg()}
}

// str formats like Bevy's `Display`: the vector's `[x, y, z]`.
pub fn (d Dir3) str() string {
	return d.Vec3.str()
}

// mul_dir3 rotates a direction (Bevy's `Quat * Dir3`); debug builds check
// that the result is still unit length.
pub fn (q Quat) mul_dir3(d Dir3) Dir3 {
	rotated := q.mul_vec3(d.Vec3)
	assert_is_normalized('`Dir3` is denormalized after rotation.', rotated.length_squared())
	return Dir3{rotated}
}

// --- Dir3A -----------------------------------------------------------------------

// Dir3A is a unit vector in 3D space stored as a 16-byte aligned `Vec3A`
// (Bevy's `Dir3A`).
pub struct Dir3A {
	Vec3A
}

pub const dir3a_x = Dir3A{vec3a_x}
pub const dir3a_y = Dir3A{vec3a_y}
pub const dir3a_z = Dir3A{vec3a_z}
pub const dir3a_neg_x = Dir3A{vec3a_neg_x}
pub const dir3a_neg_y = Dir3A{vec3a_neg_y}
pub const dir3a_neg_z = Dir3A{vec3a_neg_z}
pub const dir3a_axes = [dir3a_x, dir3a_y, dir3a_z]!

// dir3a normalises a finite, non-zero `v` into a direction (Bevy's
// `Dir3A::new` and `TryFrom<Vec3A>`).
pub fn dir3a(v Vec3A) !Dir3A {
	d, _ := dir3a_new_and_length(v)!
	return d
}

// dir3a_unchecked wraps an already normalised `v`; debug builds check the
// length (Bevy's `Dir3A::new_unchecked`).
pub fn dir3a_unchecked(v Vec3A) Dir3A {
	assert_is_normalized('The vector given to `Dir3A::new_unchecked` is not normalized.',
		v.length_squared())
	return Dir3A{v}
}

// dir3a_new_and_length normalises `v` and also returns its original length.
pub fn dir3a_new_and_length(v Vec3A) !(Dir3A, f32) {
	length := v.length()
	if s_is_finite(length) && length > 0 {
		return Dir3A{v.div_scalar(length)}, length
	}
	return invalid_direction_error_from_length(length)
}

// dir3a_from_xyz builds a direction from its components, normalising them.
pub fn dir3a_from_xyz(x f32, y f32, z f32) !Dir3A {
	return dir3a(vec3a(x, y, z))
}

// dir3a_from_xyz_unchecked builds a direction from already normalised components.
pub fn dir3a_from_xyz_unchecked(x f32, y f32, z f32) Dir3A {
	return dir3a_unchecked(vec3a(x, y, z))
}

// as_vec3a returns the direction as a Vec3A (Bevy's `as_vec3a`, `From<Dir3A> for Vec3A`).
pub fn (d Dir3A) as_vec3a() Vec3A {
	return d.Vec3A
}

// to_dir3 converts to `Dir3` (Bevy's `From<Dir3A> for Dir3`).
pub fn (d Dir3A) to_dir3() Dir3 {
	return Dir3{d.Vec3A.to_vec3()}
}

// slerp interpolates toward `rhs` at a constant angular velocity: `s = 0`
// gives `d`, `s = 1` gives `rhs`.
pub fn (d Dir3A) slerp(rhs Dir3A, s f32) Dir3A {
	q := quat_identity.slerp(quat_from_rotation_arc(d.Vec3A.to_vec3(), rhs.Vec3A.to_vec3()),
		s)
	return Dir3A{q.mul_vec3a(d.Vec3A)}
}

// fast_renormalize approximately renormalises a nearly unit direction
// (`v * (0.5 * (3 − len²))`), to stop rounding error accumulating.
pub fn (d Dir3A) fast_renormalize() Dir3A {
	length_squared := d.Vec3A.length_squared()
	return Dir3A{d.Vec3A.mul_scalar(f32(0.5) * (f32(3) - length_squared))}
}

// neg returns the opposite direction (Bevy's `-d`).
pub fn (d Dir3A) neg() Dir3A {
	return Dir3A{d.Vec3A.neg()}
}

// str formats like Bevy's `Display`: the vector's `[x, y, z]`.
pub fn (d Dir3A) str() string {
	return d.Vec3A.str()
}

// mul_dir3a rotates a direction (Bevy's `Quat * Dir3A`); debug builds check
// that the result is still unit length.
pub fn (q Quat) mul_dir3a(d Dir3A) Dir3A {
	rotated := q.mul_vec3a(d.Vec3A)
	assert_is_normalized('`Dir3A` is denormalized after rotation.', rotated.length_squared())
	return Dir3A{rotated}
}

// --- Dir4 ------------------------------------------------------------------------

// Dir4 is a unit vector in 4D space (Bevy's `Dir4`).
pub struct Dir4 {
	Vec4
}

pub const dir4_x = Dir4{vec4_x}
pub const dir4_y = Dir4{vec4_y}
pub const dir4_z = Dir4{vec4_z}
pub const dir4_w = Dir4{vec4_w}
pub const dir4_neg_x = Dir4{vec4_neg_x}
pub const dir4_neg_y = Dir4{vec4_neg_y}
pub const dir4_neg_z = Dir4{vec4_neg_z}
pub const dir4_neg_w = Dir4{vec4_neg_w}
pub const dir4_axes = [dir4_x, dir4_y, dir4_z, dir4_w]!

// dir4 normalises a finite, non-zero `v` into a direction (Bevy's
// `Dir4::new` and `TryFrom<Vec4>`).
pub fn dir4(v Vec4) !Dir4 {
	d, _ := dir4_new_and_length(v)!
	return d
}

// dir4_unchecked wraps an already normalised `v`; debug builds check the
// length (Bevy's `Dir4::new_unchecked`).
pub fn dir4_unchecked(v Vec4) Dir4 {
	assert_is_normalized('The vector given to `Dir4::new_unchecked` is not normalized.',
		v.length_squared())
	return Dir4{v}
}

// dir4_new_and_length normalises `v` and also returns its original length.
pub fn dir4_new_and_length(v Vec4) !(Dir4, f32) {
	length := v.length()
	if s_is_finite(length) && length > 0 {
		return Dir4{v.div_scalar(length)}, length
	}
	return invalid_direction_error_from_length(length)
}

// dir4_from_xyzw builds a direction from its components, normalising them.
pub fn dir4_from_xyzw(x f32, y f32, z f32, w f32) !Dir4 {
	return dir4(vec4(x, y, z, w))
}

// dir4_from_xyzw_unchecked builds a direction from already normalised components.
pub fn dir4_from_xyzw_unchecked(x f32, y f32, z f32, w f32) Dir4 {
	return dir4_unchecked(vec4(x, y, z, w))
}

// as_vec4 returns the direction as a Vec4 (Bevy's `as_vec4`, `From<Dir4> for Vec4`).
pub fn (d Dir4) as_vec4() Vec4 {
	return d.Vec4
}

// fast_renormalize approximately renormalises a nearly unit direction
// (`v * (0.5 * (3 − len²))`), to stop rounding error accumulating.
pub fn (d Dir4) fast_renormalize() Dir4 {
	length_squared := d.Vec4.length_squared()
	return Dir4{d.Vec4.mul_scalar(f32(0.5) * (f32(3) - length_squared))}
}

// neg returns the opposite direction (Bevy's `-d`).
pub fn (d Dir4) neg() Dir4 {
	return Dir4{d.Vec4.neg()}
}

// str formats like Bevy's `Display`: the vector's `[x, y, z, w]`.
pub fn (d Dir4) str() string {
	return d.Vec4.str()
}
