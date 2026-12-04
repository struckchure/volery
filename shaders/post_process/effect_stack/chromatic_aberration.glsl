// Port of bevy_post_process/src/effect_stack/chromatic_aberration.wesl (Bevy
// 0.20.1): the chromatic aberration postprocessing effect, which turns the
// edges of objects into multicoloured streaks. It also declares the effect
// stack's source texture and common sampler, which the other effects share.
//
// Bindings (post_process::effect_stack, group 0 of its fullscreen program):
// source view 0, common sampler 0, LUT view 1, settings uniform block 0.
// sokol uniform blocks hold float and int members, so Bevy's `u32` fields
// are `int` here.

// See `post_process.ChromaticAberration` for these fields.
layout(binding = 0) uniform ChromaticAberrationSettings {
    float intensity;
    int max_samples;
    int unused_a;
    int unused_b;
} chromatic_aberration_settings;

// The source framebuffer texture.
layout(binding = 0) uniform texture2D source_texture;
// The sampler used for the source framebuffer texture and the LUT.
layout(binding = 0) uniform sampler common_sampler;
// The 1D lookup table for chromatic aberration.
layout(binding = 1) uniform texture2D chromatic_aberration_lut_texture;

// Radial chromatic aberration implemented using the *Inside* technique:
// <https://github.com/playdeadgames/publications/blob/master/INSIDE/rendering_inside_gdc2016.pdf>
vec3 chromatic_aberration(vec2 start_pos) {
    vec2 end_pos = mix(start_pos, vec2(0.5), chromatic_aberration_settings.intensity);

    // Determine the number of samples. We aim for one sample per texel, unless
    // that's higher than the developer-specified maximum number of samples, in
    // which case we choose the maximum number of samples.
    float texel_length = length((end_pos - start_pos)
        * vec2(textureSize(sampler2D(source_texture, common_sampler), 0)));
    int sample_count = min(int(ceil(texel_length)), chromatic_aberration_settings.max_samples);

    vec3 color;
    if (sample_count > 1) {
        // The LUT texture is in clamp-to-edge mode, so we start at 0.5 texels
        // from the sides so that we have a nice gradient over the entire LUT
        // range.
        float lut_u_offset = 0.5
            / float(textureSize(sampler2D(chromatic_aberration_lut_texture, common_sampler), 0).x);

        vec3 sample_sum = vec3(0.0);
        vec3 modulate_sum = vec3(0.0);

        // Start accumulating samples.
        for (int sample_index = 0; sample_index < sample_count; sample_index += 1) {
            float t = (float(sample_index) + 0.5) / float(sample_count);

            // Sample the framebuffer.
            vec2 sample_uv = mix(start_pos, end_pos, t);
            vec3 s = textureLod(sampler2D(source_texture, common_sampler), sample_uv, 0.0).rgb;

            // Sample the LUT.
            float lut_u = mix(lut_u_offset, 1.0 - lut_u_offset, t);
            vec3 modulate = textureLod(sampler2D(chromatic_aberration_lut_texture, common_sampler),
                vec2(lut_u, 0.5), 0.0).rgb;

            // Modulate the sample by the LUT value.
            sample_sum += s * modulate;
            modulate_sum += modulate;
        }

        color = sample_sum / modulate_sum;
    } else {
        // If there's only one sample, don't do anything. If we don't do this,
        // then this shader will apply whatever tint is in the center of the LUT
        // texture to such pixels, which is wrong.
        color = textureLod(sampler2D(source_texture, common_sampler), start_pos, 0.0).rgb;
    }

    return color;
}
