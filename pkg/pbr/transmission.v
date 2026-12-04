module pbr

import volery.pkg.render
import log

// Screen-space transmission (Bevy's `bevy_pbr::transmission`, Bevy 0.20.1):
// materials with `specular_transmission` draw in the `Transmissive3d` phase,
// between the opaque and transparent phases, and sample the view
// transmission texture: a copy of the main texture taken just before them.
// With `steps` above 1 the depth-sorted items draw in that many ranges, each
// after a fresh copy, so transmissive objects show through each other.
//
// Volery differences: the copy is a draw (sokol has no texture copies) that
// interrupts the camera's main pass (`render.copy_view_main_texture`);
// the transmission texture is view 10 with the environment's linear-clamp
// sampler 2 (spec §3.3); and the view-key bits (`VIEW_TRANSMISSION_TEXTURE`,
// the blur quality) are set on the transmissive items only, where Bevy sets
// them for every mesh of the view, so other materials keep their variants.

// transmissive_3d is the transmissive phase's name (Bevy's `Transmissive3d`).
pub const transmissive_3d = 'Transmissive3d'

// view_transmission_texture_slot is the view transmission texture's view
// slot in the forward shader (spec §3.3).
pub const view_transmission_texture_slot = 10

// ScreenSpaceTransmission enables screen-space specular transmission for a
// camera (Bevy's component), trading quality for speed.
pub struct ScreenSpaceTransmission {
pub:
	// steps is how many ranges the transmissive phase draws in, each after
	// a copy of the main texture: roughly how many layers of transmissive
	// objects show through each other. 0 refracts only the environment
	// map. The default is 1.
	steps int = 1
	// quality is the blur applied behind rough transmissive materials.
	quality ScreenSpaceTransmissionQuality = .medium
}

// ScreenSpaceTransmissionQuality is the number of blur taps behind rough
// transmissive materials (Bevy's enum): low 4, medium 8, high 16, ultra 32.
pub enum ScreenSpaceTransmissionQuality {
	low
	medium
	high
	ultra
}

// pipeline_key returns the quality's mesh pipeline key bits (Bevy's
// `SCREEN_SPACE_SPECULAR_TRANSMISSION_*`).
pub fn (q ScreenSpaceTransmissionQuality) pipeline_key() MeshPipelineKey {
	return MeshPipelineKey((u64(q) & mesh_key_specular_transmission_mask) << mesh_key_specular_transmission_shift)
}

// blur_taps returns the quality's number of blur taps.
pub fn (q ScreenSpaceTransmissionQuality) blur_taps() int {
	return 4 << int(q)
}

// specular_transmission_quality returns the key's blur quality.
pub fn (k MeshPipelineKey) specular_transmission_quality() ScreenSpaceTransmissionQuality {
	bits := (u64(k) >> mesh_key_specular_transmission_shift) & mesh_key_specular_transmission_mask
	return unsafe { ScreenSpaceTransmissionQuality(int(bits)) }
}

// transmissive_view_key returns the key bits of the transmissive items of a
// view with `t` (Bevy's `VIEW_TRANSMISSION_TEXTURE` and quality).
fn transmissive_view_key(t ScreenSpaceTransmission) MeshPipelineKey {
	return MeshPipelineKey(u64(mesh_key_view_transmission_texture) | u64(t.quality.pipeline_key()))
}

// split_range splits `start..end` into at most `max_splits` consecutive
// ranges, the first ones one longer when the division is inexact (Bevy's
// `split_range`). Each range is [start, end).
pub fn split_range(start int, end int, max_splits int) [][2]int {
	len := end - start
	if len <= 0 || max_splits <= 0 {
		return [][2]int{}
	}
	num_splits := if max_splits < len { max_splits } else { len }
	step := len / num_splits
	mut rem := len % num_splits
	mut out := [][2]int{cap: num_splits}
	mut s := start
	for _ in 0 .. num_splits {
		mut extra := 0
		if rem > 0 {
			rem--
			extra = 1
		}
		mut e := s + step + extra
		if e > end {
			e = end
		}
		out << [s, e]!
		s = e
	}
	return out
}

// transmission_steps returns the view's transmissive steps this frame: 0
// when the view has no `ScreenSpaceTransmission`, no steps or nothing in
// the transmissive phase (Bevy then prepares no transmission texture).
fn (st &MeshMaterialState) transmission_steps(view_key u64) int {
	vd := st.views[view_key] or { return 0 }
	t := vd.transmission or { return 0 }
	if t.steps <= 0 || !vd.ready {
		return 0
	}
	phase := render.render_phases().sorted_phase(st.transmissive_id).get(render.ViewKey(view_key)) or {
		return 0
	}
	if phase.len() == 0 {
		return 0
	}
	return t.steps
}

// prepare_transmission_texture gets the view's transmission texture from
// the texture cache before its main pass (Bevy's
// `prepare_core_3d_transmission_textures`): single-sampled, the view's
// colour format and the target's size.
fn (mut st MeshMaterialState) prepare_transmission_texture(view &render.ExtractedView, target &render.ViewTargetInfo, mut ctx render.RenderContext) ! {
	vk := view.entity.to_bits()
	st.transmission_textures.delete(vk)
	if st.transmission_steps(vk) == 0 {
		return
	}
	st.transmission_textures[vk] = ctx.texture_cache.get(render.TextureDescriptor{
		label:  'view_transmission_texture'
		width:  target.width
		height: target.height
		format: target.format.color
		usage:  render.TextureUsages{
			texture_binding:   true
			render_attachment: true
		}
	})!
}

// render_transmissive_phase draws the view's transmissive items (Bevy's
// `main_transmissive_pass_3d`): in `steps` depth-sorted ranges, each after
// copying the main texture into the transmission texture, or all at once
// when there are no steps (the transmission texture is then the zero
// fallback, so only the environment is refracted).
fn (st &MeshMaterialState) render_transmissive_phase(view_key render.ViewKey, mut ctx render.RenderContext) {
	phases := render.render_phases()
	sp := phases.sorted_phase(st.transmissive_id)
	p := sp.get(view_key) or { return }
	if p.len() == 0 {
		return
	}
	steps := st.transmission_steps(u64(view_key))
	texture := st.transmission_textures[u64(view_key)] or {
		mut pass := render.TrackedRenderPass{}
		p.render(mut pass, view_key, &sp.draw_functions) or { log.error(err.msg()) }
		return
	}
	for r in split_range(0, p.order.len, steps) {
		ctx.copy_view_main_texture(texture) or {
			log.error('transmission: ${err.msg()}')
			return
		}
		// The copy ended and resumed the pass: nothing is applied in it.
		mut pass := render.TrackedRenderPass{}
		p.render_range(mut pass, view_key, &sp.draw_functions, r[0], r[1]) or {
			log.error(err.msg())
		}
	}
}

// bind_transmission_texture binds the view transmission texture at view 10
// (sampler 2 is the environment's, set by the standard view binding), or
// the transparent-black fallback (Bevy's `fallback_image_zero`) when the
// view prepared none.
fn (st &MeshMaterialState) bind_transmission_texture(view render.ViewKey, mut pass render.TrackedRenderPass) bool {
	if t := st.transmission_textures[u64(view)] {
		pass.set_view(view_transmission_texture_slot, t.view)
		return true
	}
	fallback := render.context().fallback_zero or { return false }
	pass.set_view(view_transmission_texture_slot, fallback.texture(.d2).view)
	return true
}
