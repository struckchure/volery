// Port of the parts of bevy_pbr/src/render/utils.wesl (Bevy 0.20.1) that
// Volery's shaders use.

// interleaved_gradient_noise is Jorge Jimenez's interleaved gradient noise,
// offset per frame (Bevy's): a cheap per-pixel jitter in [0, 1).
float interleaved_gradient_noise(vec2 pixel_coordinates, uint frame) {
    vec2 xy = pixel_coordinates + 5.588238 * float(frame % 64u);
    return fract(52.9829189 * fract(0.06711056 * xy.x + 0.00583715 * xy.y));
}
