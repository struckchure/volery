// Ports of glam 0.33.12's tests/camera.rs (`impl_camera_tests` for `camera`
// and `dcamera`), run for f32 and f64. glam's macro instantiates each test
// once per module (`view_rh::yup`, `view_rh::zup`, `pipeline_lh::yup`, …);
// here each glam test name is one V test that runs every module's
// configuration. `assert_approx_eq!` without a tolerance is glam's
// `f32::EPSILON` for both types (`glam_eps`).
//
// Not ported: `should_glam_assert!` cases (V tests cannot catch a panic;
// `test_deprecated_projection_glam_assert` is only those). `mod affine3a`
// (T4c) and `mod mat3a` (T4b) are at the end of this file.
module camera

import volery.pkg.math
import volery.pkg.math.libm

struct AxisConfig[T] {
	forward math.Vec3T[T]
	right   math.Vec3T[T]
	up      math.Vec3T[T]
}

struct NdcConfig[T] {
	z_near T
	z_far  T
	y_down bool
}

// A view or pipeline module of glam's test: handedness and world axes.
struct Case[T] {
	name  string
	rh    bool
	world AxisConfig[T]
}

fn v3[T](x T, y T, z T) math.Vec3T[T] {
	return math.Vec3T[T]{x, y, z}
}

fn vec4[T](x T, y T, z T, w T) math.Vec4T[T] {
	return math.Vec4T[T]{x, y, z, w}
}

fn glam_eps[T]() T {
	return T(1.1920929e-07)
}

fn approx[T](a T, b T, eps T) bool {
	d := a - b
	return (if d < 0 { -d } else { d }) <= eps
}

// deg is Rust's `to_radians`: `x * (π / 180)` in T's precision.
fn deg[T](x T) T {
	return x * (T(pi) / T(180))
}

fn tan_of[T](x T) T {
	$if T is f32 {
		return libm.tanf(x)
	} $else {
		return libm.tan(x)
	}
}

fn ndc_opengl[T]() NdcConfig[T] {
	return NdcConfig[T]{T(-1), T(1), false}
}

fn ndc_vulkan[T]() NdcConfig[T] {
	return NdcConfig[T]{T(0), T(1), true}
}

fn ndc_directx[T]() NdcConfig[T] {
	return NdcConfig[T]{T(0), T(1), false}
}

// tests/camera.rs:36 (RH_YUP_AXES), :45 (LH_YUP_AXES), :55 (RH_ZUP_AXES),
// :64 (LH_ZUP_AXES), :347 (GLTF_AXES)
fn rh_yup_axes[T]() AxisConfig[T] {
	return AxisConfig[T]{v3(T(0), T(0), T(-1)), v3(T(1), T(0), T(0)), v3(T(0), T(1), T(0))}
}

fn lh_yup_axes[T]() AxisConfig[T] {
	return AxisConfig[T]{v3(T(0), T(0), T(1)), v3(T(1), T(0), T(0)), v3(T(0), T(1), T(0))}
}

fn rh_zup_axes[T]() AxisConfig[T] {
	return AxisConfig[T]{v3(T(0), T(1), T(0)), v3(T(1), T(0), T(0)), v3(T(0), T(0), T(1))}
}

fn lh_zup_axes[T]() AxisConfig[T] {
	return AxisConfig[T]{v3(T(1), T(0), T(0)), v3(T(0), T(1), T(0)), v3(T(0), T(0), T(1))}
}

fn gltf_axes[T]() AxisConfig[T] {
	return AxisConfig[T]{v3(T(0), T(0), T(1)), v3(T(-1), T(0), T(0)), v3(T(0), T(1), T(0))}
}

// view_cases are glam's `view_rh::{yup, zup}` and `view_lh::{yup, zup}`.
fn view_cases[T]() []Case[T] {
	mut cases := []Case[T]{}
	cases << Case[T]{'view_rh::yup', true, rh_yup_axes[T]()}
	cases << Case[T]{'view_rh::zup', true, rh_zup_axes[T]()}
	cases << Case[T]{'view_lh::yup', false, lh_yup_axes[T]()}
	cases << Case[T]{'view_lh::zup', false, lh_zup_axes[T]()}
	return cases
}

// pipeline_cases are glam's `pipeline_rh::{yup, zup, gltf}` and
// `pipeline_lh::{yup, zup}`.
fn pipeline_cases[T]() []Case[T] {
	mut cases := []Case[T]{}
	cases << Case[T]{'pipeline_rh::yup', true, rh_yup_axes[T]()}
	cases << Case[T]{'pipeline_rh::zup', true, rh_zup_axes[T]()}
	cases << Case[T]{'pipeline_rh::gltf', true, gltf_axes[T]()}
	cases << Case[T]{'pipeline_lh::yup', false, lh_yup_axes[T]()}
	cases << Case[T]{'pipeline_lh::zup', false, lh_zup_axes[T]()}
	return cases
}

// --- `view` and `proj` of one handedness (glam's `use glam::$camera::rh::view`) ---

fn view_look_at_affine3[T](rh bool, eye math.Vec3T[T], center math.Vec3T[T], up math.Vec3T[T]) math.Affine3T[T] {
	return if rh {
		rh_look_at_affine3(eye, center, up)
	} else {
		lh_look_at_affine3(eye, center, up)
	}
}

fn view_look_to_affine3[T](rh bool, eye math.Vec3T[T], dir math.Vec3T[T], up math.Vec3T[T]) math.Affine3T[T] {
	return if rh { rh_look_to_affine3(eye, dir, up) } else { lh_look_to_affine3(eye, dir, up) }
}

fn view_look_at_mat4[T](rh bool, eye math.Vec3T[T], center math.Vec3T[T], up math.Vec3T[T]) math.Mat4T[T] {
	return if rh { rh_look_at_mat4(eye, center, up) } else { lh_look_at_mat4(eye, center, up) }
}

fn view_look_to_mat4[T](rh bool, eye math.Vec3T[T], dir math.Vec3T[T], up math.Vec3T[T]) math.Mat4T[T] {
	return if rh { rh_look_to_mat4(eye, dir, up) } else { lh_look_to_mat4(eye, dir, up) }
}

fn view_look_at_mat3[T](rh bool, eye math.Vec3T[T], center math.Vec3T[T], up math.Vec3T[T]) math.Mat3T[T] {
	return if rh { rh_look_at_mat3(eye, center, up) } else { lh_look_at_mat3(eye, center, up) }
}

fn view_look_to_mat3[T](rh bool, dir math.Vec3T[T], up math.Vec3T[T]) math.Mat3T[T] {
	return if rh { rh_look_to_mat3(dir, up) } else { lh_look_to_mat3(dir, up) }
}

fn opengl_perspective[T](rh bool, fov T, aspect T, near T, far T) math.Mat4T[T] {
	return if rh {
		rh_opengl_perspective(fov, aspect, near, far)
	} else {
		lh_opengl_perspective(fov, aspect, near, far)
	}
}

fn vulkan_perspective[T](rh bool, fov T, aspect T, near T, far T) math.Mat4T[T] {
	return if rh {
		rh_vulkan_perspective(fov, aspect, near, far)
	} else {
		lh_vulkan_perspective(fov, aspect, near, far)
	}
}

fn directx_perspective[T](rh bool, fov T, aspect T, near T, far T) math.Mat4T[T] {
	return if rh {
		rh_directx_perspective(fov, aspect, near, far)
	} else {
		lh_directx_perspective(fov, aspect, near, far)
	}
}

// --- shared checks (tests/camera.rs:71-199) ----------------------------------------

fn project[T](m math.Mat4T[T], p math.Vec3T[T]) math.Vec3T[T] {
	return m.mul_vec4(p.to_homogeneous()).project()
}

fn project2[T](proj math.Mat4T[T], view math.Mat4T[T], p math.Vec3T[T]) math.Vec3T[T] {
	return proj.mul_vec4(view.mul_vec4(p.to_homogeneous())).project()
}

// tests/camera.rs:196
fn handedness_sign[T](axes AxisConfig[T]) T {
	d := axes.right.dot(axes.up.cross(axes.forward))
	return if d < 0 { T(-1) } else { T(1) }
}

// tests/camera.rs:71
fn check_view[T](world AxisConfig[T], view math.Mat4T[T]) {
	eps := T(1e-6)
	// Right maps to +X in view space
	mut p := project(view, world.right.mul_scalar(T(5)))
	assert approx(p.x, T(5), eps) && approx(p.y, T(0), eps) && approx(p.z, T(0), eps)
	// Up maps to +Y in view space
	p = project(view, world.up.mul_scalar(T(5)))
	assert approx(p.x, T(0), eps) && approx(p.y, T(5), eps) && approx(p.z, T(0), eps)
	// Forward maps to Z in view space, sign given by the handedness
	fwd := project(view, world.forward.mul_scalar(T(5)))
	expected_z := handedness_sign(world) * T(5)
	assert approx(fwd.x, T(0), eps) && approx(fwd.y, T(0), eps)
	assert approx(fwd.z, expected_z, eps)
	// Point behind the camera: opposite Z sign from forward
	behind := project(view, world.forward.neg().mul_scalar(T(5)))
	assert approx(behind.x, T(0), eps) && approx(behind.y, T(0), eps)
	assert approx(behind.z, -expected_z, eps)
	// Camera eye maps to view-space origin
	p = project(view, math.Vec3T[T]{})
	assert p.abs_diff_eq(math.Vec3T[T]{}, eps)
}

// tests/camera.rs:103
fn check_proj_direction[T](world AxisConfig[T], ndc NdcConfig[T], view math.Mat4T[T], proj math.Mat4T[T]) {
	eps := T(1e-6)
	fwd5 := world.forward.mul_scalar(T(5))
	// Point directly forward: NDC centre
	mut pt := project2(proj, view, fwd5)
	assert approx(pt.x, T(0), eps) && approx(pt.y, T(0), eps)
	// Offset right: positive x; left: negative x
	pt = project2(proj, view, fwd5 + world.right)
	assert pt.x > 0
	pt = project2(proj, view, fwd5 - world.right)
	assert pt.x < 0
	// Offset up / down: y sign depends on whether NDC Y is flipped
	pt = project2(proj, view, fwd5 + world.up)
	if ndc.y_down {
		assert pt.y < 0
	} else {
		assert pt.y > 0
	}
	pt = project2(proj, view, fwd5 - world.up)
	if ndc.y_down {
		assert pt.y > 0
	} else {
		assert pt.y < 0
	}
}

// tests/camera.rs:136
fn check_proj_near_far[T](world AxisConfig[T], ndc NdcConfig[T], view math.Mat4T[T], proj math.Mat4T[T]) {
	eps := T(1e-6)
	mut pt := project2(proj, view, world.forward.mul_scalar(T(1)))
	assert approx(pt.x, T(0), eps) && approx(pt.y, T(0), eps)
	assert approx(pt.z, ndc.z_near, eps)
	pt = project2(proj, view, world.forward.mul_scalar(T(10)))
	assert approx(pt.x, T(0), eps) && approx(pt.y, T(0), eps)
	assert approx(pt.z, ndc.z_far, eps)
}

// tests/camera.rs:150
fn check_proj_near[T](world AxisConfig[T], ndc NdcConfig[T], view math.Mat4T[T], proj math.Mat4T[T]) {
	eps := T(1e-6)
	pt := project2(proj, view, world.forward.mul_scalar(T(1)))
	assert approx(pt.x, T(0), eps) && approx(pt.y, T(0), eps)
	assert approx(pt.z, ndc.z_near, eps)
}

// tests/camera.rs:159
fn check_proj_reverse_near[T](world AxisConfig[T], ndc NdcConfig[T], view math.Mat4T[T], proj math.Mat4T[T]) {
	eps := T(1e-6)
	pt := project2(proj, view, world.forward.mul_scalar(T(1)))
	assert approx(pt.x, T(0), eps) && approx(pt.y, T(0), eps)
	assert approx(pt.z, ndc.z_far, eps)
}

// tests/camera.rs:172
fn check_view_rotation_mat3[T](world AxisConfig[T], rot math.Mat3T[T]) {
	eps := T(1e-6)
	expected_z := handedness_sign(world) * T(5)
	mut p := rot.mul_vec3(world.right.mul_scalar(T(5)))
	assert approx(p.x, T(5), eps) && approx(p.y, T(0), eps) && approx(p.z, T(0), eps)
	p = rot.mul_vec3(world.up.mul_scalar(T(5)))
	assert approx(p.x, T(0), eps) && approx(p.y, T(5), eps) && approx(p.z, T(0), eps)
	p = rot.mul_vec3(world.forward.mul_scalar(T(5)))
	assert approx(p.x, T(0), eps) && approx(p.y, T(0), eps) && approx(p.z, expected_z, eps)
	p = rot.mul_vec3(world.forward.neg().mul_scalar(T(5)))
	assert approx(p.x, T(0), eps) && approx(p.y, T(0), eps) && approx(p.z, -expected_z, eps)
}

fn view_look_at_quat[T](rh bool, eye math.Vec3T[T], center math.Vec3T[T], up math.Vec3T[T]) math.QuatT[T] {
	return if rh { rh_look_at_quat(eye, center, up) } else { lh_look_at_quat(eye, center, up) }
}

fn view_look_to_quat[T](rh bool, dir math.Vec3T[T], up math.Vec3T[T]) math.QuatT[T] {
	return if rh { rh_look_to_quat(dir, up) } else { lh_look_to_quat(dir, up) }
}

// check_view_rotation_quat is the body of tests/camera.rs:1100
// `test_look_at_quat` and :1125 `test_look_to_quat`.
fn check_view_rotation_quat[T](world AxisConfig[T], q math.QuatT[T]) {
	eps := T(1e-6)
	expected_z := handedness_sign(world) * T(5)
	mut p := q.mul_vec3(world.right.mul_scalar(T(5)))
	assert approx(p.x, T(5), eps) && approx(p.y, T(0), eps) && approx(p.z, T(0), eps)
	p = q.mul_vec3(world.up.mul_scalar(T(5)))
	assert approx(p.x, T(0), eps) && approx(p.y, T(5), eps) && approx(p.z, T(0), eps)
	p = q.mul_vec3(world.forward.mul_scalar(T(5)))
	assert approx(p.x, T(0), eps) && approx(p.y, T(0), eps) && approx(p.z, expected_z, eps)
	p = q.mul_vec3(world.forward.neg().mul_scalar(T(5)))
	assert approx(p.x, T(0), eps) && approx(p.y, T(0), eps) && approx(p.z, -expected_z, eps)
}

// --- impl_view_tests (tests/camera.rs:1066) ----------------------------------------

// tests/camera.rs:1068
fn check_look_at_mat4[T]() {
	for c in view_cases[T]() {
		m := view_look_at_mat4(c.rh, math.Vec3T[T]{}, c.world.forward.mul_scalar(T(5)),
			c.world.up)
		check_view(c.world, m)
	}
}

fn test_look_at_mat4() {
	check_look_at_mat4[f32]()
	check_look_at_mat4[f64]()
}

// tests/camera.rs:1073
fn check_look_to_mat4[T]() {
	for c in view_cases[T]() {
		m := view_look_to_mat4(c.rh, math.Vec3T[T]{}, c.world.forward, c.world.up)
		check_view(c.world, m)
	}
}

fn test_look_to_mat4() {
	check_look_to_mat4[f32]()
	check_look_to_mat4[f64]()
}

// tests/camera.rs:1078
fn check_look_at_affine3[T]() {
	for c in view_cases[T]() {
		a := view_look_at_affine3(c.rh, math.Vec3T[T]{}, c.world.forward.mul_scalar(T(5)),
			c.world.up)
		check_view(c.world, math.mat4t_from_affine3[T](a))
	}
}

fn test_look_at_affine3() {
	check_look_at_affine3[f32]()
	check_look_at_affine3[f64]()
}

// tests/camera.rs:1084
fn check_look_to_affine3[T]() {
	for c in view_cases[T]() {
		a := view_look_to_affine3(c.rh, math.Vec3T[T]{}, c.world.forward, c.world.up)
		check_view(c.world, math.mat4t_from_affine3[T](a))
	}
}

fn test_look_to_affine3() {
	check_look_to_affine3[f32]()
	check_look_to_affine3[f64]()
}

// tests/camera.rs:1090
fn check_look_at_mat3[T]() {
	for c in view_cases[T]() {
		rot := view_look_at_mat3(c.rh, math.Vec3T[T]{}, c.world.forward.mul_scalar(T(5)),
			c.world.up)
		check_view_rotation_mat3(c.world, rot)
	}
}

fn test_look_at_mat3() {
	check_look_at_mat3[f32]()
	check_look_at_mat3[f64]()
}

// tests/camera.rs:1095
fn check_look_to_mat3[T]() {
	for c in view_cases[T]() {
		rot := view_look_to_mat3(c.rh, c.world.forward, c.world.up)
		check_view_rotation_mat3(c.world, rot)
	}
}

fn test_look_to_mat3() {
	check_look_to_mat3[f32]()
	check_look_to_mat3[f64]()
}

// tests/camera.rs:1100
fn check_look_at_quat[T]() {
	for c in view_cases[T]() {
		q := view_look_at_quat(c.rh, math.Vec3T[T]{}, c.world.forward.mul_scalar(T(5)),
			c.world.up)
		check_view_rotation_quat(c.world, q)
	}
}

fn test_look_at_quat() {
	check_look_at_quat[f32]()
	check_look_at_quat[f64]()
}

// tests/camera.rs:1125
fn check_look_to_quat[T]() {
	for c in view_cases[T]() {
		q := view_look_to_quat(c.rh, c.world.forward, c.world.up)
		check_view_rotation_quat(c.world, q)
	}
}

fn test_look_to_quat() {
	check_look_to_quat[f32]()
	check_look_to_quat[f64]()
}

// --- proj_rh / proj_lh (tests/camera.rs:231, :260) ---------------------------------

// tests/camera.rs:235 (rh) and :306 (lh)
fn check_transform_opengl_perspective[T]() {
	for rh in [true, false] {
		p := opengl_perspective[T](rh, deg(T(90)), T(2), T(5), T(15))
		z := if rh { T(-15) } else { T(15) }
		projected := p.mul_vec4(v3(T(5), T(5), z).extend(T(1)))
		assert projected.abs_diff_eq(vec4(T(2.5), T(5), T(15), T(15)), T(1.0e-6))
	}
}

fn test_transform_opengl_perspective() {
	check_transform_opengl_perspective[f32]()
	check_transform_opengl_perspective[f64]()
}

// tests/camera.rs:243 (rh) and :314 (lh)
fn check_transform_vulkan_perspective[T]() {
	for rh in [true, false] {
		p := vulkan_perspective[T](rh, deg(T(90)), T(2), T(5), T(15))
		z := if rh { T(-15) } else { T(15) }
		projected := p.mul_vec4(v3(T(5), T(5), z).extend(T(1)))
		assert projected.abs_diff_eq(vec4(T(2.5), T(-5), T(15), T(15)), T(1.0e-6))
	}
}

fn test_transform_vulkan_perspective() {
	check_transform_vulkan_perspective[f32]()
	check_transform_vulkan_perspective[f64]()
}

// tests/camera.rs:251 (rh) and :322 (lh)
fn check_transform_directx_perspective[T]() {
	for rh in [true, false] {
		p := directx_perspective[T](rh, deg(T(90)), T(2), T(5), T(15))
		z := if rh { T(-15) } else { T(15) }
		projected := p.mul_vec4(v3(T(5), T(5), z).extend(T(1)))
		assert projected.abs_diff_eq(vec4(T(2.5), T(5), T(15), T(15)), T(1.0e-6))
	}
}

fn test_transform_directx_perspective() {
	check_transform_directx_perspective[f32]()
	check_transform_directx_perspective[f64]()
}

// tests/camera.rs:264
fn check_perspective_opengl[T]() {
	eps := glam_eps[T]()
	p := lh_opengl_perspective(deg(T(90)), T(2), T(5), T(15))
	assert p.x_axis.abs_diff_eq(vec4(T(0.5), T(0), T(0), T(0)), eps)
	assert p.y_axis.abs_diff_eq(vec4(T(0), T(1), T(0), T(0)), eps)
	assert p.z_axis.abs_diff_eq(vec4(T(0), T(0), T(2), T(1)), eps)
	assert p.w_axis.abs_diff_eq(vec4(T(0), T(0), T(-15), T(0)), eps)
}

fn test_perspective_opengl() {
	check_perspective_opengl[f32]()
	check_perspective_opengl[f64]()
}

// tests/camera.rs:277
fn check_orthographic_opengl[T]() {
	eps := glam_eps[T]()
	p := lh_opengl_orthographic(T(-10), T(10), T(-5), T(5), T(-10), T(10))
	assert p.z_axis.abs_diff_eq(vec4(T(0), T(0), T(0.1), T(0)), eps)
	assert p.w_axis.abs_diff_eq(vec4(T(0), T(0), T(0), T(1)), eps)
	// Mirrored bounds are allowed.
	_ := lh_opengl_orthographic(T(1), T(-1), T(1), T(-1), T(1), T(2))
}

fn test_orthographic_opengl() {
	check_orthographic_opengl[f32]()
	check_orthographic_opengl[f64]()
}

// tests/camera.rs:290
fn check_frustum_opengl[T]() {
	eps := glam_eps[T]()
	fov := deg(T(90))
	f := tan_of(T(0.5) * fov)
	height := T(5) * f
	width := height * T(2)
	p := lh_opengl_frustum(-width, width, -height, height, T(5), T(15))
	assert p.x_axis.abs_diff_eq(vec4(T(0.5), T(0), T(0), T(0)), eps)
	assert p.y_axis.abs_diff_eq(vec4(T(0), T(1), T(0), T(0)), eps)
	assert p.z_axis.abs_diff_eq(vec4(T(0), T(0), T(2), T(1)), eps)
	assert p.w_axis.abs_diff_eq(vec4(T(0), T(0), T(-15), T(0)), eps)
}

fn test_frustum_opengl() {
	check_frustum_opengl[f32]()
	check_frustum_opengl[f64]()
}

// --- impl_pipeline_tests (tests/camera.rs:1152) ------------------------------------

fn pipeline_view[T](c Case[T]) math.Mat4T[T] {
	return view_look_at_mat4(c.rh, math.Vec3T[T]{}, c.world.forward.mul_scalar(T(5)), c.world.up)
}

// pipeline_proj is glam's `proj::<api>::<kind>` for the case's handedness.
fn pipeline_proj[T](rh bool, api string, kind string) math.Mat4T[T] {
	fov := deg(T(90))
	w := tan_of(T(0.5) * fov) // frustum: height = width = 1 * tan(fov / 2)
	return match '${api}.${kind}' {
		'opengl.perspective' {
			if rh {
				rh_opengl_perspective(fov, T(1), T(1), T(10))
			} else {
				lh_opengl_perspective(fov, T(1), T(1), T(10))
			}
		}
		'vulkan.perspective' {
			if rh {
				rh_vulkan_perspective(fov, T(1), T(1), T(10))
			} else {
				lh_vulkan_perspective(fov, T(1), T(1), T(10))
			}
		}
		'directx.perspective' {
			if rh {
				rh_directx_perspective(fov, T(1), T(1), T(10))
			} else {
				lh_directx_perspective(fov, T(1), T(1), T(10))
			}
		}
		'opengl.orthographic' {
			if rh {
				rh_opengl_orthographic(T(-5), T(5), T(-5), T(5), T(1), T(10))
			} else {
				lh_opengl_orthographic(T(-5), T(5), T(-5), T(5), T(1), T(10))
			}
		}
		'vulkan.orthographic' {
			if rh {
				rh_vulkan_orthographic(T(-5), T(5), T(-5), T(5), T(1), T(10))
			} else {
				lh_vulkan_orthographic(T(-5), T(5), T(-5), T(5), T(1), T(10))
			}
		}
		'directx.orthographic' {
			if rh {
				rh_directx_orthographic(T(-5), T(5), T(-5), T(5), T(1), T(10))
			} else {
				lh_directx_orthographic(T(-5), T(5), T(-5), T(5), T(1), T(10))
			}
		}
		'opengl.frustum' {
			if rh {
				rh_opengl_frustum(-w, w, -w, w, T(1), T(10))
			} else {
				lh_opengl_frustum(-w, w, -w, w, T(1), T(10))
			}
		}
		'vulkan.frustum' {
			if rh {
				rh_vulkan_frustum(-w, w, -w, w, T(1), T(10))
			} else {
				lh_vulkan_frustum(-w, w, -w, w, T(1), T(10))
			}
		}
		'directx.frustum' {
			if rh {
				rh_directx_frustum(-w, w, -w, w, T(1), T(10))
			} else {
				lh_directx_frustum(-w, w, -w, w, T(1), T(10))
			}
		}
		'vulkan.perspective_infinite' {
			if rh {
				rh_vulkan_perspective_infinite(fov, T(1), T(1))
			} else {
				lh_vulkan_perspective_infinite(fov, T(1), T(1))
			}
		}
		'directx.perspective_infinite' {
			if rh {
				rh_directx_perspective_infinite(fov, T(1), T(1))
			} else {
				lh_directx_perspective_infinite(fov, T(1), T(1))
			}
		}
		'vulkan.perspective_infinite_reverse' {
			if rh {
				rh_vulkan_perspective_infinite_reverse(fov, T(1), T(1))
			} else {
				lh_vulkan_perspective_infinite_reverse(fov, T(1), T(1))
			}
		}
		'directx.perspective_infinite_reverse' {
			if rh {
				rh_directx_perspective_infinite_reverse(fov, T(1), T(1))
			} else {
				lh_directx_perspective_infinite_reverse(fov, T(1), T(1))
			}
		}
		else {
			panic('unknown projection ${api}.${kind}')
		}
	}
}

fn ndc_of[T](api string) NdcConfig[T] {
	return match api {
		'opengl' { ndc_opengl[T]() }
		'vulkan' { ndc_vulkan[T]() }
		else { ndc_directx[T]() }
	}
}

// check_pipeline runs one glam pipeline test over every pipeline module.
// `depth` is which depth check the test makes: `near_far`, `near` (infinite)
// or `reverse` (infinite reverse).
fn check_pipeline[T](api string, kind string, depth string) {
	for c in pipeline_cases[T]() {
		v := pipeline_view(c)
		p := pipeline_proj[T](c.rh, api, kind)
		ndc := ndc_of[T](api)
		check_view(c.world, v)
		check_proj_direction(c.world, ndc, v, p)
		match depth {
			'near_far' { check_proj_near_far(c.world, ndc, v, p) }
			'near' { check_proj_near(c.world, ndc, v, p) }
			else { check_proj_reverse_near(c.world, ndc, v, p) }
		}
	}
}

fn check_all_pipeline(api string, kind string, depth string) {
	check_pipeline[f32](api, kind, depth)
	check_pipeline[f64](api, kind, depth)
}

// tests/camera.rs:1155
fn test_opengl_pipeline() {
	check_all_pipeline('opengl', 'perspective', 'near_far')
}

// tests/camera.rs:1163
fn test_vulkan_pipeline() {
	check_all_pipeline('vulkan', 'perspective', 'near_far')
}

// tests/camera.rs:1171
fn test_directx_pipeline() {
	check_all_pipeline('directx', 'perspective', 'near_far')
}

// tests/camera.rs:1180
fn test_opengl_orthographic_pipeline() {
	check_all_pipeline('opengl', 'orthographic', 'near_far')
}

// tests/camera.rs:1192
fn test_vulkan_orthographic_pipeline() {
	check_all_pipeline('vulkan', 'orthographic', 'near_far')
}

// tests/camera.rs:1204
fn test_directx_orthographic_pipeline() {
	check_all_pipeline('directx', 'orthographic', 'near_far')
}

// tests/camera.rs:1217
fn test_opengl_frustum_pipeline() {
	check_all_pipeline('opengl', 'frustum', 'near_far')
}

// tests/camera.rs:1229
fn test_vulkan_frustum_pipeline() {
	check_all_pipeline('vulkan', 'frustum', 'near_far')
}

// tests/camera.rs:1241
fn test_directx_frustum_pipeline() {
	check_all_pipeline('directx', 'frustum', 'near_far')
}

// tests/camera.rs:1254
fn test_vulkan_infinite_pipeline() {
	check_all_pipeline('vulkan', 'perspective_infinite', 'near')
}

// tests/camera.rs:1262
fn test_directx_infinite_pipeline() {
	check_all_pipeline('directx', 'perspective_infinite', 'near')
}

// tests/camera.rs:1271
fn test_vulkan_infinite_reverse_pipeline() {
	check_all_pipeline('vulkan', 'perspective_infinite_reverse', 'reverse')
}

// tests/camera.rs:1279
fn test_directx_infinite_reverse_pipeline() {
	check_all_pipeline('directx', 'perspective_infinite_reverse', 'reverse')
}

// --- deprecated: the `Mat3T` / `Mat4T` constructors agree (tests/camera.rs:370) ----

// tests/camera.rs:375
fn check_quat_look_at[T]() {
	eps := glam_eps[T]()
	eye := v3(T(0), T(0), T(-5))
	center := math.Vec3T[T]{}
	up := v3(T(1), T(0), T(0))
	point := v3(T(1), T(0), T(0))
	y := v3(T(0), T(1), T(0))

	mut lh := lh_look_at_quat(eye, center, up)
	mut rh := rh_look_at_quat(eye, center, up)
	assert math.quatt_look_at_lh[T](eye, center, up).abs_diff_eq(lh, eps)
	assert math.quatt_look_at_rh[T](eye, center, up).abs_diff_eq(rh, eps)
	assert lh.mul_vec3(point).abs_diff_eq(y, eps)
	assert rh.mul_vec3(point).abs_diff_eq(y, eps)

	dir := (center - eye).normalize()
	lh = lh_look_to_quat(dir, up)
	rh = rh_look_to_quat(dir, up)
	assert math.quatt_look_to_lh[T](dir, up).abs_diff_eq(lh, eps)
	assert math.quatt_look_to_rh[T](dir, up).abs_diff_eq(rh, eps)
	assert lh.mul_vec3(point).abs_diff_eq(y, eps)
	assert rh.mul_vec3(point).abs_diff_eq(y, eps)
}

fn test_quat_look_at() {
	check_quat_look_at[f32]()
	check_quat_look_at[f64]()
}

// tests/camera.rs:496
fn check_affine3_look_at[T]() {
	eps := glam_eps[T]()
	eye := v3(T(0), T(0), T(-5))
	center := math.Vec3T[T]{}
	up := v3(T(1), T(0), T(0))
	point := v3(T(1), T(0), T(0))

	mut lh := lh_look_at_affine3(eye, center, up)
	mut rh := rh_look_at_affine3(eye, center, up)
	assert math.affine3t_look_at_lh[T](eye, center, up).abs_diff_eq(lh, eps)
	assert math.affine3t_look_at_rh[T](eye, center, up).abs_diff_eq(rh, eps)
	assert lh.transform_point3(point).abs_diff_eq(v3(T(0), T(1), T(5)), eps)
	assert rh.transform_point3(point).abs_diff_eq(v3(T(0), T(1), T(-5)), eps)

	dir := (center - eye).normalize()
	lh = lh_look_to_affine3(eye, dir, up)
	rh = rh_look_to_affine3(eye, dir, up)
	assert math.affine3t_look_to_lh[T](eye, dir, up).abs_diff_eq(lh, eps)
	assert math.affine3t_look_to_rh[T](eye, dir, up).abs_diff_eq(rh, eps)
	assert lh.transform_point3(point).abs_diff_eq(v3(T(0), T(1), T(5)), eps)
	assert rh.transform_point3(point).abs_diff_eq(v3(T(0), T(1), T(-5)), eps)
}

fn test_affine3_look_at() {
	check_affine3_look_at[f32]()
	check_affine3_look_at[f64]()
}

// tests/camera.rs:436
fn check_mat3_look_at[T]() {
	eps := glam_eps[T]()
	eye := v3(T(0), T(0), T(-5))
	center := math.Vec3T[T]{}
	up := v3(T(1), T(0), T(0))
	point := v3(T(1), T(0), T(0))
	y := v3(T(0), T(1), T(0))

	mut lh := lh_look_at_mat3(eye, center, up)
	mut rh := rh_look_at_mat3(eye, center, up)
	assert math.mat3t_look_at_lh[T](eye, center, up).abs_diff_eq(lh, eps)
	assert math.mat3t_look_at_rh[T](eye, center, up).abs_diff_eq(rh, eps)
	assert lh.mul_vec3(point).abs_diff_eq(y, eps)
	assert rh.mul_vec3(point).abs_diff_eq(y, eps)

	dir := (center - eye).normalize()
	lh = lh_look_to_mat3(dir, up)
	rh = rh_look_to_mat3(dir, up)
	assert math.mat3t_look_to_lh[T](dir, up).abs_diff_eq(lh, eps)
	assert math.mat3t_look_to_rh[T](dir, up).abs_diff_eq(rh, eps)
	assert lh.mul_vec3(point).abs_diff_eq(y, eps)
	assert rh.mul_vec3(point).abs_diff_eq(y, eps)
}

fn test_mat3_look_at() {
	check_mat3_look_at[f32]()
	check_mat3_look_at[f64]()
}

// tests/camera.rs:560
fn check_mat4_look_at[T]() {
	eps := glam_eps[T]()
	eye := v3(T(0), T(0), T(-5))
	center := math.Vec3T[T]{}
	up := v3(T(1), T(0), T(0))
	point := v3(T(1), T(0), T(0))

	mut lh := lh_look_at_mat4(eye, center, up)
	mut rh := rh_look_at_mat4(eye, center, up)
	assert math.mat4t_look_at_lh[T](eye, center, up).abs_diff_eq(lh, eps)
	assert math.mat4t_look_at_rh[T](eye, center, up).abs_diff_eq(rh, eps)
	assert lh.transform_point3(point).abs_diff_eq(v3(T(0), T(1), T(5)), eps)
	assert rh.transform_point3(point).abs_diff_eq(v3(T(0), T(1), T(-5)), eps)

	dir := (center - eye).normalize()
	lh = lh_look_to_mat4(eye, dir, up)
	rh = rh_look_to_mat4(eye, dir, up)
	assert math.mat4t_look_to_lh[T](eye, dir, up).abs_diff_eq(lh, eps)
	assert math.mat4t_look_to_rh[T](eye, dir, up).abs_diff_eq(rh, eps)
	assert lh.transform_point3(point).abs_diff_eq(v3(T(0), T(1), T(5)), eps)
	assert rh.transform_point3(point).abs_diff_eq(v3(T(0), T(1), T(-5)), eps)
}

fn test_mat4_look_at() {
	check_mat4_look_at[f32]()
	check_mat4_look_at[f64]()
}

// frustum_bounds is the frustum that matches a 90° perspective with aspect 2
// and near 5 (tests/camera.rs:681-687).
fn frustum_bounds[T]() (T, T) {
	f := tan_of(T(0.5) * deg(T(90)))
	height := T(5) * f
	return height * T(2), height
}

// tests/camera.rs:680
fn check_mat4_frustum_gl_rh[T]() {
	eps := glam_eps[T]()
	width, height := frustum_bounds[T]()
	deprecated_frustum := math.mat4t_frustum_rh_gl[T](-width, width, -height, height, T(5),
		T(15))
	deprecated_perspective := math.mat4t_perspective_rh_gl[T](deg(T(90)), T(2), T(5), T(15))
	frustum := rh_opengl_frustum(-width, width, -height, height, T(5), T(15))
	perspective := rh_opengl_perspective(deg(T(90)), T(2), T(5), T(15))
	assert deprecated_frustum.abs_diff_eq(frustum, eps)
	assert deprecated_perspective.abs_diff_eq(perspective, eps)
	assert frustum.abs_diff_eq(perspective, eps)
}

fn test_mat4_frustum_gl_rh() {
	check_mat4_frustum_gl_rh[f32]()
	check_mat4_frustum_gl_rh[f64]()
}

// tests/camera.rs:713
fn check_mat4_frustum_lh[T]() {
	eps := glam_eps[T]()
	width, height := frustum_bounds[T]()
	deprecated_frustum := math.mat4t_frustum_lh[T](-width, width, -height, height, T(5), T(15))
	deprecated_perspective := math.mat4t_perspective_lh[T](deg(T(90)), T(2), T(5), T(15))
	frustum := lh_directx_frustum(-width, width, -height, height, T(5), T(15))
	perspective := lh_directx_perspective(deg(T(90)), T(2), T(5), T(15))
	assert deprecated_frustum.abs_diff_eq(frustum, eps)
	assert deprecated_perspective.abs_diff_eq(perspective, eps)
	assert frustum.abs_diff_eq(perspective, eps)
}

fn test_mat4_frustum_lh() {
	check_mat4_frustum_lh[f32]()
	check_mat4_frustum_lh[f64]()
}

// tests/camera.rs:755
fn check_mat4_frustum_rh[T]() {
	eps := glam_eps[T]()
	width, height := frustum_bounds[T]()
	deprecated_frustum := math.mat4t_frustum_rh[T](-width, width, -height, height, T(5), T(15))
	deprecated_perspective := math.mat4t_perspective_rh[T](deg(T(90)), T(2), T(5), T(15))
	frustum := rh_directx_frustum(-width, width, -height, height, T(5), T(15))
	perspective := rh_directx_perspective(deg(T(90)), T(2), T(5), T(15))
	assert deprecated_frustum.abs_diff_eq(frustum, eps)
	assert deprecated_perspective.abs_diff_eq(perspective, eps)
	assert frustum.abs_diff_eq(perspective, eps)
}

fn test_mat4_frustum_rh() {
	check_mat4_frustum_rh[f32]()
	check_mat4_frustum_rh[f64]()
}

// tests/camera.rs:797
fn check_mat4_perspective_gl_rh[T]() {
	eps := glam_eps[T]()
	deprecated_projection := math.mat4t_perspective_rh_gl[T](deg(T(90)), T(2), T(5), T(15))
	projection := rh_opengl_perspective(deg(T(90)), T(2), T(5), T(15))
	assert deprecated_projection.abs_diff_eq(projection, eps)
	mut projected := projection.mul_vec4(v3(T(5), T(5), T(-15)).extend(T(1)))
	assert vec4(T(2.5), T(5), T(15), T(15)).abs_diff_eq(projected, eps)
	projected = projection.mul_vec4(v3(T(5), T(5), T(-5)).extend(T(1)))
	assert vec4(T(2.5), T(5), T(-5), T(5)).abs_diff_eq(projected, eps)
}

fn test_mat4_perspective_gl_rh() {
	check_mat4_perspective_gl_rh[f32]()
	check_mat4_perspective_gl_rh[f64]()
}

// tests/camera.rs:813
fn check_mat4_perspective_lh[T]() {
	deprecated_projection := math.mat4t_perspective_lh[T](deg(T(90)), T(2), T(5), T(15))
	projection := lh_directx_perspective(deg(T(90)), T(2), T(5), T(15))
	assert deprecated_projection.abs_diff_eq(projection, glam_eps[T]())
	mut projected := projection.mul_vec4(v3(T(5), T(5), T(15)).extend(T(1)))
	assert vec4(T(2.5), T(5), T(15), T(15)).abs_diff_eq(projected, T(1e-6))
	projected = projection.mul_vec4(v3(T(5), T(5), T(5)).extend(T(1)))
	assert vec4(T(2.5), T(5), T(0), T(5)).abs_diff_eq(projected, T(1e-6))
	// Negative aspect ratio is allowed.
	_ := lh_directx_perspective(deg(T(90)), T(-2), T(1), T(2))
}

fn test_mat4_perspective_lh() {
	check_mat4_perspective_lh[f32]()
	check_mat4_perspective_lh[f64]()
}

// tests/camera.rs:851
fn check_mat4_perspective_infinite_lh[T]() {
	deprecated_projection := math.mat4t_perspective_infinite_lh[T](deg(T(90)), T(2), T(5))
	projection := lh_directx_perspective_infinite(deg(T(90)), T(2), T(5))
	assert deprecated_projection.abs_diff_eq(projection, glam_eps[T]())
	mut projected := projection.mul_vec4(v3(T(5), T(5), T(15)).extend(T(1)))
	assert vec4(T(2.5), T(5), T(10), T(15)).abs_diff_eq(projected, T(1e-6))
	projected = projection.mul_vec4(v3(T(5), T(5), T(5)).extend(T(1)))
	assert vec4(T(2.5), T(5), T(0), T(5)).abs_diff_eq(projected, T(1e-6))
}

fn test_mat4_perspective_infinite_lh() {
	check_mat4_perspective_infinite_lh[f32]()
	check_mat4_perspective_infinite_lh[f64]()
}

// tests/camera.rs:880
fn check_mat4_perspective_infinite_reverse_lh[T]() {
	deprecated_projection := math.mat4t_perspective_infinite_reverse_lh[T](deg(T(90)), T(2),
		T(5))
	projection := lh_directx_perspective_infinite_reverse(deg(T(90)), T(2), T(5))
	assert deprecated_projection.abs_diff_eq(projection, glam_eps[T]())
	mut projected := projection.mul_vec4(v3(T(5), T(5), T(15)).extend(T(1)))
	assert vec4(T(2.5), T(5), T(5), T(15)).abs_diff_eq(projected, T(1e-6))
	projected = projection.mul_vec4(v3(T(5), T(5), T(5)).extend(T(1)))
	assert vec4(T(2.5), T(5), T(5), T(5)).abs_diff_eq(projected, T(1e-6))
}

fn test_mat4_perspective_infinite_reverse_lh() {
	check_mat4_perspective_infinite_reverse_lh[f32]()
	check_mat4_perspective_infinite_reverse_lh[f64]()
}

// tests/camera.rs:917
fn check_mat4_perspective_rh[T]() {
	deprecated_projection := math.mat4t_perspective_rh[T](deg(T(90)), T(2), T(5), T(15))
	projection := rh_directx_perspective(deg(T(90)), T(2), T(5), T(15))
	assert deprecated_projection.abs_diff_eq(projection, glam_eps[T]())
	mut projected := projection.mul_vec4(v3(T(5), T(5), T(15)).extend(T(1)))
	assert vec4(T(2.5), T(5), T(-30), T(-15)).abs_diff_eq(projected, T(1e-6))
	projected = projection.mul_vec4(v3(T(5), T(5), T(5)).extend(T(1)))
	assert vec4(T(2.5), T(5), T(-15), T(-5)).abs_diff_eq(projected, T(1e-6))
}

fn test_mat4_perspective_rh() {
	check_mat4_perspective_rh[f32]()
	check_mat4_perspective_rh[f64]()
}

// tests/camera.rs:953
fn check_mat4_perspective_infinite_rh[T]() {
	eps := glam_eps[T]()
	deprecated_projection := math.mat4t_perspective_infinite_rh[T](deg(T(90)), T(2), T(5))
	projection := rh_directx_perspective_infinite(deg(T(90)), T(2), T(5))
	assert deprecated_projection.abs_diff_eq(projection, eps)
	mut projected := projection.mul_vec4(v3(T(5), T(5), T(15)).extend(T(1)))
	assert vec4(T(2.5), T(5), T(-20), T(-15)).abs_diff_eq(projected, eps)
	projected = projection.mul_vec4(v3(T(5), T(5), T(5)).extend(T(1)))
	assert vec4(T(2.5), T(5), T(-10), T(-5)).abs_diff_eq(projected, eps)
}

fn test_mat4_perspective_infinite_rh() {
	check_mat4_perspective_infinite_rh[f32]()
	check_mat4_perspective_infinite_rh[f64]()
}

// tests/camera.rs:982
fn check_mat4_perspective_infinite_reverse_rh[T]() {
	eps := glam_eps[T]()
	deprecated_projection := math.mat4t_perspective_infinite_reverse_rh[T](deg(T(90)), T(2),
		T(5))
	projection := rh_directx_perspective_infinite_reverse(deg(T(90)), T(2), T(5))
	assert deprecated_projection.abs_diff_eq(projection, eps)
	mut projected := projection.mul_vec4(v3(T(5), T(5), T(15)).extend(T(1)))
	assert vec4(T(2.5), T(5), T(5), T(-15)).abs_diff_eq(projected, eps)
	projected = projection.mul_vec4(v3(T(5), T(5), T(5)).extend(T(1)))
	assert vec4(T(2.5), T(5), T(5), T(-5)).abs_diff_eq(projected, eps)
}

fn test_mat4_perspective_infinite_reverse_rh() {
	check_mat4_perspective_infinite_reverse_rh[f32]()
	check_mat4_perspective_infinite_reverse_rh[f64]()
}

// tests/camera.rs:1019
fn check_mat4_orthographic_gl_rh[T]() {
	eps := glam_eps[T]()
	deprecated_projection := math.mat4t_orthographic_rh_gl[T](T(-10), T(10), T(-5), T(5), T(1),
		T(11))
	projection := rh_opengl_orthographic(T(-10), T(10), T(-5), T(5), T(1), T(11))
	assert deprecated_projection.abs_diff_eq(projection, eps)
	projected := projection.mul_vec4(vec4(T(5), T(5), T(-5), T(1)))
	assert projected.abs_diff_eq(vec4(T(0.5), T(1), T(-0.2), T(1)), eps)
}

fn test_mat4_orthographic_gl_rh() {
	check_mat4_orthographic_gl_rh[f32]()
	check_mat4_orthographic_gl_rh[f64]()
}

// tests/camera.rs:1031
fn check_mat4_orthographic_rh[T]() {
	eps := glam_eps[T]()
	deprecated_projection := math.mat4t_orthographic_rh[T](T(-10), T(10), T(-5), T(5), T(-10),
		T(10))
	projection := rh_directx_orthographic(T(-10), T(10), T(-5), T(5), T(-10), T(10))
	assert deprecated_projection.abs_diff_eq(projection, eps)
	mut projected := projection.mul_vec4(vec4(T(5), T(5), T(-5), T(1)))
	assert projected.abs_diff_eq(vec4(T(0.5), T(1), T(0.75), T(1)), eps)
	projected = projection.mul_vec4(vec4(T(5), T(5), T(5), T(1)))
	assert projected.abs_diff_eq(vec4(T(0.5), T(1), T(0.25), T(1)), eps)
}

fn test_mat4_orthographic_rh() {
	check_mat4_orthographic_rh[f32]()
	check_mat4_orthographic_rh[f64]()
}

// tests/camera.rs:1047
fn check_mat4_orthographic_lh[T]() {
	eps := glam_eps[T]()
	deprecated_projection := math.mat4t_orthographic_lh[T](T(-10), T(10), T(-5), T(5), T(-10),
		T(10))
	projection := lh_directx_orthographic(T(-10), T(10), T(-5), T(5), T(-10), T(10))
	assert deprecated_projection.abs_diff_eq(projection, eps)
	mut projected := projection.mul_vec4(vec4(T(5), T(5), T(-5), T(1)))
	assert projected.abs_diff_eq(vec4(T(0.5), T(1), T(0.25), T(1)), eps)
	projected = projection.mul_vec4(vec4(T(5), T(5), T(5), T(1)))
	assert projected.abs_diff_eq(vec4(T(0.5), T(1), T(0.75), T(1)), eps)
}

fn test_mat4_orthographic_lh() {
	check_mat4_orthographic_lh[f32]()
	check_mat4_orthographic_lh[f64]()
}

// The element type follows the arguments: f32 gives Mat4T[f32], f64 DMat4,
// and the DMat4 wrappers in `volery.pkg.math` agree with the generic forms.
fn test_element_type_follows_arguments() {
	p32 := rh_directx_perspective(f32(1), 1.5, 0.1, 100)
	p64 := rh_directx_perspective(1.0, 1.5, 0.1, 100)
	assert typeof(p32).name == 'volery.pkg.math.Mat4T[f32]'
	assert typeof(p64).name == 'volery.pkg.math.Mat4T[f64]'
	assert p32.as_dmat4().abs_diff_eq(p64, 1e-6)
}

// --- mod affine3a (tests/camera.rs:1293): the SIMD-layout Affine3A views ---------

fn approx3(a math.Vec3, b math.Vec3) bool {
	return a.abs_diff_eq(b, f32(1.1920929e-07))
}

// tests/camera.rs:1298
fn test_rh_look_at_affine3a() {
	a := rh_look_at_affine3a(math.vec3(0, 0, -5), math.vec3_zero, math.vec3(1, 0, 0))
	assert approx3(a.transform_point3(math.vec3(1, 0, 0)), math.vec3(0, 1, -5))
}

// tests/camera.rs:1308
fn test_rh_look_to_affine3a() {
	a := rh_look_to_affine3a(math.vec3(0, 0, -5), math.vec3(0, 0, 1), math.vec3(1, 0, 0))
	assert approx3(a.transform_point3(math.vec3(1, 0, 0)), math.vec3(0, 1, -5))
}

// tests/camera.rs:1318
fn test_lh_look_at_affine3a() {
	a := lh_look_at_affine3a(math.vec3(0, 0, -5), math.vec3_zero, math.vec3(1, 0, 0))
	assert approx3(a.transform_point3(math.vec3(1, 0, 0)), math.vec3(0, 1, 5))
}

// tests/camera.rs:1328
fn test_lh_look_to_affine3a() {
	a := lh_look_to_affine3a(math.vec3(0, 0, -5), math.vec3(0, 0, 1), math.vec3(1, 0, 0))
	assert approx3(a.transform_point3(math.vec3(1, 0, 0)), math.vec3(0, 1, 5))
}

// Added beyond glam: the Affine3A views are the Affine3 ones in the SIMD layout.
fn test_look_affine3a_matches_affine3() {
	eye := math.vec3(1, 2, -5)
	center := math.vec3(0, 0.5, 0)
	up := math.vec3(0, 1, 0)
	dir := (center - eye).normalize()
	assert rh_look_at_affine3a(eye, center, up).to_affine3() == rh_look_at_affine3[f32](eye,
		center, up)
	assert lh_look_at_affine3a(eye, center, up).to_affine3() == lh_look_at_affine3[f32](eye,
		center, up)
	assert rh_look_to_affine3a(eye, dir, up).to_affine3() == rh_look_to_affine3[f32](eye, dir,
		up)
	assert lh_look_to_affine3a(eye, dir, up).to_affine3() == lh_look_to_affine3[f32](eye, dir,
		up)
}

// --- mod mat3a (tests/camera.rs:1339): the SIMD-layout Mat3A view rotations ------

fn approx3a(a math.Vec3A, b math.Vec3A) bool {
	return a.abs_diff_eq(b, f32(1.1920929e-07))
}

// tests/camera.rs:1344
fn test_rh_look_at_mat3a() {
	rot := rh_look_at_mat3a(math.vec3(0, 0, -5), math.vec3_zero, math.vec3(1, 0, 0))
	assert approx3a(rot.mul_vec3a(math.vec3a_x), math.vec3a(0, 1, 0))
}

// tests/camera.rs:1353
fn test_rh_look_to_mat3a() {
	rot := rh_look_to_mat3a(math.vec3(0, 0, 1), math.vec3(1, 0, 0))
	assert approx3a(rot.mul_vec3a(math.vec3a_x), math.vec3a(0, 1, 0))
}

// tests/camera.rs:1361
fn test_lh_look_at_mat3a() {
	rot := lh_look_at_mat3a(math.vec3(0, 0, -5), math.vec3_zero, math.vec3(1, 0, 0))
	assert approx3a(rot.mul_vec3a(math.vec3a_x), math.vec3a(0, 1, 0))
}

// tests/camera.rs:1370
fn test_lh_look_to_mat3a() {
	rot := lh_look_to_mat3a(math.vec3(0, 0, 1), math.vec3(1, 0, 0))
	assert approx3a(rot.mul_vec3a(math.vec3a_x), math.vec3a(0, 1, 0))
}

// tests/camera.rs:1384 (mod mat3a::deprecated)
fn test_mat3a_look_at() {
	eye := math.vec3(0, 0, -5)
	center := math.vec3_zero
	up := math.vec3(1, 0, 0)
	eps := f32(1.1920929e-07)
	mut deprecated_lh := math.mat3a_look_at_lh(eye, center, up)
	mut deprecated_rh := math.mat3a_look_at_rh(eye, center, up)
	mut lh := lh_look_at_mat3a(eye, center, up)
	mut rh := rh_look_at_mat3a(eye, center, up)
	assert deprecated_lh.abs_diff_eq(lh, eps)
	assert deprecated_rh.abs_diff_eq(rh, eps)
	assert approx3a(lh.mul_vec3a(math.vec3a_x), math.vec3a(0, 1, 0))
	assert approx3a(rh.mul_vec3a(math.vec3a_x), math.vec3a(0, 1, 0))

	dir := (center - eye).normalize()
	deprecated_lh = math.mat3a_look_to_lh(dir, up)
	deprecated_rh = math.mat3a_look_to_rh(dir, up)
	lh = lh_look_to_mat3a(dir, up)
	rh = rh_look_to_mat3a(dir, up)
	assert deprecated_lh.abs_diff_eq(lh, eps)
	assert deprecated_rh.abs_diff_eq(rh, eps)
	assert approx3a(lh.mul_vec3a(math.vec3a_x), math.vec3a(0, 1, 0))
	assert approx3a(rh.mul_vec3a(math.vec3a_x), math.vec3a(0, 1, 0))
	// Mat3A matches the generic Mat3 result
	assert rh == rh_look_to_mat3[f32](dir, up).to_mat3a()
}
