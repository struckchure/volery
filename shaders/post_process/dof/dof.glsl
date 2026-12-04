// Port of bevy_post_process/src/dof/dof.wesl (Bevy 0.20.1) with the
// fullscreen vertex stage: depth of field postprocessing, with both Gaussian
// and bokeh kernels.
//
// Gaussian blur is performed as a separable convolution: first blurring in the
// X direction, and then in the Y direction. This is asymptotically more
// efficient than performing a 2D convolution.
//
// The Bokeh blur uses a similar, but more complex, separable convolution
// technique. The algorithm is described in Colin Barré-Brisebois, "Hexagonal
// Bokeh Blur Revisited" [1]. It's motivated by the observation that we can use
// separable convolutions not only to produce boxes but to produce
// parallelograms. Thus, by performing three separable convolutions in sequence,
// we can produce a hexagonal shape. The first and second convolutions are done
// simultaneously using multiple render targets to cut the total number of
// passes down to two.
//
// [1]: https://colinbarrebrisebois.com/2017/04/18/hexagonal-bokeh-blur-revisited-part-2-improved-2-pass-version/
//
// Bevy selects the pass by fragment entry point; a Volery module holds one
// program, so a def selects it: GAUSSIAN_HORIZONTAL, GAUSSIAN_VERTICAL,
// BOKEH_PASS_A or BOKEH_PASS_B (which also sets Bevy's DUAL_INPUT).
// MULTISAMPLED reads sample 0 of a multisampled depth texture, as Bevy's.
//
// Bindings: the view in uniform block 7 (mesh_view_bindings), the
// parameters in block 0; depth view 1, colour views 2 and 3; the bilinear
// colour sampler 0 and a nearest sampler 1 for the depth fetch.

@vs dof_vs
import core_pipeline::fullscreen_vertex_shader::fullscreen_vertex_shader;
void main() { fullscreen_vertex_shader(); }
@end

@fs dof_fs
import core_pipeline::fullscreen_vertex_shader::FullscreenVertexOutput;
import pbr::render::view_transformations::depth_ndc_to_view_z;
import post_process::gaussian_blur::gaussian_blur;

// Parameters that control the depth of field effect. See
// `post_process.DepthOfField` for what these parameters mean.
layout(binding = 0) uniform DepthOfFieldParams {
    // The distance in meters to the location in focus.
    float focal_distance;
    // The focal length, from the field of view and the sensor height.
    float focal_length;
    // The premultiplied factor that we scale the circle of confusion by:
    // `focal_length² / (sensor_height * aperture_f_stops)`.
    float coc_scale_factor;
    // The maximum diameter, in pixels, that we allow a circle of confusion to be.
    float max_circle_of_confusion_diameter;
    // The depth value that we clamp distant objects to.
    float max_depth;
    int pad_a;
    int pad_b;
    int pad_c;
} dof_params;

// The depth texture for the main view.
@image_sample_type depth_texture unfilterable_float
@sampler_type depth_sampler nonfiltering
@if(MULTISAMPLED) {
layout(binding = 1) uniform texture2DMS depth_texture;
} @else {
layout(binding = 1) uniform texture2D depth_texture;
}
layout(binding = 1) uniform sampler depth_sampler;

// The main color texture.
layout(binding = 2) uniform texture2D color_texture_a;

// The auxiliary color texture that we're sampling from. This is only used as
// part of the second bokeh pass.
@if(DUAL_INPUT)
layout(binding = 3) uniform texture2D color_texture_b;

// The sampler that's used to fetch texels from the source color buffer.
layout(binding = 0) uniform sampler color_texture_sampler;

layout(location = 0) out vec4 output_0;
@if(BOKEH_PASS_A)
layout(location = 1) out vec4 output_1;

// used to ensure `depth * (focus - f)` is always a positive number,
const float EPSILON = 1.19209290e-07;
// cos(-30°), used for the bokeh blur.
const float COS_NEG_FRAC_PI_6 = 0.8660254037844387;
// sin(-30°), used for the bokeh blur.
const float SIN_NEG_FRAC_PI_6 = -0.5;
// cos(-150°), used for the bokeh blur.
const float COS_NEG_FRAC_PI_5_6 = -0.8660254037844387;
// sin(-150°), used for the bokeh blur.
const float SIN_NEG_FRAC_PI_5_6 = -0.5;

// Calculates and returns the diameter (not the radius) of the [circle of
// confusion].
//
// [circle of confusion]: https://en.wikipedia.org/wiki/Circle_of_confusion
float calculate_circle_of_confusion(vec4 in_frag_coord) {
    // Unpack the depth of field parameters.
    float focus = dof_params.focal_distance;
    float f = dof_params.focal_length;
    float scale = dof_params.coc_scale_factor;
    float max_coc_diameter = dof_params.max_circle_of_confusion_diameter;

    // Sample the depth.
    ivec2 frag_coord = ivec2(floor(in_frag_coord.xy));
    float raw_depth;
@if(MULTISAMPLED) {
    raw_depth = texelFetch(sampler2DMS(depth_texture, depth_sampler), frag_coord, 0).r;
} @else {
    raw_depth = texelFetch(sampler2D(depth_texture, depth_sampler), frag_coord, 0).r;
}
    float depth = min(-depth_ndc_to_view_z(raw_depth), dof_params.max_depth);

    // Calculate the circle of confusion.
    //
    // This is just the formula from Wikipedia [1].
    //
    // [1]: https://en.wikipedia.org/wiki/Circle_of_confusion#Determining_a_circle_of_confusion_diameter_from_the_object_field
    float candidate_coc = scale * abs(depth - focus) / (depth * max(focus - f, EPSILON));

    vec2 framebuffer_size = vec2(textureSize(sampler2D(color_texture_a, color_texture_sampler), 0));
    return clamp(candidate_coc * framebuffer_size.y, 0.0, max_coc_diameter);
}

// Performs a box blur in a single direction, sampling `color_texture_a`.
//
// * `frag_coord` is the screen-space pixel coordinate of the fragment (i.e. the
//   `position` input to the fragment).
//
// * `coc` is the diameter (not the radius) of the circle of confusion for this
//   fragment.
//
// * `frag_offset` is the vector, in screen-space units, from one sample to the
//   next. This need not be horizontal or vertical.
vec4 box_blur_a(vec4 frag_coord, float coc, vec2 frag_offset) {
    int support = int(round(coc * 0.5));
    vec2 dims = vec2(textureSize(sampler2D(color_texture_a, color_texture_sampler), 0));
    vec2 uv = frag_coord.xy / dims;
    vec2 offset = frag_offset / dims;

    // Accumulate samples in a single direction.
    vec3 sum = vec3(0.0);
    for (int i = 0; i <= support; i += 1) {
        sum += textureLod(sampler2D(color_texture_a, color_texture_sampler),
            uv + offset * float(i), 0.0).rgb;
    }

    return vec4(sum / vec3(1.0 + float(support)), 1.0);
}

// Performs a box blur in a single direction, sampling `color_texture_b`.
@if(DUAL_INPUT)
vec4 box_blur_b(vec4 frag_coord, float coc, vec2 frag_offset) {
    int support = int(round(coc * 0.5));
    vec2 dims = vec2(textureSize(sampler2D(color_texture_b, color_texture_sampler), 0));
    vec2 uv = frag_coord.xy / dims;
    vec2 offset = frag_offset / dims;

    // Accumulate samples in a single direction.
    vec3 sum = vec3(0.0);
    for (int i = 0; i <= support; i += 1) {
        sum += textureLod(sampler2D(color_texture_b, color_texture_sampler),
            uv + offset * float(i), 0.0).rgb;
    }

    return vec4(sum / vec3(1.0 + float(support)), 1.0);
}

void main() {
    vec4 position = gl_FragCoord;
    float coc = calculate_circle_of_confusion(position);
@if(GAUSSIAN_HORIZONTAL) {
    // The horizontal component of the separable Gaussian blur.
    output_0 = gaussian_blur(color_texture_a, color_texture_sampler, position, coc, vec2(1.0, 0.0));
}
@if(GAUSSIAN_VERTICAL) {
    // The vertical component of the separable Gaussian blur.
    output_0 = gaussian_blur(color_texture_a, color_texture_sampler, position, coc, vec2(0.0, 1.0));
}
@if(BOKEH_PASS_A) {
    // The vertical and first diagonal components of the separable hexagonal
    // bokeh blur.
    //
    //         ╱
    //        ╱
    //       •
    //       │
    //       │
    vec4 vertical = box_blur_a(position, coc, vec2(0.0, 1.0));
    vec4 diagonal = box_blur_a(position, coc, vec2(COS_NEG_FRAC_PI_6, SIN_NEG_FRAC_PI_6));

    // Note that the diagonal part is pre-mixed with the vertical component.
    output_0 = vertical;
    output_1 = mix(vertical, diagonal, 0.5);
}
@if(BOKEH_PASS_B) {
    // The second diagonal components of the separable hexagonal bokeh blur.
    //
    //     ╲   ╱
    //      ╲ ╱
    //       •
    vec4 a = box_blur_a(position, coc, vec2(COS_NEG_FRAC_PI_6, SIN_NEG_FRAC_PI_6));
    vec4 b = box_blur_b(position, coc, vec2(COS_NEG_FRAC_PI_5_6, SIN_NEG_FRAC_PI_5_6));
    output_0 = mix(a, b, 0.5);
}
}
@end
@program dof dof_vs dof_fs
