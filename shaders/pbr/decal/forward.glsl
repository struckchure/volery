// Port of bevy_pbr/src/decal/forward.wesl (Bevy 0.20.1): a forward decal is
// a quad drawn with an always-passing depth test over the depth prepass. Its
// fragment finds the surface under it (the prepass depth), shifts the uv by
// the parallax between the quad and that surface, moves the shading
// position onto the surface and fades the decal out with the distance.
//
// The extension's uniform (Bevy's binding 200) is uniform block 5, the
// extension block (`material.Uniform: 100`); it holds the depth fade factor
// itself and the shader takes its inverse (Bevy uploads the inverse). The
// mesh's linear transform comes from the standard vertex stage's flat
// outputs (`standard_world_from_local_*`): Volery binds mesh data to the
// vertex stage only.
import render::view::View;
import render::maths::project_onto;
import pbr::render::forward_io::VertexOutput;
import pbr::render::view_transformations::depth_ndc_to_view_z;
import pbr::prepass::utils::prepass_depth;
// standard_world_from_local_* (locations 9-11).
import pbr::render::pbr_fragment;

layout(binding = 5) uniform ForwardDecalMaterialExt {
    float depth_fade_factor;
} forward_decal_material;

// Bevy's `ForwardDecalInformation`, with the uv as an offset from the
// mesh's (see `pbr_input_from_standard_material`).
struct ForwardDecalInformation {
    vec4 world_position;
    vec2 uv_offset;
    float alpha;
};

// Bevy's `calculate_tbn_mikktspace` (pbr_functions): neither the normal nor
// the tangent is normalized.
mat3 forward_decal_tbn_mikktspace(vec3 world_normal, vec4 world_tangent) {
    vec3 N = world_normal;
    vec3 T = world_tangent.xyz;
    vec3 B = world_tangent.w * cross(N, T);
    return mat3(T, B, N);
}

ForwardDecalInformation get_forward_decal_info() {
    // world_from_local * vec4(1, 1, 1, 0): the sum of the linear columns.
    vec3 scale = standard_world_from_local_x + standard_world_from_local_y + standard_world_from_local_z;
    vec4 scaled_tangent = vec4(mesh.world_tangent.xyz / scale, mesh.world_tangent.w);

    vec3 V = normalize(view.world_position - mesh.world_position.xyz);

    // Transform V from fragment to camera in world space to tangent space.
    mat3 TBN = forward_decal_tbn_mikktspace(mesh.world_normal, scaled_tangent);
    vec3 T = TBN[0];
    vec3 B = TBN[1];
    vec3 N = TBN[2];
    vec3 Vt = vec3(dot(V, T), dot(V, B), dot(V, N));

    float frag_depth = depth_ndc_to_view_z(gl_FragCoord.z);
    float depth_pass_depth = depth_ndc_to_view_z(prepass_depth(gl_FragCoord));
    float diff_depth = frag_depth - depth_pass_depth;
    float diff_depth_abs = abs(diff_depth);

    // Apply UV parallax
    vec3 contact_on_decal = project_onto(V * diff_depth, mesh.world_normal);
    float normal_depth = length(contact_on_decal);
    float view_steepness = abs(Vt.z);
    vec2 delta_uv = normal_depth * Vt.xy * vec2(1.0, -1.0) / view_steepness;

    ForwardDecalInformation info;
    info.uv_offset = delta_uv;
    info.world_position = vec4(mesh.world_position.xyz + V * diff_depth_abs, mesh.world_position.w);
    // Zero is the V zero value: Bevy's default factor, 8 m.
    float depth_fade_factor = forward_decal_material.depth_fade_factor == 0.0 ?
        8.0 : forward_decal_material.depth_fade_factor;
    float inv_depth_fade_factor = 1.0 / max(depth_fade_factor, 0.001);
    info.alpha = clamp(1.0 - (normal_depth * inv_depth_fade_factor), 0.0, 1.0);
    return info;
}
