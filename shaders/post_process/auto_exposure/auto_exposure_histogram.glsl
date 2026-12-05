// Auto exposure without compute (Volery, D15: GLES3, WebGL2, macOS GL 4.1),
// the same math as `auto_exposure.glsl` (Bevy's auto_exposure.wesl) in two
// raster programs (this file and
// auto_exposure_average.glsl):
// * auto_exposure_histogram draws one point per sampled pixel. The vertex
//   stage reads the colour and the metering mask with texelFetch (vertex
//   texture fetch is in GLES3), places the point on its luminance bin of a
//   64x1 R32F target and passes the mask weight; additive blending sums the
//   weights, as Bevy's atomicAdd does.
// * auto_exposure_average is one fragment of a 1x1 R32F target: Bevy's
//   COMPUTE_AVERAGE over the 64 bins, reading last frame's exposure from a
//   1x1 texture and writing this frame's (the textures ping-pong).
// Bindings: settings in uniform block 0, the globals in block 1, the
// curve's extents in block 2, the sampling stride in block 3; colour, mask,
// histogram, compensation curve and previous exposure in views 0-4 with
// sampler 0.

@vs auto_exposure_histogram_vs
const vec3 RGB_TO_LUM = vec3(0.2125, 0.7154, 0.0721);

layout(binding = 0) uniform AutoExposure {
    float min_log_lum;
    float inv_log_lum_range;
    float log_lum_range;
    float low_percent;
    float high_percent;
    float speed_up;
    float speed_down;
    float exponential_transition_distance;
} settings;

// stride: one point per stride x stride pixels (1 samples every pixel).
layout(binding = 3) uniform HistogramSampling {
    float stride;
    float width;
    float height;
    float pad;
} sampling;

@image_sample_type tex_color unfilterable_float
@image_sample_type tex_mask unfilterable_float
@sampler_type point_sampler nonfiltering
layout(binding = 0) uniform texture2D tex_color;
layout(binding = 1) uniform texture2D tex_mask;
layout(binding = 0) uniform sampler point_sampler;

layout(location = 0) out float weight;

// Bevy's color_to_bin.
float color_to_bin(vec3 hdr) {
    float lum = dot(hdr, RGB_TO_LUM);
    if (lum < exp2(settings.min_log_lum)) {
        return 0.0;
    }
    float log_lum = clamp((log2(lum) - settings.min_log_lum) * settings.inv_log_lum_range, 0.0, 1.0);
    return floor(log_lum * 62.0 + 1.0);
}

void main() {
    int stride = int(sampling.stride);
    int columns = (int(sampling.width) + stride - 1) / stride;
    int index = gl_VertexIndex;
    ivec2 pos = ivec2((index % columns) * stride, (index / columns) * stride);
    vec3 col = texelFetch(sampler2D(tex_color, point_sampler), pos, 0).rgb;
    // Bevy's metering_weight: the mask scaled to 0..16, truncated.
    vec2 uv = vec2(pos) / vec2(sampling.width, sampling.height);
    ivec2 mpos = ivec2(uv * vec2(textureSize(sampler2D(tex_mask, point_sampler), 0)));
    float mask = texelFetch(sampler2D(tex_mask, point_sampler), mpos, 0).r;
    // Each point stands for stride x stride pixels.
    weight = floor(mask * 16.0) * float(stride * stride);
    float bin = color_to_bin(col);
    gl_Position = vec4((bin + 0.5) / 64.0 * 2.0 - 1.0, 0.0, 0.0, 1.0);
    gl_PointSize = 1.0;
}
@end

@fs auto_exposure_histogram_fs
layout(location = 0) in float weight;
layout(location = 0) out vec4 frag_color;

void main() {
    frag_color = vec4(weight, 0.0, 0.0, 0.0);
}
@end

@program auto_exposure_histogram auto_exposure_histogram_vs auto_exposure_histogram_fs
