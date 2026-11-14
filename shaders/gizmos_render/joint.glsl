// Joint-only CPU triangles. Bodies remain instanced shared quads.
@vs gizmo_joint_vs
layout(location = 0) in vec4 position;
layout(location = 1) in vec4 tint;
layout(location = 0) out vec4 joint_color;
void main() {
    gl_Position = position;
    // The canonical shader composer injects the GL clip-depth conversion.
    joint_color = tint;
}
@end

@fs gizmo_joint_fs
layout(location = 0) in vec4 joint_color;
layout(location = 0) out vec4 frag_color;
void main() {
    frag_color = joint_color;
}
@end

@program gizmo_joint gizmo_joint_vs gizmo_joint_fs
