// StandardMaterial's forward program, Bevy's `pbr.wesl` (Bevy 0.20.1): the
// fragment stage builds a `PbrInput` from the material (`pbr_fragment`),
// applies the alpha mode, lights it and post-processes it (`pbr_functions`).
// Scene-linear output: the camera's post pass owns tonemapping.
// Up to twelve material images + light/shadow/environment + per-entity lightmap
// = at most 16 (the extension images only when the material has them).
@vs standard_material_vs
import pbr::render::standard_vertex::standard_material_vertex;
void main() {
    standard_material_vertex();
}
@end

@fs standard_material_fs
import pbr::render::pbr_types::{PbrInput, STANDARD_MATERIAL_FLAGS_UNLIT_BIT};
import pbr::render::pbr_fragment::{pbr_input_from_standard_material, pbr_input_from_standard_material_at};
import pbr::render::pbr_functions::{alpha_discard, apply_pbr_lighting, main_pass_post_lighting_processing};
@if(DEFERRED_PREPASS)
import pbr::deferred::functions::{deferred_gbuffer_from_pbr_input, DEFAULT_PBR_DEFERRED_LIGHTING_PASS_ID};
@if(FORWARD_DECAL)
import pbr::decal::forward::{ForwardDecalInformation, get_forward_decal_info};
// Forward: the lit colour. Deferred prepass (Bevy's PREPASS_PIPELINE +
// DEFERRED_PREPASS): the G-buffer and the lighting pass id.
@if(!DEFERRED_PREPASS)
layout(location = 0) out vec4 frag_color;
@if(DEFERRED_PREPASS)
layout(location = 0) out uvec4 frag_deferred;
@if(DEFERRED_PREPASS)
layout(location = 1) out uint frag_deferred_lighting_pass_id;

void main() {
@if(FORWARD_DECAL)
    ForwardDecalInformation forward_decal_info = get_forward_decal_info();
@if(FORWARD_DECAL)
    PbrInput pbr_input = pbr_input_from_standard_material_at(gl_FrontFacing,
        forward_decal_info.world_position, forward_decal_info.uv_offset);
@if(!FORWARD_DECAL)
    PbrInput pbr_input = pbr_input_from_standard_material(gl_FrontFacing);
    pbr_input.material.base_color = alpha_discard(pbr_input.material, pbr_input.material.base_color);
@if(DEFERRED_PREPASS) {
    frag_deferred = deferred_gbuffer_from_pbr_input(pbr_input);
    frag_deferred_lighting_pass_id = DEFAULT_PBR_DEFERRED_LIGHTING_PASS_ID;
    return;
}
    vec4 color = pbr_input.material.base_color;
    if ((pbr_input.material.flags&STANDARD_MATERIAL_FLAGS_UNLIT_BIT)==0u)
        color = apply_pbr_lighting(pbr_input);
@if(!DEFERRED_PREPASS)
    frag_color = main_pass_post_lighting_processing(pbr_input, color);
@if(FORWARD_DECAL)
    frag_color.a = min(forward_decal_info.alpha, frag_color.a);
}
@end
@program standard_material standard_material_vs standard_material_fs
