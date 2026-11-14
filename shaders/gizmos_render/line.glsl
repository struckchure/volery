// CPU-clipped NDC segment instances, expanded by one immutable shared quad.
@vs gizmo_line_vs
layout(location = 0) in vec2 corner;
layout(location = 1) in vec4 start_normal_x;
layout(location = 2) in vec4 end_normal_y;
layout(location = 3) in vec4 tint;
layout(location = 0) out vec4 line_color;

void main() {
    vec3 position = mix(start_normal_x.xyz, end_normal_y.xyz, corner.x);
    position.xy += vec2(start_normal_x.w, end_normal_y.w) * corner.y;
    gl_Position = vec4(position, 1.0);
    // The canonical shader composer injects the GL clip-depth conversion.
    line_color = tint;
}
@end

@fs gizmo_line_fs
layout(location = 0) in vec4 line_color;
layout(location = 0) out vec4 frag_color;
void main() {
    frag_color = line_color;
}
@end

@program gizmo_line gizmo_line_vs gizmo_line_fs
