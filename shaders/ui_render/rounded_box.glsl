// Rounded-box signed distances of Bevy 0.20 `bevy_ui_render/src/ui.wesl`
// (per-corner elliptical radii), shared by the UI program (`ui_render::ui`)
// and UI material shaders (Bevy's materials import
// `bevy_ui_render::ui::sd_rounded_box`; `ui.glsl` is a sokol program here,
// which cannot be imported, so the functions live in this module).
//
// Radii vectors are ordered top left, top right, bottom right, bottom left;
// `p` is relative to the box centre, in pixels.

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
