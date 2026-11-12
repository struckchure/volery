// volery.ecs: Bevy 0.20.1's `bevy_ecs` (spec: docs/phases/phase-02-ecs-core-and-headless-app.md).
//
// This file: `Entity`, `EntityIndex` and `EntityGeneration`, with Bevy's bit
// layout (bevy_ecs/src/entity/mod.rs:140-560).
module ecs

// EntityIndex is the slot part of an `Entity`. Bevy stores it as a
// `NonMaxU32`, which keeps the bitwise NOT of the value so that `u32` max is
// unrepresentable (entity/mod.rs:151). `bits` holds that inverted value, so
// `Entity.to_bits` matches Bevy's and entities order by descending index
// within a generation.
pub struct EntityIndex {
	bits u32
}

// entity_index_placeholder is the index of `entity_placeholder` (u32 max).
pub const entity_index_placeholder = EntityIndex{
	bits: 0
}

// EntityIndex.from_raw_u32 returns the index for `index`, or none for u32 max.
pub fn EntityIndex.from_raw_u32(index u32) ?EntityIndex {
	if index == max_u32 {
		return none
	}
	return EntityIndex{
		bits: ~index
	}
}

// EntityIndex.from_bits rebuilds an index from `to_bits`. It panics on
// invalid bits (zero), as Bevy does.
pub fn EntityIndex.from_bits(bits u32) EntityIndex {
	return EntityIndex.try_from_bits(bits) or {
		panic('Attempted to initialize invalid bits as an entity index')
	}
}

// EntityIndex.try_from_bits rebuilds an index from `to_bits`, or none for
// zero.
pub fn EntityIndex.try_from_bits(bits u32) ?EntityIndex {
	if bits == 0 {
		return none
	}
	return EntityIndex{
		bits: bits
	}
}

// index returns the slot number.
pub fn (i EntityIndex) index() u32 {
	return ~i.bits
}

// to_bits returns the stored (inverted) representation.
pub fn (i EntityIndex) to_bits() u32 {
	return i.bits
}

// str prints the slot number.
pub fn (i EntityIndex) str() string {
	return i.index().str()
}

// EntityGeneration counts how many times an index has been reused
// (entity/mod.rs:252). Comparisons between generations are approximate,
// because generations wrap.
pub struct EntityGeneration {
	bits u32
}

// entity_generation_first is the generation of an index never freed.
pub const entity_generation_first = EntityGeneration{
	bits: 0
}

// entity_generation_diff_max is the largest difference `cmp_approx` treats
// as "newer" (Bevy's `EntityGeneration::DIFF_MAX`).
pub const entity_generation_diff_max = u32(1) << 31

// EntityGeneration.from_bits builds a generation from its raw value.
pub fn EntityGeneration.from_bits(bits u32) EntityGeneration {
	return EntityGeneration{
		bits: bits
	}
}

// to_bits returns the raw value.
pub fn (g EntityGeneration) to_bits() u32 {
	return g.bits
}

// after_versions returns the generation `versions` reuses later, wrapping.
pub fn (g EntityGeneration) after_versions(versions u32) EntityGeneration {
	return EntityGeneration{
		bits: g.bits + versions
	}
}

// after_versions_and_could_alias is `after_versions`, plus whether the
// generation wrapped (so an old `Entity` could alias the new one).
pub fn (g EntityGeneration) after_versions_and_could_alias(versions u32) (EntityGeneration, bool) {
	next := g.bits + versions
	return EntityGeneration{
		bits: next
	}, next < g.bits
}

// Ordering is the result of an approximate comparison.
pub enum Ordering {
	less
	equal
	greater
}

// cmp_approx compares two generations allowing for wraparound: `g` is
// greater when it is less than `diff_max` versions after `other`
// (entity/mod.rs:327).
pub fn (g EntityGeneration) cmp_approx(other EntityGeneration) Ordering {
	diff := g.bits - other.bits
	if diff == 0 {
		return .equal
	}
	if diff < entity_generation_diff_max {
		return .greater
	}
	return .less
}

// str prints the raw value.
pub fn (g EntityGeneration) str() string {
	return g.bits.str()
}

// Entity identifies an entity: an index plus the generation of that index
// (entity/mod.rs:424). It is the size of a `u64`; `to_bits` puts the
// generation in the high half, so entities order by generation, then by
// descending index.
pub struct Entity {
	index      EntityIndex
	generation EntityGeneration
}

// entity_placeholder is an entity that is never spawned, for initialising
// fields before the real entity is known. It prints as `PLACEHOLDER`.
pub const entity_placeholder = Entity{
	index:      entity_index_placeholder
	generation: entity_generation_first
}

// Entity.from_index_and_generation builds an entity from its parts.
pub fn Entity.from_index_and_generation(index EntityIndex, generation EntityGeneration) Entity {
	return Entity{
		index:      index
		generation: generation
	}
}

// Entity.from_index builds the first-generation entity for `index`.
pub fn Entity.from_index(index EntityIndex) Entity {
	return Entity{
		index:      index
		generation: entity_generation_first
	}
}

// Entity.from_raw_u32 builds the first-generation entity for slot `index`,
// or none for u32 max.
pub fn Entity.from_raw_u32(index u32) ?Entity {
	return Entity.from_index(EntityIndex.from_raw_u32(index)?)
}

// Entity.from_bits rebuilds an entity from `to_bits`; it panics on invalid
// bits, as Bevy does.
pub fn Entity.from_bits(bits u64) Entity {
	return Entity.try_from_bits(bits) or {
		panic('Attempted to initialize invalid bits as an entity')
	}
}

// Entity.try_from_bits rebuilds an entity from `to_bits`, or none when the
// index half is invalid.
pub fn Entity.try_from_bits(bits u64) ?Entity {
	return Entity{
		index:      EntityIndex.try_from_bits(u32(bits))?
		generation: EntityGeneration.from_bits(u32(bits >> 32))
	}
}

// to_bits packs the entity into a `u64`: index bits low, generation high.
pub fn (e Entity) to_bits() u64 {
	return u64(e.index.bits) | (u64(e.generation.bits) << 32)
}

// index returns the entity's index.
pub fn (e Entity) index() EntityIndex {
	return e.index
}

// index_u32 returns the entity's slot number.
pub fn (e Entity) index_u32() u32 {
	return e.index.index()
}

// generation returns the entity's generation.
pub fn (e Entity) generation() EntityGeneration {
	return e.generation
}

// == compares the packed bits.
pub fn (a Entity) == (b Entity) bool {
	return a.to_bits() == b.to_bits()
}

// < orders by the packed bits: generation first, then descending index.
pub fn (a Entity) < (b Entity) bool {
	return a.to_bits() < b.to_bits()
}

// str prints `<index>v<generation>` (`42v0`), or `PLACEHOLDER`.
pub fn (e Entity) str() string {
	if e == entity_placeholder {
		return 'PLACEHOLDER'
	}
	return '${e.index_u32()}v${e.generation.bits}'
}
