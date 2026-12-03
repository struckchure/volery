// A 2D material extension (Volery example; Bevy has no 2D extended-material
// example), used by examples/2d/extended_material_2d.v: ColorMaterial's
// colour with black vertical stripes. The extension's uniform is uniform
// block 4 (`material.Uniform: 100`, ColorMaterial's free block).

@vs vs
import pbr::render::mesh_vertex::mesh_vertex;

void main() {
    mesh_vertex();
}
@end

@fs fs
import sprite_render::color_material_functions::{color_material_color, color_material_alpha, color_material_output};

layout(binding = 4) uniform StripeExtension {
    float stripes;
} stripe_extension;

layout(location = 0) out vec4 frag_color;

void main() {
    vec4 color = color_material_alpha(color_material_color());
@if(VERTEX_UVS_A) {
    if (fract(mesh.uv.x * stripe_extension.stripes) >= 0.5) color.rgb = vec3(0.0);
}
    frag_color = color_material_output(color);
}
@end
@program extended_material_2d vs fs
