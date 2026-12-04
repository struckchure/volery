// Port of bevy_post_process/src/motion_blur/motion_blur.wesl (Bevy 0.20.1)
// with the fullscreen vertex stage: per-object, per-pixel motion blur from
// the motion-vector prepass.
//
// Volery runs post-processing on the resolved, single-sampled scene colour,
// and its prepass is single-sampled, so the colour and the motion vectors
// are always sampled as in Bevy's non-MULTISAMPLED path. MULTISAMPLED reads
// sample 0 of the view's multisampled depth (Bevy shades each sample).
//
// Bindings: scene colour view 0, motion vectors view 1, depth view 2; the
// bilinear sampler 0 and a nearest sampler 1 for the depth fetch; the
// settings in uniform block 0 and the globals in block 1.

@vs motion_blur_vs
import core_pipeline::fullscreen_vertex_shader::fullscreen_vertex_shader;
void main() { fullscreen_vertex_shader(); }
@end

@fs motion_blur_fs
import core_pipeline::fullscreen_vertex_shader::FullscreenVertexOutput;
import pbr::render::utils::interleaved_gradient_noise;
import render::globals::Globals;

layout(binding = 0) uniform texture2D screen_texture;
layout(binding = 1) uniform texture2D motion_vectors;
@image_sample_type depth unfilterable_float
@sampler_type depth_sampler nonfiltering
@if(MULTISAMPLED) {
layout(binding = 2) uniform texture2DMS depth;
} @else {
layout(binding = 2) uniform texture2D depth;
}
layout(binding = 0) uniform sampler texture_sampler;
layout(binding = 1) uniform sampler depth_sampler;

// See `post_process.MotionBlur`. sokol uniform blocks hold float and int
// members, so Bevy's `u32` is an `int`.
layout(binding = 0) uniform MotionBlur {
    float shutter_angle;
    int samples;
} settings;

layout(location = 0) out vec4 frag_color;

float load_depth(ivec2 coords) {
@if(MULTISAMPLED) {
    return texelFetch(sampler2DMS(depth, depth_sampler), coords, 0).x;
} @else {
    return texelFetch(sampler2D(depth, depth_sampler), coords, 0).x;
}
}

void main() {
    vec2 uv = fullscreen.uv;
    vec2 texture_size = vec2(textureSize(sampler2D(screen_texture, texture_sampler), 0));
    ivec2 frag_coords = ivec2(uv * texture_size);

    vec4 base_color = texture(sampler2D(screen_texture, texture_sampler), uv);

    float shutter_angle = settings.shutter_angle;

    vec2 this_motion_vector = texture(sampler2D(motion_vectors, texture_sampler), uv).rg;

    float this_depth = load_depth(frag_coords);

    // The exposure vector is the distance that this fragment moved while the camera shutter was
    // open. This is the motion vector (total distance traveled) multiplied by the shutter angle (a
    // fraction). In film, the shutter angle is commonly 0.5 or "180 degrees" (out of 360 total).
    // This means that for a frame time of 20ms, the shutter is only open for 10ms.
    //
    // Using a shutter angle larger than 1.0 is non-physical, objects would need to move further
    // than they physically traveled during a frame, which is not possible. Note: we allow values
    // larger than 1.0 because it may be desired for artistic reasons.
    vec2 exposure_vector = shutter_angle * this_motion_vector;

    vec4 accumulator = vec4(0.0);
    float weight_total = 0.0;
    int n_samples = settings.samples;
    float noise = interleaved_gradient_noise(vec2(frag_coords), uint(globals.frame_count)); // 0 to 1

    for (int i = -n_samples; i < n_samples; i++) {
        // The current sample step vector, from in.uv
        vec2 step_vector = 0.5 * exposure_vector * (float(i) + noise) / float(n_samples);
        vec2 sample_uv = uv + step_vector;

        // If the sample is off screen, skip it.
        if (sample_uv.x < 0.0 || sample_uv.x > 1.0 || sample_uv.y < 0.0 || sample_uv.y > 1.0) {
            continue;
        }

        ivec2 sample_coords = ivec2(sample_uv * texture_size);

        vec4 sample_color = texture(sampler2D(screen_texture, texture_sampler), sample_uv);
        vec2 sample_motion = texture(sampler2D(motion_vectors, texture_sampler), sample_uv).rg;
        float sample_depth = load_depth(sample_coords);

        float weight = 1.0;
        bool is_sample_in_fg = !(sample_depth < this_depth && sample_depth > 0.0);
        // If the depth is 0.0, this fragment has no depth written to it and we assume it is in the
        // background. This ensures that things like skyboxes, which do not write to depth, are
        // correctly sampled in motion blur.
        if (sample_depth != 0.0 && is_sample_in_fg) {
            // The following weight calculation is used to eliminate ghosting artifacts that are
            // common in motion-vector-based motion blur implementations. While some resources
            // recommend using depth, I've found that sampling the velocity results in significantly
            // better results. Unlike a depth heuristic, this is not scale dependent.
            //
            // The most distracting artifacts occur when a stationary foreground object is
            // incorrectly sampled while blurring a moving background object, causing the stationary
            // object to blur when it should be sharp ("background bleeding"). This is most obvious
            // when the camera is tracking a fast moving object. The tracked object should be sharp,
            // and should not bleed into the motion blurred background.
            //
            // To attenuate these incorrect samples, we compare the motion of the fragment being
            // blurred to the UV being sampled, to answer the question "is it possible that this
            // sample was occluding the fragment?"
            //
            // Note to future maintainers: proceed with caution when making any changes here, and
            // ensure you check all occlusion/disocclusion scenarios and fullscreen camera rotation
            // blur for regressions.
            float frag_speed = length(step_vector);
            float sample_speed = length(sample_motion) / 2.0; // Halved because the sample is centered
            float cos_angle = dot(step_vector, sample_motion) / (frag_speed * sample_speed * 2.0);
            float motion_similarity = clamp(abs(cos_angle), 0.0, 1.0);
            if (sample_speed * motion_similarity < frag_speed) {
                // Project the sample's motion onto the frag's motion vector. If the sample did not
                // cover enough distance to reach the original frag, there is no way it could have
                // influenced this frag at all, and should be discarded.
                weight = 0.0;
            }
        }
        weight_total += weight;
        accumulator += weight * sample_color;
    }

    bool has_moved_less_than_a_pixel =
        dot(this_motion_vector * texture_size, this_motion_vector * texture_size) < 1.0;
    // In case no samples were accepted, fall back to base color.
    // We also fall back if motion is small, to not break antialiasing.
    if (weight_total <= 0.0 || has_moved_less_than_a_pixel) {
        accumulator = base_color;
        weight_total = 1.0;
    }
    frag_color = accumulator / weight_total;
}
@end
@program motion_blur motion_blur_vs motion_blur_fs
