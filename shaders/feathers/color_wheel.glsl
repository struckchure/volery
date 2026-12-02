// This shader draws a hue ring and an inner whiteness/blackness triangle.
// Ported from Bevy 0.20 `bevy_feathers/src/assets/shaders/color_wheel.wesl`;
// a UI material (`ui_render/ui_vertex_output.glsl`) registered by Feathers'
// ColorWheelPlugin as `quads.UiMaterialPlugin` key `feathers::color_wheel`.
//
// Volery: Bevy's uniform `{ hue, scale }` (group 1) is the material values
// `params.x` (hue in degrees, [0, 360)) and `params.y` (scale, physical
// pixels / logical pixels).

@vs color_wheel_vs
import ui_render::ui_vertex_output::ui_material_vertex;

void main() {
    ui_material_vertex();
}
@end

@fs color_wheel_fs
import ui_render::ui_vertex_output::{UiVertexOutput, ui_vertex_output};
import render::color_operations::hwb_to_linear_rgb;
import render::maths::PI_2;

layout(location = 0) out vec4 frag_color;

// Constants must be the same as in `color_wheel.v`
const float RING_WIDTH = 12.0;
const float SPACING = 4.0;
const float MIN_HEIGHT = 100.0;
const float PADDING = 4.0;
const float MIN_DIAMETER = MIN_HEIGHT - 2.0 * PADDING;

// 2d cross product
float cross_2d(vec2 a, vec2 b) {
    return a.x * b.y - a.y * b.x;
}

// Line distance for triangle SDF, positive on left
float line_distance(vec2 p, vec2 a, vec2 b) {
    return cross_2d(b - a, p - a) / distance(a, b);
}

vec4 fragment(UiVertexOutput in_) {
    float hue = in_.params.x;
    float scale = in_.params.y;
    float min_side = max(min(in_.size.x, in_.size.y), MIN_DIAMETER * scale);
    vec2 diameters = min_side / in_.size;
    // UV space is from -0.5 to 0.5
    vec2 centered = (in_.uv - vec2(0.5)) / diameters;
    float radial = length(centered);
    float aa = fwidth(radial);

    float inner_radius = 0.5 - RING_WIDTH * scale / min_side;
    float ring_hue = fract(atan(centered.y, centered.x) / PI_2);
    float ring_alpha = smoothstep(inner_radius - aa, inner_radius, radial)
        - smoothstep(0.5 - aa, 0.5, radial);

    float triangle_radius = 0.5 - (RING_WIDTH + 2.0 * SPACING) * scale / min_side;
    float triangle_hue = fract(hue / 360.0);
    float hue_angle = radians(hue);
    float white_angle = hue_angle + PI_2 / 3.0;
    float black_angle = hue_angle - PI_2 / 3.0;
    vec2 hue_point = vec2(cos(hue_angle), sin(hue_angle)) * triangle_radius;
    vec2 white_point = vec2(cos(white_angle), sin(white_angle)) * triangle_radius;
    vec2 black_point = vec2(cos(black_angle), sin(black_angle)) * triangle_radius;

    // Calculate WB values
    float area = cross_2d(white_point - hue_point, black_point - hue_point);
    float whiteness = cross_2d(centered - hue_point, black_point - hue_point) / area;
    float blackness = cross_2d(white_point - hue_point, centered - hue_point) / area;

    // Clamp pixels outside triangle, for antialiasing
    whiteness = clamp(whiteness, 0.0, 1.0);
    blackness = clamp(blackness, 0.0, 1.0);
    float wb = whiteness + blackness;
    if (wb > 1.0) {
        whiteness /= wb;
        blackness /= wb;
    }

    // Triangle SDF, winding counterclockwise, positive inside
    float triangle_sd = min(
        line_distance(centered, hue_point, white_point),
        min(
            line_distance(centered, white_point, black_point),
            line_distance(centered, black_point, hue_point)));
    float triangle_aa = fwidth(triangle_sd);
    float triangle_alpha = smoothstep(-triangle_aa, 0.0, triangle_sd);

    float alpha = min(ring_alpha + triangle_alpha, 1.0);

    vec3 ring_color = hwb_to_linear_rgb(vec3(ring_hue, 0.0, 0.0));
    vec3 triangle_color = hwb_to_linear_rgb(vec3(triangle_hue, whiteness, blackness));
    vec3 color = (ring_color * ring_alpha + triangle_color * triangle_alpha) / max(alpha, 0.001);
    return vec4(color, alpha);
}

void main() {
    frag_color = fragment(ui_vertex_output());
}
@end

@program color_wheel color_wheel_vs color_wheel_fs
