module pbr

import volery.pkg.ecs
import volery.pkg.environment

// ContactShadows enables contact shadows for a camera (Bevy's
// `ContactShadows`, bevy_pbr/src/contact_shadows.rs, Bevy 0.20.1): a
// screen-space raymarch through the depth prepass towards each light that
// has `contact_shadows_enabled`, adding small-scale shadows where shadow maps
// lack detail, such as where objects touch the ground. Works in forward
// rendering; requires the depth prepass.
//
// The settings reach the shader in the per-view fragment block 6
// (`physical_lighting.reserved.yzw`) rather than Bevy's own uniform binding
// 16: every uniform block is taken (spec §3.3). Bevy's spatio-temporal blue
// noise needs its `bluenoise_texture` feature and NVIDIA's non-commercial
// STBN texture, so Volery uses Bevy's default path, interleaved gradient
// noise (plan decision 6).
pub struct ContactShadows {
pub:
	// linear_steps is the number of steps taken at regular intervals to find
	// an initial intersection; 0 turns contact shadows off.
	linear_steps u32 = 16
	// thickness is the assumed thickness of depth-buffer fragments, which
	// are treated as cuboids since the depth buffer holds 2.5D information.
	thickness f32 = 0.1
	// length is the length of the contact-shadow ray in world space.
	length f32 = 0.3
}

// required returns the components `ContactShadows` requires: the depth
// prepass (Bevy's `#[require(DepthPrepass)]`).
pub fn (c ContactShadows) required() []ecs.Required {
	return [ecs.require(environment.DepthPrepass{})]
}

// view_effects_key returns the mesh pipeline key bits of a view's effects:
// the depth prepass, SSAO and contact shadows (Bevy's `DEPTH_PREPASS`,
// `SCREEN_SPACE_AMBIENT_OCCLUSION` and `CONTACT_SHADOWS` bits, from `Has<DepthPrepass>` and `Has<ContactShadows>`
// on the view in `bevy_pbr::render::mesh`).
fn view_effects_key(view_key u64) MeshPipelineKey {
	mut key := mesh_key_none
	if st := prepass_state() {
		if request := st.requests[view_key] {
			if request.depth {
				key = MeshPipelineKey(u64(key) | u64(mesh_key_depth_prepass))
			}
		}
	}
	if ssao_active(view_key) {
		key = MeshPipelineKey(u64(key) | u64(mesh_key_screen_space_ambient_occlusion))
	}
	if st := physical_lighting_state() {
		if snapshot := st.cpu_snapshots[view_key] {
			if _ := snapshot.contact_shadows {
				key = MeshPipelineKey(u64(key) | u64(mesh_key_contact_shadows))
			}
		}
	}
	return key
}
