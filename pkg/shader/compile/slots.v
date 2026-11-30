module compile

import volery.internal.glslang

// Backend bind slots for one stage, allocated from glslang's live bindings
// the way sokol-shdc does (sokol-tools 8ddcfe3 src/shdc/types/
// bind_slot_map.h). The sokol slot of a resource is its GLSL `binding`.

const max_uniform_blocks = 8

const max_views = 32

const max_samplers = 12

struct BindSlot {
mut:
	kind      glslang.BindingKind
	name      string
	readonly  bool
	writeonly bool
	used      bool
	// backend slots, -1 when not allocated
	glsl_binding_n    int = -1
	hlsl_register_b_n int = -1
	hlsl_register_t_n int = -1
	hlsl_register_u_n int = -1
	hlsl_register_s_n int = -1
	msl_buffer_n      int = -1
	msl_texture_n     int = -1
	msl_sampler_n     int = -1
}

struct BindSlotMap {
mut:
	uniform_blocks [max_uniform_blocks]BindSlot
	views          [max_views]BindSlot
	samplers       [max_samplers]BindSlot
}

// new_bind_slot_map adds every binding (BindSlotMap::add) and allocates
// the backend slots (BindSlotMap::allocate_backend_slots).
fn new_bind_slot_map(bindings []glslang.Binding, stage SnippetKind, max_fs_output_location int) !BindSlotMap {
	mut m := BindSlotMap{}
	for b in bindings {
		slot := BindSlot{
			kind:      b.kind
			name:      b.name
			readonly:  b.readonly
			writeonly: b.writeonly
			used:      true
		}
		match b.kind {
			.uniform_block {
				if b.binding < 0 || b.binding >= max_uniform_blocks {
					return error('Uniform block ${b.name} binding ${b.binding} out of range (must be 0..${max_uniform_blocks - 1})')
				}
				if m.uniform_blocks[b.binding].used {
					return error("Uniform blocks ${b.name} and ${m.uniform_blocks[b.binding].name} can't have the same binding ${b.binding}")
				}
				m.uniform_blocks[b.binding] = slot
			}
			.sampler {
				if b.binding < 0 || b.binding >= max_samplers {
					return error('Sampler ${b.name} binding ${b.binding} out of range (must be 0..${max_samplers - 1})')
				}
				if m.samplers[b.binding].used {
					return error("Samplers ${b.name} and ${m.samplers[b.binding].name} can't have the same binding ${b.binding}")
				}
				m.samplers[b.binding] = slot
			}
			else {
				if b.binding < 0 || b.binding >= max_views {
					return error('Resource ${b.name} binding ${b.binding} out of range (must be 0..${max_views - 1})')
				}
				if m.views[b.binding].used {
					return error("Resources ${b.name} and ${m.views[b.binding].name} can't have the same binding ${b.binding}")
				}
				m.views[b.binding] = slot
			}
		}
	}
	for i in 0 .. max_uniform_blocks {
		if m.uniform_blocks[i].used {
			m.uniform_blocks[i].hlsl_register_b_n = i
			m.uniform_blocks[i].msl_buffer_n = i
		}
	}
	mut hlsl_t := 0
	// The HLSL UAV registers of writable storage buffers on the fragment
	// stage must not collide with the colour render targets.
	mut hlsl_u := if stage == .fragment { max_fs_output_location + 1 } else { 0 }
	mut msl_buffer := max_uniform_blocks
	mut msl_texture := 0
	mut glsl_image := 0
	for i in 0 .. max_views {
		if !m.views[i].used {
			continue
		}
		match m.views[i].kind {
			.texture {
				m.views[i].hlsl_register_t_n = hlsl_t
				hlsl_t++
				m.views[i].msl_texture_n = msl_texture
				msl_texture++
			}
			.storage_buffer {
				if m.views[i].readonly {
					m.views[i].hlsl_register_t_n = hlsl_t
					hlsl_t++
				} else {
					m.views[i].hlsl_register_u_n = hlsl_u
					hlsl_u++
				}
				m.views[i].msl_buffer_n = msl_buffer
				msl_buffer++
				// GL storage buffers share one binding space across
				// stages: the sokol slot is the GL binding.
				m.views[i].glsl_binding_n = i
			}
			.storage_image {
				m.views[i].hlsl_register_u_n = hlsl_u
				hlsl_u++
				m.views[i].msl_texture_n = msl_texture
				msl_texture++
				m.views[i].glsl_binding_n = glsl_image
				glsl_image++
			}
			else {}
		}
	}
	for i in 0 .. max_samplers {
		if m.samplers[i].used {
			m.samplers[i].hlsl_register_s_n = i
			m.samplers[i].msl_sampler_n = i
		}
	}
	return m
}

fn (m &BindSlotMap) uniform_block_index(name string) int {
	for i in 0 .. max_uniform_blocks {
		if m.uniform_blocks[i].used && m.uniform_blocks[i].name == name {
			return i
		}
	}
	return -1
}

fn (m &BindSlotMap) view_index(name string) int {
	for i in 0 .. max_views {
		if m.views[i].used && m.views[i].name == name {
			return i
		}
	}
	return -1
}

fn (m &BindSlotMap) sampler_index(name string) int {
	for i in 0 .. max_samplers {
		if m.samplers[i].used && m.samplers[i].name == name {
			return i
		}
	}
	return -1
}
