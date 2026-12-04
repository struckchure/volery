// Port of bevy_post_process/src/gaussian_blur.wesl (Bevy 0.20.1): a library
// containing a 1D Gaussian blur kernel. This is used by depth of field, but
// you can also use it in custom postprocessing passes.

// Performs a single direction of the separable Gaussian blur kernel.
//
// * `color_texture` is the texture to blur.
//
// * `color_texture_sampler` is a sampler to sample the texture. It must have
//   linear filtering for both minification and magnification.
//
// * `frag_coord` is the screen-space pixel coordinate of the fragment (i.e. the
//   `position` input to the fragment).
//
// * `coc` is the diameter (not the radius) of the circle of confusion for this
//   fragment.
//
// * `frag_offset` is the vector, in screen-space units, from one sample to the
//   next. For a horizontal blur this will be `vec2(1.0, 0.0)`; for a vertical
//   blur this will be `vec2(0.0, 1.0)`.
//
// Returns the resulting color of the fragment.
vec4 gaussian_blur(texture2D color_texture, sampler color_texture_sampler, vec4 frag_coord, float coc, vec2 frag_offset) {
    // Usually σ (the standard deviation) is half the radius, and the radius is
    // half the CoC. So we multiply by 0.25.
    float sigma = coc * 0.25;

    // 1.5σ is a good, somewhat aggressive default for support—the number of
    // texels on each side of the center that we process.
    int support = int(ceil(sigma * 1.5));
    vec2 dims = vec2(textureSize(sampler2D(color_texture, color_texture_sampler), 0));
    vec2 uv = frag_coord.xy / dims;
    vec2 offset = frag_offset / dims;

    // The probability density function of the Gaussian blur is (up to constant factors) `exp(-1 / 2σ² *
    // x²). We precalculate the constant factor here to avoid having to
    // calculate it in the inner loop.
    float exp_factor = -1.0 / (2.0 * sigma * sigma);

    // Accumulate samples on both sides of the current texel. Go two at a time,
    // taking advantage of bilinear filtering.
    vec3 sum = textureLod(sampler2D(color_texture, color_texture_sampler), uv, 0.0).rgb;
    float weight_sum = 1.0;
    for (int i = 1; i <= support; i += 2) {
        // This is a well-known trick to reduce the number of needed texture
        // samples by a factor of two. We seek to accumulate two adjacent
        // samples c₀ and c₁ with weights w₀ and w₁ respectively, with a single
        // texture sample at a carefully chosen location. Observe that:
        //
        //     k ⋅ lerp(c₀, c₁, t) = w₀⋅c₀ + w₁⋅c₁
        //
        //                              w₁
        //     if k = w₀ + w₁ and t = ───────
        //                            w₀ + w₁
        //
        // Therefore, if we sample at a distance of t = w₁ / (w₀ + w₁) texels in
        // between the two texel centers and scale by k = w₀ + w₁ afterward, we
        // effectively evaluate w₀⋅c₀ + w₁⋅c₁ with a single texture lookup.
        float w0 = exp(exp_factor * float(i) * float(i));
        float w1 = exp(exp_factor * float(i + 1) * float(i + 1));
        vec2 uv_offset = offset * (float(i) + w1 / (w0 + w1));
        float weight = w0 + w1;

        sum += (
            textureLod(sampler2D(color_texture, color_texture_sampler), uv + uv_offset, 0.0).rgb +
            textureLod(sampler2D(color_texture, color_texture_sampler), uv - uv_offset, 0.0).rgb
        ) * weight;
        weight_sum += weight * 2.0;
    }

    return vec4(sum / weight_sum, 1.0);
}
