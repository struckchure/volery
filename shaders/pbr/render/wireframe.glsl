@vs wireframe_vs
import pbr::render::{
    mesh_bindings::mesh_instance_index,
    mesh_functions,
    view_transformations::position_world_to_clip,
};
layout(location = 0) in vec3 wire_position;
layout(location = 1) in vec3 wire_barycentric;
layout(location = 0) out vec3 barycentric;
void main() {
    uint i = mesh_instance_index();
    vec4 world = mesh_functions::mesh_position_local_to_world(
        mesh_functions::get_world_from_local(i), vec4(wire_position, 1.0));
    gl_Position = position_world_to_clip(world.xyz);
    barycentric = wire_barycentric;
}
@end

@fs wireframe_fs
@if(TONEMAP_IN_SHADER)
import core_pipeline::tonemapping::{tone_mapping, view_color_grading, screen_space_dither};
@if(TONEMAP_IN_SHADER && DEBAND_DITHER)
import render::maths::powsafe;
layout(location = 0) in vec3 barycentric;
layout(binding = 3) uniform WireframeParams {
    vec4 color;
} wire;
layout(location = 0) out vec4 frag_color;
void main() {
    vec3 edge = smoothstep(vec3(0.0), fwidth(barycentric) * 1.25, barycentric);
    float coverage = 1.0 - min(min(edge.x, edge.y), edge.z);
    if (coverage < 0.5) discard;
    vec4 color = wire.color;
    color.a *= coverage;
@if(TONEMAP_IN_SHADER)
    color.rgb = tone_mapping(color, view_color_grading()).rgb;
@if(TONEMAP_IN_SHADER && DEBAND_DITHER) {
    color.rgb = powsafe(color.rgb, 1.0 / 2.2);
    color.rgb += screen_space_dither(gl_FragCoord.xy);
    color.rgb = powsafe(color.rgb, 2.2);
}
    frag_color = color;
}
@end
@program wireframe wireframe_vs wireframe_fs
