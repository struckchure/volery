// Port of bevy_pbr/src/prepass/prepass_utils.wesl (Bevy 0.20.1): a material's
// fragment stage reads the camera's prepass outputs at its own pixel. The
// mesh material draw binds them in views 3-5 when the shader declares them
// (`pbr::prepass_data`), with a nearest sampler at slot 0; without a
// requested prepass the fallback images are bound. Single-sampled only
// (Bevy's MULTISAMPLED variants read a sample index).
@image_sample_type prepass_depth_texture unfilterable_float
@image_sample_type prepass_normal_texture unfilterable_float
@image_sample_type prepass_motion_vector_texture unfilterable_float
@sampler_type prepass_sampler nonfiltering
layout(binding = 3) uniform texture2D prepass_depth_texture;
layout(binding = 4) uniform texture2D prepass_normal_texture;
layout(binding = 5) uniform texture2D prepass_motion_vector_texture;
layout(binding = 0) uniform sampler prepass_sampler;

// prepass_depth is the reverse-Z depth at this fragment (Bevy's).
float prepass_depth(vec4 frag_coord) {
    return texelFetch(sampler2D(prepass_depth_texture, prepass_sampler), ivec2(frag_coord.xy), 0).r;
}

// prepass_normal is the signed world normal at this fragment (Volery's
// normal prepass stores it signed in rgba16_float; Bevy decodes its
// rgb10a2 encoding to the same value).
vec3 prepass_normal(vec4 frag_coord) {
    return texelFetch(sampler2D(prepass_normal_texture, prepass_sampler), ivec2(frag_coord.xy), 0).xyz;
}

// prepass_motion_vector is this fragment's motion since the last frame, in
// UV units (Bevy's).
vec2 prepass_motion_vector(vec4 frag_coord) {
    return texelFetch(sampler2D(prepass_motion_vector_texture, prepass_sampler), ivec2(frag_coord.xy), 0).xy;
}
