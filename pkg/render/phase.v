module render

import math as vmath
import volery.pkg.ecs

// Retained render phases (Bevy's `render_phase/mod.rs`). Bevy has a trait
// per phase item with associated key types; Volery has one plain
// `PhaseItem` struct and packed `u64` keys, and phases are selected by id
// (`RenderPhases`). Bins, sorted items and their order persist between
// frames: only entities that changed are removed and re-added (see
// `DirtySpecializations`), and binned order is re-sorted only when bins
// come or go. Sorting is a radix sort on the keys.

// DrawFunctionId names a draw function of a phase.
pub type DrawFunctionId = u16

// ViewKey identifies a view's phases (Bevy's `RetainedViewEntity`): the
// view's main entity bits, or a packed key for sub-views (lights, cascade
// faces).
pub type ViewKey = u64

// no_extra_index marks a phase item without a dynamic offset.
pub const no_extra_index = u32(0xffff_ffff)

// PhaseItem is an item to draw (Bevy's `PhaseItem` implementors, one
// struct for every phase). `batch_start`..`batch_end` is the instance
// range; `extra_index` is the uniform batch on the uniform-batch path
// (Bevy's `PhaseItemExtraIndex::DynamicOffset`), else `no_extra_index`.
pub struct PhaseItem {
pub mut:
	entity      ecs.Entity
	main_entity ecs.Entity
	pipeline    CachedRenderPipelineId
	draw_fn     DrawFunctionId
	batch_start u32
	batch_end   u32 = 1
	extra_index u32 = 0xffff_ffff
	// sort_key orders sorted phases (ascending); binned phases leave it 0.
	sort_key u64
}

// batch_len returns the number of instances the item draws.
@[inline]
pub fn (i &PhaseItem) batch_len() u32 {
	return if i.batch_end > i.batch_start { i.batch_end - i.batch_start } else { 0 }
}

// pack_batch_set_key packs a binned item's batch set key: pipeline (16
// bits), draw function (8), material slot (16), vertex and index slab (8
// each); the low 8 bits are reserved (the phase keeps the bin's type
// there). Keys sort by pipeline first, so sorted bins minimise state
// changes.
pub fn pack_batch_set_key(pipeline CachedRenderPipelineId, draw_fn DrawFunctionId, material_slot u16, vb_slab u8, ib_slab u8) u64 {
	assert u32(pipeline) <= 0xffff, 'render: pipeline id ${pipeline} does not fit a batch set key'
	assert u16(draw_fn) <= 0xff, 'render: draw function id ${draw_fn} does not fit a batch set key'
	return (u64(pipeline) << 48) | (u64(draw_fn) << 40) | (u64(material_slot) << 24) | (u64(vb_slab) << 16) | (u64(ib_slab) << 8)
}

// batch_set_key_pipeline returns the pipeline of a packed batch set key.
@[inline]
pub fn batch_set_key_pipeline(k u64) CachedRenderPipelineId {
	return CachedRenderPipelineId(u32(k >> 48))
}

// batch_set_key_draw_fn returns the draw function of a packed batch set key.
@[inline]
pub fn batch_set_key_draw_fn(k u64) DrawFunctionId {
	return DrawFunctionId(u16((k >> 40) & 0xff))
}

// batch_set_key_material_slot returns the material slot of a packed key.
@[inline]
pub fn batch_set_key_material_slot(k u64) u16 {
	return u16((k >> 24) & 0xffff)
}

// f32_sort_key maps a float to a `u32` with the same order (negative
// values first), for sort keys from distances.
@[inline]
pub fn f32_sort_key(f f32) u32 {
	b := vmath.f32_bits(f)
	return if b & 0x8000_0000 != 0 { ~b } else { b | 0x8000_0000 }
}

// radix_sort_by_key sorts `vals` by `keys` (both permuted), stable, with
// an LSD radix sort on bytes; passes whose byte is the same in every key
// are skipped.
pub fn radix_sort_by_key(mut keys []u64, mut vals []u32) {
	n := keys.len
	if n < 2 {
		return
	}
	mut tk := []u64{len: n}
	mut tv := []u32{len: n}
	mut diff := u64(0)
	k0 := keys[0]
	for k in keys {
		diff |= k ^ k0
	}
	for pass in 0 .. 8 {
		shift := u64(pass * 8)
		if (diff >> shift) & 0xff == 0 {
			continue
		}
		mut count := [257]int{}
		for k in keys {
			count[int((k >> shift) & 0xff) + 1]++
		}
		for i in 0 .. 256 {
			count[i + 1] += count[i]
		}
		for i in 0 .. n {
			b := int((keys[i] >> shift) & 0xff)
			dst := count[b]
			count[b]++
			tk[dst] = keys[i]
			tv[dst] = vals[i]
		}
		unsafe {
			vmemcpy(keys.data, tk.data, n * int(sizeof(u64)))
			vmemcpy(vals.data, tv.data, n * int(sizeof(u32)))
		}
	}
}

// BinnedRenderPhaseType says how a binned entity is drawn (Bevy's
// `BinnedRenderPhaseType`). Without GPU preprocessing, multidrawable
// meshes are drawn as batchable ones.
pub enum BinnedRenderPhaseType {
	multidrawable_mesh
	batchable_mesh
	unbatchable_mesh
	non_mesh
}

struct RenderBin {
mut:
	batch_set_key u64
	bin_key       u64
	kind          BinnedRenderPhaseType
	live          bool
	main_entities []ecs.Entity
	entities      []ecs.Entity // render entities, parallel to main_entities
	input_indices []u32        // parallel input uniform indices
}

struct CachedBinnedEntity {
	bin  u32
	slot u32
}

// BinnedBatch is one draw of a binned phase: a bin's instances (or one
// entity of an unbatchable bin) and their instance range.
pub struct BinnedBatch {
pub:
	bin            u32
	entity         ecs.Entity
	main_entity    ecs.Entity
	instance_start u32
	instance_end   u32
	extra_index    u32 = 0xffff_ffff
}

// BinnedRenderPhase is a retained phase whose items are grouped into bins
// by `(batch_set_key, bin_key)` (Bevy's `BinnedRenderPhase`); the keys,
// not the items, are sorted.
pub struct BinnedRenderPhase {
mut:
	bins       []RenderBin
	free_bins  []u32
	bin_lookup map[u64]map[u64]u32 // batch set key | type → bin key → bin
	cached     map[u64]CachedBinnedEntity
	order      [4][]u32 // live bins per phase type, sorted by keys
	order_ok   bool
pub mut:
	// batches are this frame's draws, written by batching.
	batches []BinnedBatch
}

// lookup_key separates bins of different types under the same keys.
@[inline]
fn lookup_key(batch_set_key u64, kind BinnedRenderPhaseType) u64 {
	return batch_set_key | u64(kind)
}

fn (mut p BinnedRenderPhase) bin_index(batch_set_key u64, bin_key u64, kind BinnedRenderPhaseType) u32 {
	lk := lookup_key(batch_set_key, kind)
	if lk in p.bin_lookup {
		if i := p.bin_lookup[lk][bin_key] {
			return i
		}
	} else {
		p.bin_lookup[lk] = map[u64]u32{}
	}
	mut i := u32(0)
	if p.free_bins.len > 0 {
		i = p.free_bins.pop()
		p.bins[int(i)] = RenderBin{
			batch_set_key: batch_set_key
			bin_key:       bin_key
			kind:          kind
			live:          true
		}
	} else {
		i = u32(p.bins.len)
		p.bins << RenderBin{
			batch_set_key: batch_set_key
			bin_key:       bin_key
			kind:          kind
			live:          true
		}
	}
	p.bin_lookup[lk][bin_key] = i
	p.order_ok = false
	return i
}

// add bins an entity (Bevy's `BinnedRenderPhase::add`). An entity already
// binned under other keys moves; under the same keys only its render
// entity and input index are updated.
pub fn (mut p BinnedRenderPhase) add(batch_set_key u64, bin_key u64, entity ecs.Entity, main_entity ecs.Entity, input_index u32, phase_type BinnedRenderPhaseType) {
	assert batch_set_key & 0xff == 0, 'render: the low 8 bits of a batch set key are reserved'
	kind := if phase_type == .multidrawable_mesh {
		BinnedRenderPhaseType.batchable_mesh
	} else {
		phase_type
	}
	mk := main_entity.to_bits()
	if c := p.cached[mk] {
		b := &p.bins[int(c.bin)]
		if b.batch_set_key == batch_set_key && b.bin_key == bin_key && b.kind == kind {
			p.bins[int(c.bin)].entities[int(c.slot)] = entity
			p.bins[int(c.bin)].input_indices[int(c.slot)] = input_index
			return
		}
		p.remove(main_entity)
	}
	bi := p.bin_index(batch_set_key, bin_key, kind)
	mut b := &p.bins[int(bi)]
	slot := u32(b.main_entities.len)
	b.main_entities << main_entity
	b.entities << entity
	b.input_indices << input_index
	p.cached[mk] = CachedBinnedEntity{bi, slot}
}

// remove unbins an entity; a bin left empty is removed (Bevy's
// `BinnedRenderPhase::remove`).
pub fn (mut p BinnedRenderPhase) remove(main_entity ecs.Entity) {
	mk := main_entity.to_bits()
	c := p.cached[mk] or { return }
	p.cached.delete(mk)
	mut b := &p.bins[int(c.bin)]
	last := b.main_entities.len - 1
	s := int(c.slot)
	if s != last {
		moved := b.main_entities[last]
		b.main_entities[s] = moved
		b.entities[s] = b.entities[last]
		b.input_indices[s] = b.input_indices[last]
		p.cached[moved.to_bits()] = CachedBinnedEntity{c.bin, c.slot}
	}
	b.main_entities.delete_last()
	b.entities.delete_last()
	b.input_indices.delete_last()
	if b.main_entities.len == 0 {
		b.live = false
		lk := lookup_key(b.batch_set_key, b.kind)
		p.bin_lookup[lk].delete(b.bin_key)
		if p.bin_lookup[lk].len == 0 {
			p.bin_lookup.delete(lk)
		}
		p.free_bins << c.bin
		p.order_ok = false
	}
}

// contains reports whether an entity is binned.
pub fn (p &BinnedRenderPhase) contains(main_entity ecs.Entity) bool {
	return main_entity.to_bits() in p.cached
}

// entity_count returns the number of binned entities.
pub fn (p &BinnedRenderPhase) entity_count() int {
	return p.cached.len
}

// bin_count returns the number of live bins.
pub fn (p &BinnedRenderPhase) bin_count() int {
	return p.bins.len - p.free_bins.len
}

// bin_of returns the keys of the bin holding an entity.
pub fn (p &BinnedRenderPhase) bin_of(main_entity ecs.Entity) ?(u64, u64) {
	c := p.cached[main_entity.to_bits()] or { return none }
	b := &p.bins[int(c.bin)]
	return b.batch_set_key, b.bin_key
}

// bin_entities returns the main entities in the bin with these keys and
// type.
pub fn (p &BinnedRenderPhase) bin_entities(batch_set_key u64, bin_key u64, kind BinnedRenderPhaseType) []ecs.Entity {
	lk := lookup_key(batch_set_key, kind)
	if lk !in p.bin_lookup {
		return []
	}
	i := p.bin_lookup[lk][bin_key] or { return [] }
	return p.bins[int(i)].main_entities
}

// sort orders the live bins by `(batch_set_key, bin_key)` (Bevy's
// `sort_binned_render_phase`); it does nothing while no bin came or went.
pub fn (mut p BinnedRenderPhase) sort() {
	if p.order_ok {
		return
	}
	for k in 0 .. 4 {
		p.order[k].clear()
	}
	for i, b in p.bins {
		if b.live {
			p.order[int(b.kind)] << u32(i)
		}
	}
	for k in 0 .. 4 {
		n := p.order[k].len
		if n < 2 {
			continue
		}
		mut keys := []u64{len: n}
		for j in 0 .. n {
			keys[j] = p.bins[int(p.order[k][j])].bin_key
		}
		radix_sort_by_key(mut keys, mut p.order[k])
		for j in 0 .. n {
			keys[j] = p.bins[int(p.order[k][j])].batch_set_key
		}
		radix_sort_by_key(mut keys, mut p.order[k])
	}
	p.order_ok = true
}

// sorted_bins returns the live bins of a phase type in key order (valid
// after `sort`).
pub fn (p &BinnedRenderPhase) sorted_bins(kind BinnedRenderPhaseType) []u32 {
	return p.order[int(kind)]
}

// bin_keys returns the keys of bin `bin`.
pub fn (p &BinnedRenderPhase) bin_keys(bin u32) (u64, u64) {
	b := &p.bins[int(bin)]
	return b.batch_set_key, b.bin_key
}

// prepare_for_new_frame drops last frame's draws; bins stay (Bevy's
// `prepare_for_new_frame`).
pub fn (mut p BinnedRenderPhase) prepare_for_new_frame() {
	p.batches.clear()
}

// clear removes every bin.
pub fn (mut p BinnedRenderPhase) clear() {
	p.bins.clear()
	p.free_bins.clear()
	p.bin_lookup.clear()
	p.cached.clear()
	p.batches.clear()
	p.order_ok = false
}

// item returns the phase item of a batch: pipeline and draw function come
// from the bin's packed batch set key.
pub fn (p &BinnedRenderPhase) item(b &BinnedBatch) PhaseItem {
	k := p.bins[int(b.bin)].batch_set_key
	return PhaseItem{
		entity:      b.entity
		main_entity: b.main_entity
		pipeline:    batch_set_key_pipeline(k)
		draw_fn:     batch_set_key_draw_fn(k)
		batch_start: b.instance_start
		batch_end:   b.instance_end
		extra_index: b.extra_index
	}
}

// SortedRenderPhase is a retained phase drawn in `sort_key` order (Bevy's
// `SortedRenderPhase`), for transparent items. Retained items stay until
// removed; transient items are dropped by `prepare_for_new_frame`.
pub struct SortedRenderPhase {
mut:
	index     map[u64]u32 // main entity bits → item
	transient []ecs.Entity
pub mut:
	items []PhaseItem
	// order holds item indices in draw order (valid after `sort`).
	order []u32
}

// add_retained adds an item that stays until removed; an item for the
// same main entity is replaced.
pub fn (mut p SortedRenderPhase) add_retained(item PhaseItem) {
	k := item.main_entity.to_bits()
	if i := p.index[k] {
		p.items[int(i)] = item
		return
	}
	p.index[k] = u32(p.items.len)
	p.items << item
}

// add_transient adds an item for this frame only.
pub fn (mut p SortedRenderPhase) add_transient(item PhaseItem) {
	p.add_retained(item)
	p.transient << item.main_entity
}

// remove removes the item of `main_entity`.
pub fn (mut p SortedRenderPhase) remove(main_entity ecs.Entity) {
	k := main_entity.to_bits()
	i := p.index[k] or { return }
	p.index.delete(k)
	last := p.items.len - 1
	if int(i) != last {
		p.items[int(i)] = p.items[last]
		p.index[p.items[int(i)].main_entity.to_bits()] = i
	}
	p.items.delete_last()
}

// get returns the item of `main_entity`.
pub fn (mut p SortedRenderPhase) get(main_entity ecs.Entity) ?&PhaseItem {
	i := p.index[main_entity.to_bits()] or { return none }
	return &p.items[int(i)]
}

// contains reports whether `main_entity` has an item.
pub fn (p &SortedRenderPhase) contains(main_entity ecs.Entity) bool {
	return main_entity.to_bits() in p.index
}

// len returns the number of items.
pub fn (p &SortedRenderPhase) len() int {
	return p.items.len
}

// clear removes every item.
pub fn (mut p SortedRenderPhase) clear() {
	p.items.clear()
	p.index.clear()
	p.transient.clear()
	p.order.clear()
}

// prepare_for_new_frame drops the transient items.
pub fn (mut p SortedRenderPhase) prepare_for_new_frame() {
	for e in p.transient {
		p.remove(e)
	}
	p.transient.clear()
}

// sort orders the items by `sort_key`, stable (Bevy's `sort_phase_system`;
// keys are recalculated by the phase's owner before, as Bevy's
// `recalculate_sort_keys`).
pub fn (mut p SortedRenderPhase) sort() {
	n := p.items.len
	p.order = []u32{len: n, init: u32(index)}
	if n < 2 {
		return
	}
	mut keys := []u64{len: n}
	for i, it in p.items {
		keys[i] = it.sort_key
	}
	radix_sort_by_key(mut keys, mut p.order)
}

// ViewBinnedRenderPhases holds one binned phase per view and the phase's
// draw functions (Bevy's `ViewBinnedRenderPhases<P>` and
// `DrawFunctions<P>`).
@[heap]
pub struct ViewBinnedRenderPhases {
pub:
	name string
pub mut:
	views          map[u64]&BinnedRenderPhase
	draw_functions DrawFunctions
}

// prepare_for_new_frame creates the view's phase or drops its last-frame
// draws.
pub fn (mut v ViewBinnedRenderPhases) prepare_for_new_frame(view ViewKey) {
	if mut p := v.views[u64(view)] {
		p.prepare_for_new_frame()
	} else {
		v.views[u64(view)] = &BinnedRenderPhase{}
	}
}

// get returns the phase of a view.
pub fn (v &ViewBinnedRenderPhases) get(view ViewKey) ?&BinnedRenderPhase {
	return v.views[u64(view)] or { return none }
}

// retain drops the phases of views not in `live`.
pub fn (mut v ViewBinnedRenderPhases) retain(live []ViewKey) {
	mut dead := []u64{}
	for k, _ in v.views {
		if ViewKey(k) !in live {
			dead << k
		}
	}
	for k in dead {
		v.views.delete(k)
	}
}

// ViewSortedRenderPhases holds one sorted phase per view and the phase's
// draw functions (Bevy's `ViewSortedRenderPhases<P>`).
@[heap]
pub struct ViewSortedRenderPhases {
pub:
	name string
pub mut:
	views          map[u64]&SortedRenderPhase
	draw_functions DrawFunctions
}

// prepare_for_new_frame creates the view's phase or drops its transient
// items.
pub fn (mut v ViewSortedRenderPhases) prepare_for_new_frame(view ViewKey) {
	if mut p := v.views[u64(view)] {
		p.prepare_for_new_frame()
	} else {
		v.views[u64(view)] = &SortedRenderPhase{}
	}
}

// get returns the phase of a view.
pub fn (v &ViewSortedRenderPhases) get(view ViewKey) ?&SortedRenderPhase {
	return v.views[u64(view)] or { return none }
}

// retain drops the phases of views not in `live`.
pub fn (mut v ViewSortedRenderPhases) retain(live []ViewKey) {
	mut dead := []u64{}
	for k, _ in v.views {
		if ViewKey(k) !in live {
			dead << k
		}
	}
	for k in dead {
		v.views.delete(k)
	}
}

// DirtySpecializations lists the renderables and views whose pipelines
// must be re-specialised this frame (Bevy's `DirtySpecializations`). It is
// filled during extract and cleared after the frame. Entities are main
// entities.
pub struct DirtySpecializations {
mut:
	changed map[u64]ecs.Entity
	removed map[u64]ecs.Entity
	views   map[u64]bool
}

// mark_changed asks for an entity's re-specialisation.
pub fn (mut d DirtySpecializations) mark_changed(main_entity ecs.Entity) {
	d.changed[main_entity.to_bits()] = main_entity
}

// mark_removed asks for an entity's removal from phases.
pub fn (mut d DirtySpecializations) mark_removed(main_entity ecs.Entity) {
	d.removed[main_entity.to_bits()] = main_entity
}

// mark_view asks for every entity of a view to be re-specialised.
pub fn (mut d DirtySpecializations) mark_view(view ViewKey) {
	d.views[u64(view)] = true
}

// is_changed reports whether an entity must be re-specialised.
pub fn (d &DirtySpecializations) is_changed(main_entity ecs.Entity) bool {
	return main_entity.to_bits() in d.changed
}

// must_wipe_specializations_for_view reports whether a view changed so
// that all its entities must be re-specialised.
pub fn (d &DirtySpecializations) must_wipe_specializations_for_view(view ViewKey) bool {
	return u64(view) in d.views
}

// clear empties the lists (Bevy's `clear_dirty_specializations`).
pub fn (mut d DirtySpecializations) clear() {
	d.changed.clear()
	d.removed.clear()
	d.views.clear()
}

// expire_views forgets views not in `live` (Bevy's
// `expire_specializations_for_views`).
pub fn (mut d DirtySpecializations) expire_views(live []ViewKey) {
	mut dead := []u64{}
	for k, _ in d.views {
		if ViewKey(k) !in live {
			dead << k
		}
	}
	for k in dead {
		d.views.delete(k)
	}
}

// to_despecialize returns the entities whose specialisations must be
// cleared: changed and removed ones.
pub fn (d &DirtySpecializations) to_despecialize() []ecs.Entity {
	mut out := []ecs.Entity{cap: d.changed.len + d.removed.len}
	for _, e in d.changed {
		out << e
	}
	for k, e in d.removed {
		if k !in d.changed {
			out << e
		}
	}
	return out
}

// to_dequeue returns the entities to remove from a view's phases: those
// that became invisible (`removed_visible`), and the changed and removed
// ones, or every visible entity when the view itself changed.
pub fn (d &DirtySpecializations) to_dequeue(view ViewKey, removed_visible []ecs.Entity, visible []ecs.Entity) []ecs.Entity {
	mut out := removed_visible.clone()
	if d.must_wipe_specializations_for_view(view) {
		out << visible
		return out
	}
	out << d.to_despecialize()
	return out
}

// to_queue returns the entities to specialise and queue in a view, each
// once: newly visible ones (`added_visible`), changed ones that are
// visible, and last frame's pending ones (whose pipeline or assets were
// not ready); every visible entity when the view itself changed.
pub fn (d &DirtySpecializations) to_queue(view ViewKey, added_visible []ecs.Entity, visible []ecs.Entity, pending []ecs.Entity) []ecs.Entity {
	mut seen := map[u64]bool{}
	mut out := []ecs.Entity{}
	if d.must_wipe_specializations_for_view(view) {
		for e in visible {
			if !seen[e.to_bits()] {
				seen[e.to_bits()] = true
				out << e
			}
		}
	} else {
		for e in added_visible {
			if !seen[e.to_bits()] {
				seen[e.to_bits()] = true
				out << e
			}
		}
		if d.changed.len > 0 {
			mut vis := map[u64]bool{}
			for e in visible {
				vis[e.to_bits()] = true
			}
			for k, e in d.changed {
				if vis[k] && !seen[k] {
					seen[k] = true
					out << e
				}
			}
		}
	}
	for e in pending {
		if !seen[e.to_bits()] {
			seen[e.to_bits()] = true
			out << e
		}
	}
	return out
}
