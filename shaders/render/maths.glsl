// Port of bevy_render/src/maths.wesl (Bevy 0.20.1). WGSL `mat3x4<f32>`
// (3 columns of vec4) is GLSL `mat3x4`; `select(f, t, c)` is `c ? t : f`.

const float PI = 3.141592653589793;
const float PI_2 = 6.283185307179586;
const float HALF_PI = 1.57079632679;
const float FRAC_PI_3 = 1.0471975512;
const float E = 2.718281828459045;

mat3 affine2_to_square(mat3x2 affine) {
    return mat3(
        vec3(affine[0].xy, 0.0),
        vec3(affine[1].xy, 0.0),
        vec3(affine[2].xy, 1.0));
}

mat4 affine3_to_square(mat3x4 affine) {
    return transpose(mat4(
        affine[0],
        affine[1],
        affine[2],
        vec4(0.0, 0.0, 0.0, 1.0)));
}

mat3 mat2x4_f32_to_mat3x3_unpack(mat2x4 a, float b) {
    return mat3(
        a[0].xyz,
        vec3(a[0].w, a[1].xy),
        vec3(a[1].zw, b));
}

// Extracts the square portion of an affine matrix: i.e. discards the
// translation.
mat3 affine3_to_mat3x3(mat4x3 affine) {
    return mat3(affine[0].xyz, affine[1].xyz, affine[2].xyz);
}

// Returns the inverse of a 3x3 matrix.
mat3 inverse_mat3x3(mat3 matrix) {
    vec3 tmp0 = cross(matrix[1], matrix[2]);
    vec3 tmp1 = cross(matrix[2], matrix[0]);
    vec3 tmp2 = cross(matrix[0], matrix[1]);
    float inv_det = 1.0 / dot(matrix[2], tmp2);
    return transpose(mat3(tmp0 * inv_det, tmp1 * inv_det, tmp2 * inv_det));
}

// Returns the inverse of an affine matrix.
mat4x3 inverse_affine3(mat4x3 affine) {
    mat3 matrix3 = affine3_to_mat3x3(affine);
    mat3 inv_matrix3 = inverse_mat3x3(matrix3);
    return mat4x3(inv_matrix3[0], inv_matrix3[1], inv_matrix3[2], -(inv_matrix3 * affine[3]));
}

// Extracts the upper 3x3 portion of a 4x4 matrix.
mat3 mat4x4_to_mat3x3(mat4 m) {
    return mat3(m[0].xyz, m[1].xyz, m[2].xyz);
}

// Copy the sign bit from B onto A.
// Bevy's `copysign`; the trailing underscore keeps it apart from Metal's
// built-in `copysign`, which SPIRV-Cross does not rename.
float copysign_(float a, float b) {
    return uintBitsToFloat((floatBitsToUint(a) & 0x7FFFFFFFu) | (floatBitsToUint(b) & 0x80000000u));
}

// Constructs a right-handed orthonormal basis from a given unit Z vector.
mat3 orthonormalize(vec3 z_basis) {
    float sign_ = copysign_(1.0, z_basis.z);
    float a = -1.0 / (sign_ + z_basis.z);
    float b = z_basis.x * z_basis.y * a;
    vec3 x_basis = vec3(1.0 + sign_ * z_basis.x * z_basis.x * a, sign_ * b, -sign_ * z_basis.x);
    vec3 y_basis = vec3(b, sign_ + z_basis.y * z_basis.y * a, -z_basis.y);
    return mat3(x_basis, y_basis, z_basis);
}

// Rotates a direction by a rotation quaternion q.
vec3 quat_rotate(vec4 q, vec3 dir) {
    vec3 t = 2.0 * cross(q.xyz, dir);
    return dir + q.w * t + cross(q.xyz, t);
}

// Returns true if any part of a sphere is on the positive side of a plane.
bool sphere_intersects_plane_half_space(vec4 plane, vec4 sphere_center, float sphere_radius) {
    return dot(plane, sphere_center) + sphere_radius > 0.0;
}

// Distances along the ray to its intersections with a sphere centred at
// the origin, or vec2(-1.0).
vec2 ray_sphere_intersect(float r, float mu, float sphere_radius) {
    float discriminant = r * r * (mu * mu - 1.0) + sphere_radius * sphere_radius;
    if (discriminant < 0.0) {
        return vec2(-1.0);
    }
    float q = -r * mu;
    float sqrt_discriminant = sqrt(discriminant);
    return vec2(q - sqrt_discriminant, q + sqrt_discriminant);
}

// pow() but safe for NaNs/negatives
vec3 powsafe(vec3 color, float power) {
    return pow(abs(color), vec3(power)) * sign(color);
}

vec3 project_onto(vec3 lhs, vec3 rhs) {
    float other_len_sq_rcp = 1.0 / dot(rhs, rhs);
    return rhs * dot(lhs, rhs) * other_len_sq_rcp;
}

float fast_acos(float in_x) {
    float x = abs(in_x);
    float res = -0.156583 * x + HALF_PI;
    res *= sqrt(1.0 - x);
    return in_x >= 0.0 ? res : PI - res;
}

float fast_acos_4(float x) {
    float x1 = abs(x);
    float x2 = x1 * x1;
    float x3 = x2 * x1;
    float s;
    s = -0.2121144 * x1 + 1.5707288;
    s = 0.0742610 * x2 + s;
    s = -0.0187293 * x3 + s;
    s = sqrt(1.0 - x1) * s;
    return x >= 0.0 ? s : PI - s;
}

float fast_atan2(float y, float x) {
    float t0 = max(abs(x), abs(y));
    float t1 = min(abs(x), abs(y));
    float t3 = t1 / t0;
    float t4 = t3 * t3;
    t0 = 0.0872929;
    t0 = t0 * t4 - 0.301895;
    t0 = t0 * t4 + 1.0;
    t3 = t0 * t3;
    t3 = abs(y) > abs(x) ? (0.5 * PI) - t3 : t3;
    t3 = x < 0.0 ? PI - t3 : t3;
    t3 = y > 0.0 ? t3 : -t3;
    return t3;
}
