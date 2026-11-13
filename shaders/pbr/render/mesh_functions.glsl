// Port of the Phase 5 part of bevy_pbr/src/render/mesh_functions.wesl
// (Bevy 0.20.1). Visibility-range dithering, metadata and meshlets come
// with Phase 7 and 11.

import pbr::render::{
    mesh_bindings::{get_mesh, mesh_instance_index},
    mesh_types::{MESH_FLAGS_SIGN_DETERMINANT_MODEL_3X3_BIT},
    view_transformations::position_world_to_clip,
};
import render::maths::{affine3_to_square, mat2x4_f32_to_mat3x3_unpack};

mat4 get_world_from_local(uint instance_index) {
    return affine3_to_square(get_mesh(instance_index).world_from_local);
}

mat4 get_previous_world_from_local(uint instance_index) {
    return affine3_to_square(get_mesh(instance_index).previous_world_from_local);
}

mat4 get_local_from_world(uint instance_index) {
    Mesh m = get_mesh(instance_index);
    // the model matrix is translation * rotation * scale
    // the inverse is then scale^-1 * rotation ^-1 * translation^-1
    // the 3x3 matrix only contains the information for the rotation and scale
    mat3 inverse_model_3x3 = transpose(mat2x4_f32_to_mat3x3_unpack(
        m.local_from_world_transpose_a,
        m.local_from_world_transpose_b));
    // construct scale^-1 * rotation^-1 from the 3x3
    mat4 inverse_model_4x4_no_trans = mat4(
        vec4(inverse_model_3x3[0], 0.0),
        vec4(inverse_model_3x3[1], 0.0),
        vec4(inverse_model_3x3[2], 0.0),
        vec4(0.0, 0.0, 0.0, 1.0));
    // we can invert the translation by negating it
    mat4 model = get_world_from_local(instance_index);
    mat4 inverse_model_4x4_only_trans = mat4(
        vec4(1.0, 0.0, 0.0, 0.0),
        vec4(0.0, 1.0, 0.0, 0.0),
        vec4(0.0, 0.0, 1.0, 0.0),
        vec4(-model[3].xyz, 1.0));
    return inverse_model_4x4_no_trans * inverse_model_4x4_only_trans;
}

vec4 mesh_position_local_to_world(mat4 world_from_local, vec4 vertex_position) {
    return world_from_local * vertex_position;
}

// NOTE: The intermediate world_position assignment is important
// for precision purposes when using the 'equals' depth comparison
// function.
vec4 mesh_position_local_to_clip(mat4 world_from_local, vec4 vertex_position) {
    vec4 world_position = mesh_position_local_to_world(world_from_local, vertex_position);
    return position_world_to_clip(world_position.xyz);
}

vec3 mesh_normal_local_to_world(vec3 vertex_normal, uint instance_index) {
    // NOTE: The mikktspace method of normal mapping requires that the world normal is
    // re-normalized in the vertex shader to match the way mikktspace bakes vertex tangents
    // and normal maps so that the exact inverse process is applied when shading. Blender, Unity,
    // Unreal Engine, Godot, and more all use the mikktspace method.
    // We only skip normalization for invalid normals so that they don't become NaN.
    // Do not change this code unless you really know what you are doing.
    // http://www.mikktspace.com/
    if (any(notEqual(vertex_normal, vec3(0.0)))) {
        Mesh m = get_mesh(instance_index);
        return normalize(
            mat2x4_f32_to_mat3x3_unpack(
                m.local_from_world_transpose_a,
                m.local_from_world_transpose_b) * vertex_normal);
    } else {
        return vertex_normal;
    }
}

// Calculates the sign of the determinant of the 3x3 model matrix based on a
// mesh flag
float sign_determinant_model_3x3m(uint mesh_flags) {
    // bool(u32) is false if 0u else true
    // f32(bool) is 1.0 if true else 0.0
    // * 2.0 - 1.0 remaps 0.0 or 1.0 to -1.0 or 1.0 respectively
    return float((mesh_flags & MESH_FLAGS_SIGN_DETERMINANT_MODEL_3X3_BIT) != 0u) * 2.0 - 1.0;
}

vec4 mesh_tangent_local_to_world(mat4 world_from_local, vec4 vertex_tangent, uint instance_index) {
    // NOTE: The mikktspace method of normal mapping requires that the world tangent is
    // re-normalized in the vertex shader to match the way mikktspace bakes vertex tangents
    // and normal maps so that the exact inverse process is applied when shading. Blender, Unity,
    // Unreal Engine, Godot, and more all use the mikktspace method.
    // We only skip normalization for invalid tangents so that they don't become NaN.
    // Do not change this code unless you really know what you are doing.
    // http://www.mikktspace.com/
    if (any(notEqual(vertex_tangent, vec4(0.0)))) {
        return vec4(
            normalize(
                mat3(
                    world_from_local[0].xyz,
                    world_from_local[1].xyz,
                    world_from_local[2].xyz) * vertex_tangent.xyz),
            // NOTE: Multiplying by the sign of the determinant of the 3x3 model matrix accounts for
            // situations such as negative scaling.
            vertex_tangent.w * sign_determinant_model_3x3m(get_mesh(instance_index).flags));
    } else {
        return vertex_tangent;
    }
}

uint get_tag(uint instance_index) {
    return get_mesh(instance_index).tag;
}
