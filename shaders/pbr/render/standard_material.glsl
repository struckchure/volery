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
@if(MATERIAL_OIT_ENABLED)
import pbr::render::pbr_types::{STANDARD_MATERIAL_FLAGS_ALPHA_MODE_RESERVED_BITS, STANDARD_MATERIAL_FLAGS_ALPHA_MODE_BLEND, STANDARD_MATERIAL_FLAGS_ALPHA_MODE_PREMULTIPLIED, STANDARD_MATERIAL_FLAGS_ALPHA_MODE_ADD};
@if(MATERIAL_OIT_ENABLED)
import core_pipeline::oit::draw::oit_draw;
import pbr::render::pbr_fragment::{pbr_input_from_standard_material, pbr_input_from_standard_material_at};
import pbr::render::pbr_functions::{alpha_discard, apply_pbr_lighting, main_pass_post_lighting_processing};
@if(VISIBILITY_RANGE_DITHER)
import pbr::render::pbr_functions::visibility_range_dither;
@if(DEFERRED_PREPASS)
import pbr::deferred::functions::{deferred_gbuffer_from_pbr_input, DEFAULT_PBR_DEFERRED_LIGHTING_PASS_ID};
@if(FORWARD_DECAL)
import pbr::decal::forward::{ForwardDecalInformation, get_forward_decal_info};
@if(CLUSTERED_DECALS_ARE_USABLE)
import pbr::decal::clustered::apply_decals;
// Forward: the lit colour. Deferred prepass (Bevy's PREPASS_PIPELINE +
// DEFERRED_PREPASS): the G-buffer and the lighting pass id.
@if(!DEFERRED_PREPASS)
layout(location = 0) out vec4 frag_color;
@if(DEFERRED_PREPASS)
layout(location = 0) out uvec4 frag_deferred;
@if(DEFERRED_PREPASS)
layout(location = 1) out uint frag_deferred_lighting_pass_id;
// Order-independent transparency (Bevy's `MATERIAL_OIT_ENABLED`): the
// fragment goes to the view's linked lists instead of the target, after the
// depth test (see `core_pipeline::oit::draw`).
@if(MATERIAL_OIT_ENABLED)
layout(early_fragment_tests) in;

void main() {
    // If we're in the crossfade section of a visibility range, conditionally
    // discard the fragment according to the visibility pattern.
@if(VISIBILITY_RANGE_DITHER)
    visibility_range_dither(gl_FragCoord, mesh.visibility_range_dither);
@if(FORWARD_DECAL)
    ForwardDecalInformation forward_decal_info = get_forward_decal_info();
@if(FORWARD_DECAL)
    PbrInput pbr_input = pbr_input_from_standard_material_at(gl_FrontFacing,
        forward_decal_info.world_position, forward_decal_info.uv_offset);
@if(!FORWARD_DECAL)
    PbrInput pbr_input = pbr_input_from_standard_material(gl_FrontFacing);
    pbr_input.material.base_color = alpha_discard(pbr_input.material, pbr_input.material.base_color);
    // clustered decals
@if(CLUSTERED_DECALS_ARE_USABLE)
    apply_decals(pbr_input);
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
@if(MATERIAL_OIT_ENABLED) {
    uint alpha_mode = pbr_input.material.flags & STANDARD_MATERIAL_FLAGS_ALPHA_MODE_RESERVED_BITS;
    if (alpha_mode == STANDARD_MATERIAL_FLAGS_ALPHA_MODE_BLEND) {
        // The fragments will only be drawn during the OIT resolve pass.
        oit_draw(gl_FragCoord, vec4(frag_color.rgb * frag_color.a, frag_color.a));
        discard;
    }
    // Both `Premultiplied` and `Add` colours are premultiplied in
    // `main_pass_post_lighting_processing`.
    if (alpha_mode == STANDARD_MATERIAL_FLAGS_ALPHA_MODE_PREMULTIPLIED
        || alpha_mode == STANDARD_MATERIAL_FLAGS_ALPHA_MODE_ADD) {
        oit_draw(gl_FragCoord, frag_color);
        discard;
    }
}
}
@end
@program standard_material standard_material_vs standard_material_fs
