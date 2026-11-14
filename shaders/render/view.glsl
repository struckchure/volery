// Port of bevy_render/src/view.wesl (Bevy 0.20.1) plus the `view` binding
// of bevy_pbr's mesh_view_bindings (group 0, binding 0 → uniform block
// slot0 vertex / slot7 fragment, Volery's slot map in shader/slots.v).
//
// sokol uniform blocks hold only float / int members and no structs, and a
// block with mixed types is limited to 16 members on GL, so the block is
// all floats (flattened to a vec4 array on GL): `ColorGrading`'s fields
// are inlined with a `color_grading_` prefix, and `frame_count` is a float
// holding the frame count modulo 2^24 (`globals.frame_count` has the exact
// u32). The byte layout is Bevy's `ViewUniform` (WGSL uniform layout,
// which is std140 here), including the padding that ends ColorGrading.

// sokol-shdc assigns each block to ONE stage. Select the name/slot, never
// duplicate the canonical field list or independently pack fragment view data.
@if(VOLERY_FRAGMENT) {
#define VOLERY_VIEW_BINDING 7
#define VOLERY_VIEW_BLOCK ViewFragment
} @else {
#define VOLERY_VIEW_BINDING 0
#define VOLERY_VIEW_BLOCK View
}
layout(binding = VOLERY_VIEW_BINDING) uniform VOLERY_VIEW_BLOCK {
    mat4 clip_from_world;
    mat4 unjittered_clip_from_world;
    mat4 world_from_clip;
    mat4 world_from_view;
    mat4 view_from_world;
    mat4 clip_from_view;
    mat4 view_from_clip;
    vec3 world_position;
    float exposure;
    // viewport(x_origin, y_origin, width, height)
    vec4 viewport;
    vec4 main_pass_viewport;
    // 6 world-space half spaces (normal: vec3, distance: f32) ordered left,
    // right, top, bottom, near, far, normals pointing inwards.
    vec4 frustum[6];
    vec3 lod_view_world_position;
    mat3 color_grading_balance;
    vec3 color_grading_saturation;
    vec3 color_grading_contrast;
    vec3 color_grading_gamma;
    vec3 color_grading_gain;
    vec3 color_grading_lift;
    vec2 color_grading_midtone_range;
    float color_grading_exposure;
    float color_grading_hue;
    float color_grading_post_saturation;
    float _color_grading_pad0;
    float _color_grading_pad1;
    float _color_grading_pad2;
    float mip_bias;
    float frame_count;
} view;
#undef VOLERY_VIEW_BINDING
#undef VOLERY_VIEW_BLOCK
