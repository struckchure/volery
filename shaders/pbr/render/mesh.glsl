// Port of bevy_pbr/src/render/mesh.wesl (Bevy 0.20.1): the default mesh
// vertex stage and its unlit fragment stage (vertex colour, or magenta).
// Morph targets and skinning come with Phase 10, visibility-range
// dithering with Phase 7.

@vs mesh_vs
import pbr::render::mesh_vertex::mesh_vertex;

void main() {
    mesh_vertex();
}
@end

@fs mesh_fs
import pbr::render::forward_io::VertexOutput;

layout(location = 0) out vec4 frag_color;

void main() {
@if(VERTEX_COLORS)
    frag_color = mesh.color;
@else
    frag_color = vec4(1.0, 0.0, 1.0, 1.0);
}
@end

@program mesh mesh_vs mesh_fs
