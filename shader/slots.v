module shader

// Volery's binding-slot map (spec §3.5, D5): every Bevy bind group owns a
// fixed range of each sokol slot kind, so a binding's slot never depends on
// the variant. sokol-shdc takes slots from `layout(binding = N)`: uniform
// blocks, views (textures, storage buffers, storage images) and samplers
// are numbered separately. Bevy's group 1 (the 2D / UI material group in
// some pipelines) has no range yet; Phase 6 assigns it from the reserved
// slots.
//
// | sokol slot kind (limit) | Group 0 view   | Group 2 mesh       | Group 3 material | Reserved |
// |-------------------------|----------------|--------------------|------------------|----------|
// | Uniform blocks (8)      | 0 vertex view, 1 globals, 6 lighting, 7 fragment view | 2 mesh batch / first instance | 3-5 | - |
// | Views (32)              | 0-15           | 16-19              | 20-31            | -        |
// | Samplers (12)           | 0-5            | -                  | 6-11             | -        |
//
// Phase 7's full view group (about 48 bindings in Bevy) does not fit in 16
// views; packing it is a Phase 7 design task (the ranges may move before
// then). Use these consts in code, not as struct field defaults (a pinned-V
// bug can drop cross-module consts used only there).

// Uniform block slots.
pub const ub_view = 0
// Same canonical view bytes, separate stage: sokol blocks cannot span stages.
pub const ub_view_fragment = 7
pub const ub_globals = 1
pub const ub_mesh = 2
pub const ub_material_first = 3
pub const ub_material_last = 5

// View slots (textures, storage buffers, storage images).
pub const view_group0_first = 0
pub const view_group0_last = 15
pub const view_mesh_first = 16
pub const view_mesh_storage = 16 // the `Mesh` storage buffer
pub const view_mesh_last = 19
pub const view_material_first = 20
pub const view_material_last = 31

// Sampler slots.
pub const sampler_group0_first = 0
pub const sampler_group0_last = 5
pub const sampler_material_first = 6
pub const sampler_material_last = 11

// SlotKind is a sokol slot namespace.
pub enum SlotKind {
	uniform_block
	view
	sampler
}

// SlotRange is an inclusive range of slots.
pub struct SlotRange {
pub:
	first int
	last  int
}

// slot_range returns the primary contiguous range of Bevy bind group `group`
// (0 view, 2 mesh, 3 material) for a slot kind; none when no range is assigned.
// Group0's additional stage-specific view mirror (ub_view_fragment) and physical
// lighting block6 are explicit bindings, not part of its legacy 0..1 range.
pub fn slot_range(group int, kind SlotKind) ?SlotRange {
	r := match kind {
		.uniform_block {
			match group {
				0 { SlotRange{0, 1} }
				2 { SlotRange{2, 2} }
				3 { SlotRange{3, 5} }
				else { SlotRange{-1, -1} }
			}
		}
		.view {
			match group {
				0 { SlotRange{0, 15} }
				2 { SlotRange{16, 19} }
				3 { SlotRange{20, 31} }
				else { SlotRange{-1, -1} }
			}
		}
		.sampler {
			match group {
				0 { SlotRange{0, 5} }
				3 { SlotRange{6, 11} }
				else { SlotRange{-1, -1} }
			}
		}
	}
	if r.first < 0 {
		return none
	}
	return r
}

// check_slots reports bindings of a compiled variant that fall outside
// sokol's limits.
pub fn check_slots(v &ShaderVariant) ! {
	for u in v.uniform_blocks {
		if u.slot < 0 || u.slot > 7 {
			return error('${v.module}: uniform block `${u.struct_name}` in slot ${u.slot} (sokol has 0-7)')
		}
	}
	for w in v.views {
		if w.slot < 0 || w.slot > 31 {
			return error('${v.module}: view `${w.name}` in slot ${w.slot} (sokol has 0-31)')
		}
	}
	for s in v.samplers {
		if s.slot < 0 || s.slot > 11 {
			return error('${v.module}: sampler `${s.name}` in slot ${s.slot} (sokol has 0-11)')
		}
	}
}
