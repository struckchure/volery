module render

import math as vmath
import volery.pkg.ecs

// GpuComponentArray packs per-instance component data into a dense array
// for a shader buffer, with an entity ↔ tag (index) map (Bevy's
// `GpuComponentArray<C>` from `gpu_component_array_buffer.rs`). Removal
// swaps the last element into the hole and reports the entity whose tag
// changed. The main-world plugin that keeps it in sync and the
// `ShaderBuffer` asset it writes to come with storage buffers
// (benchmark.md); this is the data structure and its tests.
pub struct GpuComponentArray[O] {
mut:
	entity_to_tag map[u64]u32
	tag_to_entity []ecs.Entity
pub mut:
	// data is the buffer's contents; its length is the buffer size in
	// elements, grown by `round_buffer_size_up`.
	data []O
}

// buffer_allocation_growth_factor: buffer sizes round up to a power of it.
const buffer_allocation_growth_factor = 1.5

// round_buffer_size_up rounds a size up to the nearest power of 1.5, to
// amortise growth.
pub fn round_buffer_size_up(original_size int) int {
	if original_size <= 1 {
		return 1
	}
	exponent := vmath.ceil(vmath.log(f64(original_size)) / vmath.log(buffer_allocation_growth_factor))
	return int(vmath.pow(buffer_allocation_growth_factor, exponent))
}

// len returns the number of entities in the array.
pub fn (a &GpuComponentArray[O]) len() int {
	return a.tag_to_entity.len
}

// is_empty reports whether the array has no entities.
pub fn (a &GpuComponentArray[O]) is_empty() bool {
	return a.tag_to_entity.len == 0
}

// tag returns the tag (index) of an entity.
pub fn (a &GpuComponentArray[O]) tag(e ecs.Entity) ?u32 {
	return a.entity_to_tag[e.to_bits()] or { return none }
}

// entity returns the entity with tag `tag`.
pub fn (a &GpuComponentArray[O]) entity(tag u32) ?ecs.Entity {
	if int(tag) >= a.tag_to_entity.len {
		return none
	}
	return a.tag_to_entity[int(tag)]
}

// push appends an entity's data; the entity must not be present yet.
pub fn (mut a GpuComponentArray[O]) push(e ecs.Entity, value O) {
	tag := u32(a.tag_to_entity.len)
	needed := int(tag) + 1
	if needed > a.data.len {
		a.data << []O{len: round_buffer_size_up(needed) - a.data.len}
	}
	a.data[int(tag)] = value
	assert e.to_bits() !in a.entity_to_tag
	a.entity_to_tag[e.to_bits()] = tag
	a.tag_to_entity << e
}

// get returns the data of tag `tag`.
pub fn (a &GpuComponentArray[O]) get(tag u32) O {
	return a.data[int(tag)]
}

// set overwrites the data of tag `tag`.
pub fn (mut a GpuComponentArray[O]) set(tag u32, value O) {
	a.data[int(tag)] = value
}

// remove removes an entity's data, moving the last element into its slot;
// it returns the moved entity and its new tag, or none when the removed
// entity was last.
pub fn (mut a GpuComponentArray[O]) remove(e ecs.Entity) ?(ecs.Entity, u32) {
	assert a.tag_to_entity.len > 0
	displaced_tag := u32(a.tag_to_entity.len - 1)
	displaced_data := a.data[int(displaced_tag)]
	displaced_entity := a.tag_to_entity[int(displaced_tag)]
	tag := a.entity_to_tag[e.to_bits()] or { panic('render: entity ${e} is not in the array') }
	a.entity_to_tag.delete(e.to_bits())
	a.tag_to_entity[int(tag)] = displaced_entity
	a.tag_to_entity.delete_last()
	if tag == displaced_tag {
		return none
	}
	a.entity_to_tag[displaced_entity.to_bits()] = tag
	a.data[int(tag)] = displaced_data
	return displaced_entity, tag
}
