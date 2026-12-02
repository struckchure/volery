// UI quads: backgrounds, borders, outlines, box shadows, gradients and images,
// ported from Bevy 0.20 `bevy_ui_render/src/ui.wesl` (rounded boxes with
// per-corner elliptical radii, anti-aliased signed distances), with Bevy's
// `box_shadow.wesl` and `gradient.wesl` folded in as flag-selected modes.
// Vertices are CPU-clipped polygons in physical pixels of the view.
@vs ui_vs
layout(binding = 0) uniform ui_view {
    vec4 viewport; // width, height (physical pixels), unused, unused
};

layout(location = 0) in vec4 pos_uv;      // position.xy, uv.xy
layout(location = 1) in vec4 point_size;  // node-local point.xy, quad size.xy
layout(location = 2) in vec4 color_in;
layout(location = 3) in vec4 color2_in;
layout(location = 4) in vec4 radius_x_in; // top left, top right, bottom right, bottom left
layout(location = 5) in vec4 radius_y_in;
layout(location = 6) in vec4 border_in;   // left, top, right, bottom
layout(location = 7) in vec4 params_in;
layout(location = 8) in vec4 range_flags; // range.xy, flags, unused

layout(location = 0) out vec2 uv;
layout(location = 1) out vec2 point;
layout(location = 2) flat out vec2 size;
layout(location = 3) flat out vec4 color;
layout(location = 4) flat out vec4 color2;
layout(location = 5) flat out vec4 radius_x;
layout(location = 6) flat out vec4 radius_y;
layout(location = 7) flat out vec4 border;
layout(location = 8) flat out vec4 params;
layout(location = 9) flat out vec3 range_and_flags;

void main() {
    vec2 ndc = vec2(pos_uv.x / viewport.x * 2.0 - 1.0, 1.0 - pos_uv.y / viewport.y * 2.0);
    gl_Position = vec4(ndc, 0.0, 1.0);
    uv = pos_uv.zw;
    point = point_size.xy;
    size = point_size.zw;
    color = color_in;
    color2 = color2_in;
    radius_x = radius_x_in;
    radius_y = radius_y_in;
    border = border_in;
    params = params_in;
    range_and_flags = range_flags.xyz;
}
@end

@fs ui_fs
layout(binding = 0) uniform texture2D ui_texture;
layout(binding = 0) uniform sampler ui_sampler;

layout(location = 0) in vec2 uv;
layout(location = 1) in vec2 point;
layout(location = 2) flat in vec2 size;
layout(location = 3) flat in vec4 color;
layout(location = 4) flat in vec4 color2;
layout(location = 5) flat in vec4 radius_x;
layout(location = 6) flat in vec4 radius_y;
layout(location = 7) flat in vec4 border;
layout(location = 8) flat in vec4 params;
layout(location = 9) flat in vec3 range_and_flags;

layout(location = 0) out vec4 frag_color;

const uint TEXTURED = 1u;
const uint BORDER_LEFT = 256u;
const uint BORDER_TOP = 512u;
const uint BORDER_RIGHT = 1024u;
const uint BORDER_BOTTOM = 2048u;
const uint BORDER_ANY = 3840u;
const uint INVERT = 4096u;
const uint SHADOW = 8192u;
const uint GRADIENT_LINEAR = 16384u;
const uint GRADIENT_RADIAL = 32768u;
const uint GRADIENT_CONIC = 65536u;
const uint GRADIENT_FIRST = 131072u;
const uint GRADIENT_LAST = 262144u;
const uint GRADIENT_OKLAB = 524288u;
const float TAU = 6.28318530718;

bool enabled(uint flags, uint mask) { return (flags & mask) != 0u; }

float distance_to_ellipse_approx(vec2 p, vec2 inv_radii_sq, float scale) {
    vec2 p_r = p * inv_radii_sq;
    float g = dot(p, p_r) - scale;
    vec2 dg = (1.0 + scale) * p_r;
    return g * inversesqrt(dot(dg, dg));
}

vec2 select_corner_radius(vec2 p, vec4 rx, vec4 ry) {
    vec2 rxs = p.y > 0.0 ? rx.wz : rx.xy;
    vec2 rys = p.y > 0.0 ? ry.wz : ry.xy;
    return vec2(p.x > 0.0 ? rxs.y : rxs.x, p.x > 0.0 ? rys.y : rys.x);
}

float sd_rounded_box(vec2 p, vec2 box_size, vec4 rx, vec4 ry) {
    vec2 radius = select_corner_radius(p, rx, ry);
    vec2 corner_to_point = abs(p) - 0.5 * box_size;
    float straight_distance = max(corner_to_point.x, corner_to_point.y);
    if (min(radius.x, radius.y) <= 0.0) {
        return straight_distance;
    }
    vec2 q = corner_to_point + radius;
    float edge_distance = max(q.x - radius.x, q.y - radius.y);
    float corner_distance = distance_to_ellipse_approx(q, 1.0 / (radius * radius), 1.0);
    return (q.x > 0.0 && q.y > 0.0) ? corner_distance : edge_distance;
}

float sd_inset_rounded_box(vec2 p, vec2 box_size, vec4 rx_in, vec4 ry_in, vec4 inset) {
    vec2 inner_size = box_size - inset.xy - inset.zw;
    vec2 inner_center = inset.xy + 0.5 * inner_size - 0.5 * box_size;
    vec2 inner_point = p - inner_center;
    vec4 rx = rx_in - vec4(inset.x, inset.z, inset.z, inset.x);
    vec4 ry = ry_in - vec4(inset.y, inset.y, inset.w, inset.w);
    vec2 half_size = 0.5 * inner_size;
    rx = min(max(rx, vec4(0.0)), vec4(half_size.x));
    ry = min(max(ry, vec4(0.0)), vec4(half_size.y));
    bvec4 zero = lessThanEqual(min(rx, ry), vec4(0.0));
    rx = mix(rx, vec4(0.0), vec4(zero));
    ry = mix(ry, vec4(0.0), vec4(zero));
    return sd_rounded_box(inner_point, inner_size, rx, ry);
}

bool nearest_border_active(vec2 point_vs_mid, vec2 box_size, vec4 width, uint flags) {
    if ((flags & BORDER_ANY) == BORDER_ANY) {
        return true;
    }
    vec2 p = clamp(point_vs_mid + box_size * 0.49999, vec2(0.0), box_size);
    float left = p.x / width.x;
    float top = p.y / width.y;
    float right = (box_size.x - p.x) / width.z;
    float bottom = (box_size.y - p.y) / width.w;
    float min_dist = min(min(left, top), min(right, bottom));
    return (enabled(flags, BORDER_LEFT) && min_dist == left)
        || (enabled(flags, BORDER_TOP) && min_dist == top)
        || (enabled(flags, BORDER_RIGHT) && min_dist == right)
        || (enabled(flags, BORDER_BOTTOM) && min_dist == bottom);
}

float antialias(float d) { return clamp(0.5 - d, 0.0, 1.0); }

vec4 draw_border(vec4 c, uint flags) {
    float external_distance = sd_rounded_box(point, size, radius_x, radius_y);
    float internal_distance = sd_inset_rounded_box(point, size, radius_x, radius_y, border);
    float border_distance = max(external_distance, -internal_distance);
    float nearest = nearest_border_active(point, size, border, flags) ? 1.0 : 0.0;
    float t = external_distance < internal_distance ? antialias(border_distance) : 1.0 - step(0.0, border_distance);
    return vec4(c.rgb, clamp(c.a * t * nearest, 0.0, 1.0));
}

vec4 draw_background(vec4 c, uint flags) {
    float d = sd_inset_rounded_box(point, size, radius_x, radius_y, border) * (enabled(flags, INVERT) ? -1.0 : 1.0);
    return vec4(c.rgb, clamp(c.a * antialias(d), 0.0, 1.0));
}

// Box shadows: the rounded shadow box (params.xy) blurred by params.z, with
// Bevy's smoothstep-of-distance falloff.
vec4 draw_shadow(vec4 c) {
    float blur = params.z;
    float d = sd_rounded_box(point, params.xy, radius_x, radius_y);
    float a = blur > 0.0 ? 1.0 - smoothstep(-blur, blur, d) : antialias(d);
    return vec4(c.rgb, c.a * a);
}

vec3 linear_to_oklab(vec3 c) {
    float l = 0.4122214708 * c.r + 0.5363325363 * c.g + 0.0514459929 * c.b;
    float m = 0.2119034982 * c.r + 0.6806995451 * c.g + 0.1073969566 * c.b;
    float s = 0.0883024619 * c.r + 0.2817188376 * c.g + 0.6299787005 * c.b;
    l = pow(max(l, 0.0), 1.0 / 3.0);
    m = pow(max(m, 0.0), 1.0 / 3.0);
    s = pow(max(s, 0.0), 1.0 / 3.0);
    return vec3(0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
        1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
        0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s);
}

vec3 oklab_to_linear(vec3 c) {
    float l = c.x + 0.3963377774 * c.y + 0.2158037573 * c.z;
    float m = c.x - 0.1055613458 * c.y - 0.0638541728 * c.z;
    float s = c.x - 0.0894841775 * c.y - 1.2914855480 * c.z;
    l = l * l * l;
    m = m * m * m;
    s = s * s * s;
    return vec3(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
        -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
        -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s);
}

// gradient_color returns the gradient's colour at this point, discarding points
// outside this segment's stop range (the first and last segments extend).
vec4 gradient_color(uint flags) {
    float t;
    if (enabled(flags, GRADIENT_LINEAR)) {
        t = dot(point, params.xy) / params.z + 0.5;
    } else if (enabled(flags, GRADIENT_RADIAL)) {
        t = length(point - params.xy) / params.z;
    } else {
        vec2 d = point - params.xy;
        t = fract((atan(d.x, -d.y) - params.z) / TAU);
    }
    vec2 range = range_and_flags.xy;
    if ((t < range.x && !enabled(flags, GRADIENT_FIRST)) || (t >= range.y && !enabled(flags, GRADIENT_LAST))) {
        discard;
    }
    float f = range.y > range.x ? clamp((t - range.x) / (range.y - range.x), 0.0, 1.0) : (t < range.x ? 0.0 : 1.0);
    vec4 c;
    if (enabled(flags, GRADIENT_OKLAB)) {
        c = vec4(oklab_to_linear(mix(linear_to_oklab(color.rgb), linear_to_oklab(color2.rgb), f)), mix(color.a, color2.a, f));
    } else {
        c = mix(color, color2, f);
    }
    return c;
}

void main() {
    uint flags = uint(range_and_flags.z + 0.5);
    if (enabled(flags, SHADOW)) {
        frag_color = draw_shadow(color);
        return;
    }
    vec4 c = color;
    if (enabled(flags, GRADIENT_LINEAR | GRADIENT_RADIAL | GRADIENT_CONIC)) {
        c = gradient_color(flags);
    }
    if (enabled(flags, TEXTURED)) {
        c *= texture(sampler2D(ui_texture, ui_sampler), uv);
    }
    if (enabled(flags, BORDER_ANY)) {
        frag_color = draw_border(c, flags);
    } else {
        frag_color = draw_background(c, flags);
    }
}
@end

@program ui ui_vs ui_fs
