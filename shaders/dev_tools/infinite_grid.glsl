// Port of bevy_dev_tools/src/infinite_grid.wesl (Bevy 0.20): an infinite
// grid with coloured major axes, drawn as a fullscreen triangle that
// ray-casts the grid plane per fragment and writes the hit's depth.
// Used by volery.pkg.dev_tools.infinite_grid.
//
// Bindings: Bevy's group 0 `view` is the canonical View block (fragment
// mirror, uniform block 7). Bevy's group 1 (`infinite_grid`,
// `grid_settings`) has no Volery slot range; the grid's pipeline has no
// material, so it takes the first two material uniform blocks (3, 4).

@vs infinite_grid_vs
import core_pipeline::fullscreen_vertex_shader::fullscreen_vertex_shader;

void main() {
    fullscreen_vertex_shader();
}
@end

@fs infinite_grid_fs
import render::view::View;
import core_pipeline::fullscreen_vertex_shader::FullscreenVertexOutput;

// `rot_matrix` is a mat3 in Bevy; sokol cannot upload a mat3 member of a
// GL uniform block, so its columns are three vec3s (the same std140 bytes).
layout(binding = 3) uniform InfiniteGridUniform {
    vec3 rot_matrix_x;
    vec3 rot_matrix_y;
    vec3 rot_matrix_z;
    vec3 origin;
    vec3 normal;
} infinite_grid;

layout(binding = 4) uniform InfiniteGridSettings {
    float scale;
    // 1 / fadeout_distance
    float one_over_fadeout_distance;
    // 1 / dot_fadeout_strength
    float one_over_dot_fadeout;
    // 1 / major_line_interval
    float one_over_major_line_interval;
    vec3 x_axis_col;
    vec3 z_axis_col;
    vec4 minor_line_col;
    vec4 major_line_col;
} grid_settings;

layout(location = 0) out vec4 frag_color;

// Same as view_transformations::position_ndc_to_world, which relies on the
// mesh view bindings.
vec3 position_ndc_to_world(vec3 ndc_pos) {
    vec4 world_pos = view.world_from_clip * vec4(ndc_pos, 1.0);
    return world_pos.xyz / world_pos.w;
}

void main() {
    // Reconstruct clip-space XY from UV, then unproject to world space
    // (reverse Z: the near plane is at depth 1).
    vec2 clip_xy = fullscreen.uv * vec2(2.0, -2.0) + vec2(-1.0, 1.0);
    vec3 near_point = position_ndc_to_world(vec3(clip_xy, 1.0));
    vec3 far_point = position_ndc_to_world(vec3(clip_xy, 0.001));

    // Cast a ray from the near plane towards the far plane.
    vec3 ray_origin = near_point;
    vec3 ray_direction = normalize(far_point - near_point);
    vec3 plane_normal = infinite_grid.normal;
    vec3 plane_origin = infinite_grid.origin;

    // Ray-plane intersection; t is the signed distance to the plane.
    vec3 point_to_point = plane_origin - ray_origin;
    float t = dot(plane_normal, point_to_point) / dot(ray_direction, plane_normal);
    vec3 frag_pos_3d = ray_direction * t + ray_origin;

    // Project the hit point into the grid's local 2D coordinates so that
    // grid lines stay axis-aligned whatever the grid's rotation.
    vec3 planar_offset = frag_pos_3d - plane_origin;
    mat3 rot_matrix = mat3(infinite_grid.rot_matrix_x, infinite_grid.rot_matrix_y, infinite_grid.rot_matrix_z);
    vec2 plane_coords = (rot_matrix * planar_offset).xz;

    // The clip-space depth of the hit point makes the lines opaque.
    vec4 view_space_pos = view.view_from_world * vec4(frag_pos_3d, 1.0);
    vec4 clip_space_pos = view.clip_from_view * view_space_pos;
    float clip_depth = clip_space_pos.z / clip_space_pos.w;
    float real_depth = -view_space_pos.z;

    // GL's window depth equals this [0, 1] depth: the composer maps clip z
    // to [-1, 1] and the default depth range maps it back.
    gl_FragDepth = clip_depth;

    // Scale the plane coordinates to control the size of the grid.
    vec2 coord = plane_coords * grid_settings.scale;

    // Minor lines.
    vec2 derivative = fwidth(coord);
    vec2 grid = abs(fract(coord - 0.5) - 0.5) / derivative;
    float minor_line = min(grid.x, grid.y);

    // Major lines.
    float major_scale = grid_settings.one_over_major_line_interval;
    vec2 derivative2 = fwidth(coord * major_scale);
    vec2 grid2 = abs(fract((coord * major_scale) - 0.5) - 0.5) / derivative2;
    float major_line = min(grid2.x, grid2.y);

    // Axis lines.
    vec2 grid3 = abs(coord) / derivative;
    float axis_line = min(grid3.x, grid3.y);

    // Alpha by line priority: axis > major > minor.
    vec3 alpha = vec3(1.0) - min(vec3(axis_line, major_line, minor_line), vec3(1.0));
    alpha.y *= (1.0 - alpha.x) * grid_settings.major_line_col.a;
    alpha.z *= (1.0 - (alpha.x + alpha.y)) * grid_settings.minor_line_col.a;

    // Fade the grid linearly with distance from the camera.
    float dist_fadeout = min(1.0, 1.0 - grid_settings.one_over_fadeout_distance * real_depth);
    float dot_fadeout = abs(dot(infinite_grid.normal, normalize(view.world_position - frag_pos_3d)));
    float alpha_fadeout = mix(dist_fadeout, 1.0, dot_fadeout)
        * min(grid_settings.one_over_dot_fadeout * dot_fadeout, 1.0);

    // Normalize the alpha; clamp in case a_0 is 0 (NaNs).
    float a_0 = alpha.x + alpha.y + alpha.z;
    alpha /= a_0;
    alpha = clamp(alpha, vec3(0.0), vec3(1.0));

    // The axis colour of the axis this fragment is closest to.
    vec3 axis_color = mix(grid_settings.x_axis_col, grid_settings.z_axis_col, step(grid3.x, grid3.y));

    frag_color = vec4(
        axis_color * alpha.x
            + grid_settings.major_line_col.rgb * alpha.y
            + grid_settings.minor_line_col.rgb * alpha.z,
        max(a_0 * alpha_fadeout, 0.0));
}
@end

@program infinite_grid infinite_grid_vs infinite_grid_fs
