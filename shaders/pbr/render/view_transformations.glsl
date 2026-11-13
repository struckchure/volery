// Port of bevy_pbr/src/render/view_transformations.wesl (Bevy 0.20.1).
// Coordinate systems as in Bevy: world +y up; view -z forward; NDC
// (-1, -1) bottom left, z 1 at the near plane (reverse-Z); uv (0, 0) top
// left.

import pbr::render::mesh_view_bindings::view;

// TO WORLD

vec3 position_view_to_world(vec3 view_pos) {
    vec4 world_pos = view.world_from_view * vec4(view_pos, 1.0);
    return world_pos.xyz;
}

vec3 position_clip_to_world(vec4 clip_pos) {
    vec4 world_pos = view.world_from_clip * clip_pos;
    return world_pos.xyz;
}

vec3 position_ndc_to_world(vec3 ndc_pos) {
    vec4 world_pos = view.world_from_clip * vec4(ndc_pos, 1.0);
    return world_pos.xyz / world_pos.w;
}

vec3 direction_view_to_world(vec3 view_dir) {
    vec4 world_dir = view.world_from_view * vec4(view_dir, 0.0);
    return world_dir.xyz;
}

vec3 direction_clip_to_world(vec4 clip_dir) {
    vec4 world_dir = view.world_from_clip * clip_dir;
    return world_dir.xyz;
}

// TO VIEW

vec3 position_world_to_view(vec3 world_pos) {
    vec4 view_pos = view.view_from_world * vec4(world_pos, 1.0);
    return view_pos.xyz;
}

vec3 position_clip_to_view(vec4 clip_pos) {
    vec4 view_pos = view.view_from_clip * clip_pos;
    return view_pos.xyz;
}

vec3 position_ndc_to_view(vec3 ndc_pos) {
    vec4 view_pos = view.view_from_clip * vec4(ndc_pos, 1.0);
    return view_pos.xyz / view_pos.w;
}

vec3 direction_world_to_view(vec3 world_dir) {
    vec4 view_dir = view.view_from_world * vec4(world_dir, 0.0);
    return view_dir.xyz;
}

vec3 direction_clip_to_view(vec4 clip_dir) {
    vec4 view_dir = view.view_from_clip * clip_dir;
    return view_dir.xyz;
}

// TO PREV. VIEW (Phase 11, motion vectors)

// TO CLIP

vec4 position_world_to_clip(vec3 world_pos) {
    vec4 clip_pos = view.clip_from_world * vec4(world_pos, 1.0);
    return clip_pos;
}

vec4 position_view_to_clip(vec3 view_pos) {
    vec4 clip_pos = view.clip_from_view * vec4(view_pos, 1.0);
    return clip_pos;
}

vec4 direction_world_to_clip(vec3 world_dir) {
    vec4 clip_dir = view.clip_from_world * vec4(world_dir, 0.0);
    return clip_dir;
}

vec4 direction_view_to_clip(vec3 view_dir) {
    vec4 clip_dir = view.clip_from_view * vec4(view_dir, 0.0);
    return clip_dir;
}

// TO NDC

vec3 position_world_to_ndc(vec3 world_pos) {
    vec4 ndc_pos = view.clip_from_world * vec4(world_pos, 1.0);
    return ndc_pos.xyz / ndc_pos.w;
}

vec3 position_view_to_ndc(vec3 view_pos) {
    vec4 ndc_pos = view.clip_from_view * vec4(view_pos, 1.0);
    return ndc_pos.xyz / ndc_pos.w;
}

// DEPTH

// Retrieve the perspective camera near clipping plane.
float perspective_camera_near() {
    return view.clip_from_view[3][2];
}

// Convert ndc depth to linear view z. Values in front of the camera are
// negative as -z is forward.
float depth_ndc_to_view_z(float ndc_depth) {
@if(VIEW_PROJECTION_PERSPECTIVE)
    return -perspective_camera_near() / ndc_depth;
@elif(VIEW_PROJECTION_ORTHOGRAPHIC)
    return -(view.clip_from_view[3][2] - ndc_depth) / view.clip_from_view[2][2];
@else {
    vec4 view_pos = view.view_from_clip * vec4(0.0, 0.0, ndc_depth, 1.0);
    return view_pos.z / view_pos.w;
}
}

// Convert linear view z to ndc depth.
float view_z_to_depth_ndc(float view_z) {
@if(VIEW_PROJECTION_PERSPECTIVE)
    return -perspective_camera_near() / view_z;
@elif(VIEW_PROJECTION_ORTHOGRAPHIC)
    return view.clip_from_view[3][2] + view_z * view.clip_from_view[2][2];
@else {
    vec4 ndc_pos = view.clip_from_view * vec4(0.0, 0.0, view_z, 1.0);
    return ndc_pos.z / ndc_pos.w;
}
}

// UV

// Convert ndc space xy coordinate [-1.0 .. 1.0] to uv [0.0 .. 1.0]
vec2 ndc_to_uv(vec2 ndc) {
    return ndc * vec2(0.5, -0.5) + vec2(0.5);
}

// Convert uv [0.0 .. 1.0] coordinate to ndc space xy [-1.0 .. 1.0]
vec2 uv_to_ndc(vec2 uv) {
    return uv * vec2(2.0, -2.0) + vec2(-1.0, 1.0);
}

// Position within the viewport of the current render target, (0, 0) to
// (1, 1).
vec2 frag_coord_to_uv(vec2 frag_coord) {
    return (frag_coord - view.viewport.xy) / view.viewport.zw;
}

vec3 frag_coord_to_ndc(vec4 frag_coord) {
    return vec3(uv_to_ndc(frag_coord_to_uv(frag_coord.xy)), frag_coord.z);
}

vec2 ndc_to_frag_coord(vec2 ndc) {
    return ndc_to_uv(ndc) * view.viewport.zw;
}
