// Percentage-closer soft shadows (Bevy's PCSS, `experimental_pbr_pcss`, T11o).
//
// Bevy samples the shadow maps twice: with the comparison sampler for the
// filter and with a second, plain sampler for the blocker search. sokol does
// not pair a depth texture with a plain sampler, and the view slots are all
// assigned (spec §3.3), so a view with a soft-shadowed light gets the
// `PCSS_SAMPLERS_AVAILABLE` variant: the shadow array is declared
// unfilterable and read with the nearest sampler 0, and its comparisons are
// done in the shader (the same bilinear 2x2 percentage-closer weights as the
// hardware's). Other views keep the comparison sampler unchanged. The variant
// uses no more image units than the plain one, so PCSS stays on GL 4.1.
//
// Volery's point lights store their six faces as 2D layers, so they use
// Bevy's 2D (spot-light) PCSS per face, with Bevy's spot texel size, instead
// of Bevy's cubemap variant.
module pbr

// pcss_view_key returns `mesh_key_pcss` for a view whose shadow requests
// this frame have a soft-shadowed light.
fn pcss_view_key(view u64) MeshPipelineKey {
	st := shadow_state() or { return mesh_key_none }
	snapshot := st.snapshots[view] or { return mesh_key_none }
	if snapshot.requests.any(it.soft_size > 0) {
		return mesh_key_pcss
	}
	return mesh_key_none
}
