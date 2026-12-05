// Port of bevy_dev_tools/src/debug_overlay.wesl (Bevy 0.20.1) with the
// fullscreen vertex stage: the render debug overlay draws one of the view's
// renderer buffers over the finished image.
//
// One mode def per program (DEBUG_DEPTH, DEBUG_NORMAL, DEBUG_MOTION_VECTORS,
// DEBUG_DEFERRED, DEBUG_DEFERRED_BASE_COLOR, DEBUG_DEFERRED_EMISSIVE,
// DEBUG_DEFERRED_METALLIC_ROUGHNESS) and the buffers the view has
// (DEPTH_PREPASS, NORMAL_PREPASS, MOTION_VECTOR_PREPASS, DEFERRED_PREPASS);
// a mode whose buffer is missing draws magenta, as Bevy's does. Volery's
// prepass is single-sampled, so Bevy's MULTISAMPLED path is not needed, and
// it has no depth pyramid (no GPU occlusion culling, D14), so
// DEBUG_DEPTH_PYRAMID is not ported.
//
// Bindings: the finished image in view 0, the mode's buffer in view 1 (the
// G-buffer as an unsigned integer texture), one nearest sampler 0 (Bevy's
// `SamplerDescriptor::default()`), `DebugBufferConfig` in uniform block 0.
// Bevy reads its buffers through the mesh view bind group; the overlay here
// binds only the one it shows.

@vs debug_overlay_vs
import core_pipeline::fullscreen_vertex_shader::fullscreen_vertex_shader;
void main() { fullscreen_vertex_shader(); }
@end

@fs debug_overlay_fs
import core_pipeline::fullscreen_vertex_shader::FullscreenVertexOutput;
import pbr::deferred::types::{unpack_24bit_normal, unpack_unorm4x8_};
import pbr::render::rgb9e5::rgb9e5_to_vec3_;
import render::utils::octahedral_decode;

// See `render_debug.RenderDebugOverlay`. sokol uniform blocks hold float and
// int members, so Bevy's `u32` is an `int`.
layout(binding = 0) uniform DebugBufferConfig {
    float opacity;
    int mip_level;
} config;

@sampler_type debug_sampler nonfiltering
layout(binding = 0) uniform sampler debug_sampler;
layout(binding = 0) uniform texture2D background_texture;
@image_sample_type deferred_prepass_texture uint
@image_sample_type depth_prepass_texture unfilterable_float
@if(DEFERRED_PREPASS && (DEBUG_NORMAL && !NORMAL_PREPASS || DEBUG_DEFERRED || DEBUG_DEFERRED_BASE_COLOR || DEBUG_DEFERRED_EMISSIVE || DEBUG_DEFERRED_METALLIC_ROUGHNESS)) {
layout(binding = 1) uniform utexture2D deferred_prepass_texture;
}
@if(DEBUG_DEPTH && DEPTH_PREPASS) {
layout(binding = 1) uniform texture2D depth_prepass_texture;
}
@if(DEBUG_NORMAL && NORMAL_PREPASS) {
layout(binding = 1) uniform texture2D normal_prepass_texture;
}
@if(DEBUG_MOTION_VECTORS && MOTION_VECTOR_PREPASS) {
layout(binding = 1) uniform texture2D motion_vector_prepass_texture;
}

layout(location = 0) out vec4 frag_color;

void main() {
    vec2 size = vec2(textureSize(sampler2D(background_texture, debug_sampler), 0));
    ivec2 frag_coord = ivec2(fullscreen.uv * size);
    vec4 background = texelFetch(sampler2D(background_texture, debug_sampler), frag_coord, 0);
    vec4 output_color = vec4(0.0);

@if(DEBUG_DEPTH) {
    @if(DEPTH_PREPASS) {
        float depth = texelFetch(sampler2D(depth_prepass_texture, debug_sampler), frag_coord, 0).r;
        output_color = vec4(vec3(depth), 1.0);
    } @else {
        output_color = vec4(1.0, 0.0, 1.0, 1.0);
    }
}

@if(DEBUG_NORMAL) {
    @if(NORMAL_PREPASS) {
        // Bevy's normal prepass stores n * 0.5 + 0.5; Volery's stores the
        // signed normal (rgba16_float), so it is mapped here.
        vec4 normal_sample = texelFetch(sampler2D(normal_prepass_texture, debug_sampler), frag_coord, 0);
        output_color = vec4(normal_sample.xyz * 0.5 + 0.5, 1.0);
    } @else {
        @if(DEFERRED_PREPASS) {
            uvec4 deferred = texelFetch(usampler2D(deferred_prepass_texture, debug_sampler), frag_coord, 0);
            vec3 normal = octahedral_decode(unpack_24bit_normal(deferred.a));
            output_color = vec4(normal * 0.5 + 0.5, 1.0);
        } @else {
            output_color = vec4(1.0, 0.0, 1.0, 1.0);
        }
    }
}

@if(DEBUG_MOTION_VECTORS) {
    @if(MOTION_VECTOR_PREPASS) {
        vec2 motion_vector = texelFetch(sampler2D(motion_vector_prepass_texture, debug_sampler), frag_coord, 0).rg;
        // These motion vectors are stored in a format where 1.0 represents full-screen movement.
        // We use a power curve to amplify small movements while keeping them centered.
        vec2 mapped_motion = sign(motion_vector) * pow(abs(motion_vector), vec2(0.2)) * 0.5 + 0.5;
        output_color = vec4(mapped_motion, 0.5, 1.0);
    } @else {
        output_color = vec4(1.0, 0.0, 1.0, 1.0);
    }
}

@if(DEBUG_DEFERRED) {
    @if(DEFERRED_PREPASS) {
        uvec4 deferred = texelFetch(usampler2D(deferred_prepass_texture, debug_sampler), frag_coord, 0);
        output_color = vec4(vec3(float(deferred.x) / 255.0, float(deferred.y) / 255.0, float(deferred.z) / 255.0), 1.0);
    } @else {
        output_color = vec4(1.0, 0.0, 1.0, 1.0);
    }
}

@if(DEBUG_DEFERRED_BASE_COLOR) {
    @if(DEFERRED_PREPASS) {
        uvec4 deferred = texelFetch(usampler2D(deferred_prepass_texture, debug_sampler), frag_coord, 0);
        vec4 base_rough = unpack_unorm4x8_(deferred.x);
        output_color = vec4(pow(base_rough.rgb, vec3(2.2)), 1.0);
    } @else {
        output_color = vec4(1.0, 0.0, 1.0, 1.0);
    }
}

@if(DEBUG_DEFERRED_EMISSIVE) {
    @if(DEFERRED_PREPASS) {
        uvec4 deferred = texelFetch(usampler2D(deferred_prepass_texture, debug_sampler), frag_coord, 0);
        vec3 emissive = rgb9e5_to_vec3_(deferred.y);
        output_color = vec4(emissive, 1.0);
    } @else {
        output_color = vec4(1.0, 0.0, 1.0, 1.0);
    }
}

@if(DEBUG_DEFERRED_METALLIC_ROUGHNESS) {
    @if(DEFERRED_PREPASS) {
        uvec4 deferred = texelFetch(usampler2D(deferred_prepass_texture, debug_sampler), frag_coord, 0);
        vec4 base_rough = unpack_unorm4x8_(deferred.x);
        vec4 props = unpack_unorm4x8_(deferred.z);
        // R: Reflectance, G: Metallic, B: Occlusion, A: Perceptual Roughness
        output_color = vec4(props.r, props.g, props.b, base_rough.a);
    } @else {
        output_color = vec4(1.0, 0.0, 1.0, 1.0);
    }
}

    float alpha = output_color.a * config.opacity;
    frag_color = vec4(mix(background.rgb, output_color.rgb, alpha), 1.0);
}
@end

@program debug_overlay debug_overlay_vs debug_overlay_fs
