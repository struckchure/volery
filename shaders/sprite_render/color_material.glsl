// ColorMaterial. Share the canonical mesh vertex, instance, view,
// tone and binding ABI; only the fragment material uniform is concrete.
// The fragment steps live in color_material_functions for 2D extensions.
@vs color_material_vs
import pbr::render::mesh_vertex::mesh_vertex;

void main() {
    mesh_vertex();
}
@end

@fs color_material_fs
import sprite_render::color_material_functions::{color_material_color, color_material_alpha, color_material_output};

layout(location = 0) out vec4 frag_color;

void main() {
    frag_color = color_material_output(color_material_alpha(color_material_color()));
}
@end

@program color_material color_material_vs color_material_fs
