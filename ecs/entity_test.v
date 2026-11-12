module ecs

fn idx(i u32) EntityIndex {
	return EntityIndex.from_raw_u32(i) or { panic('invalid index') }
}

fn ent(i u32, g u32) Entity {
	return Entity.from_index_and_generation(idx(i), EntityGeneration.from_bits(g))
}

// entity/mod.rs:1245
fn test_entity_bits_roundtrip() {
	r := idx(0xDEADBEEF)
	assert EntityIndex.from_bits(r.to_bits()) == r
	e := Entity.from_index_and_generation(idx(0xDEADBEEF), EntityGeneration.from_bits(0x5AADF00D))
	assert Entity.from_bits(e.to_bits()) == e
}

// entity/mod.rs:1257 (Rust `const` items become plain values)
fn test_entity_const() {
	c1 := Entity.from_index(idx(42))
	assert c1.index_u32() == 42
	assert c1.generation().to_bits() == 0
	c2 := Entity.from_bits(0x0000_00ff_0000_00cc)
	assert c2.index_u32() == ~u32(0x0000_00cc)
	assert c2.generation().to_bits() == 0x0000_00ff
	c3 := Entity.from_index(idx(33)).index_u32()
	assert c3 == 33
	c4 := Entity.from_bits(0x00dd_00ff_1111_1111).generation().to_bits()
	assert c4 == 0x00dd_00ff
}

// entity/mod.rs:1280
fn test_entity_comparison() {
	assert ent(123, 456) == ent(123, 456)
	assert ent(123, 789) != ent(123, 456)
	assert ent(123, 456) != ent(123, 789)
	assert ent(123, 456) != ent(456, 123)
	// ordering is by generation then by index
	assert ent(123, 456) >= ent(123, 456)
	assert ent(123, 456) <= ent(123, 456)
	assert !(ent(123, 456) < ent(123, 456))
	assert !(ent(123, 456) > ent(123, 456))
	assert ent(9, 1) < ent(1, 9)
	assert ent(1, 9) > ent(9, 1)
	assert ent(1, 1) > ent(2, 1)
	assert ent(1, 1) >= ent(2, 1)
	assert ent(2, 2) < ent(1, 2)
	assert ent(2, 2) <= ent(1, 2)
}

// entity/mod.rs:1457
fn test_entity_generation_is_approximately_ordered() {
	old := entity_generation_first
	middle := old.after_versions(1)
	younger_before_ord_wrap := middle.after_versions(entity_generation_diff_max)
	younger_after_ord_wrap := younger_before_ord_wrap.after_versions(1)
	assert middle.cmp_approx(old) == .greater
	assert middle.cmp_approx(middle) == .equal
	assert middle.cmp_approx(younger_before_ord_wrap) == .less
	assert middle.cmp_approx(younger_after_ord_wrap) == .greater
}

// entity/mod.rs:1475 (Debug and Display are the same in Bevy)
fn test_entity_debug() {
	assert '${Entity.from_index(idx(42))}' == '42v0'
	assert '${entity_placeholder}' == 'PLACEHOLDER'
}

// entity/mod.rs:1486 (Rust's `{:<5}` / `{:>6}` padding is V's `:-5` / `:6`)
fn test_entity_display() {
	e := Entity.from_index(idx(42))
	assert '${e}' == '42v0'
	assert '${e.str():-5}' == '42v0 '
	assert '${e.str():6}' == '  42v0'
	assert '${entity_placeholder}' == 'PLACEHOLDER'
}

// entity/mod.rs:1503
fn test_allocator() {
	mut a := EntityAllocator.new()
	mut entities := a.alloc_many(2048)
	for _ in 0 .. 2048 {
		entities << a.alloc()
	}
	assert unique_count(entities) == entities.len
	for e in entities {
		a.free_entity(e)
	}
	entities.clear()
	entities << a.alloc_many(5000)
	assert unique_count(entities) == entities.len
}

fn unique_count(es []Entity) int {
	mut s := EntityHashSet{}
	for e in es {
		s.insert(e)
	}
	return s.len()
}

// Own test: Bevy holds back freed entities until 128 have accumulated, then
// reuses them last in first out (entity/remote_allocator.rs:905-980).
fn test_freed_entities_are_reused_after_128_frees_last_in_first_out() {
	mut a := EntityAllocator.new()
	mut es := []Entity{}
	for _ in 0 .. 200 {
		es << a.alloc()
	}
	mut meta := Entities{}
	mut next := []Entity{}
	for e in es[..128] {
		next << meta.mark_free(e.index(), 1)
	}
	for n in next {
		a.free_entity(n)
	}
	// 128 frees fill the local buffer; nothing is reusable yet.
	assert a.num_free() == 0
	assert a.alloc().index_u32() == 200
	// The 129th free flushes the first 128.
	a.free_entity(meta.mark_free(es[128].index(), 1))
	assert a.num_free() == 128
	reused := a.alloc()
	assert reused == next[127]
	assert reused.generation().to_bits() == 1
	assert a.alloc() == next[126]
}

// Own test: `alloc_many` takes the end of the free list in list order, then
// fresh indices.
fn test_alloc_many_reuses_the_end_of_the_free_list_then_fresh() {
	mut a := EntityAllocator.new()
	es := a.alloc_many(4)
	assert es.map(it.index_u32()) == [u32(0), 1, 2, 3]
	a.free_many(es)
	a.flush_freed()
	got := a.alloc_many(6)
	assert got[..4] == es
	assert got[4..].map(it.index_u32()) == [u32(4), 5]
	assert a.total_entity_indices() == 6
}

// Own test: Entities tracks generations and locations.
fn test_entities_valid_spawned_and_errors() {
	mut es := Entities{}
	e := Entity.from_index(idx(3))
	assert es.contains(e)
	assert !es.contains_spawned(e)
	es.check_can_spawn_at(e)!
	loc := EntityLocation{
		archetype_id: 1
		table_row:    7
	}
	assert es.set_location(e.index(), loc) == none
	assert es.get_spawned(e)! == loc
	assert es.count_spawned() == 1
	es.check_can_spawn_at(e) or {
		assert err is SpawnError
		assert err.msg() == 'The entity can not be spawned as it already has a location.'
	}
	prev := es.set_location(e.index(), none) or { panic('expected the old location') }
	assert prev == loc
	assert !es.contains_spawned(e)
	es.check_can_spawn_at(e)!
	next := es.mark_free(e.index(), 1)
	assert next.generation().to_bits() == 1
	assert !es.contains(e)
	es.get_spawned(e) or {
		assert err is InvalidEntityError
		assert err.msg() == 'The entity with ID 3v0 is invalid; its index now has generation 1.'
		return
	}
	assert false, 'stale entity was found'
}

// Own test: the hash collections key by `to_bits`.
fn test_entity_hash_map_and_set() {
	mut m := EntityHashMap[string]{}
	a := ent(1, 0)
	b := ent(1, 1)
	assert m.insert(a, 'a') == none
	assert m.insert(b, 'b') == none
	assert m.insert(a, 'A') or { '' } == 'a'
	assert m.get(a) or { '' } == 'A'
	assert m.len() == 2
	assert m.remove(b) or { '' } == 'b'
	assert !m.contains_key(b)
	assert m.keys() == [a]
	mut s := EntityHashSet{}
	assert s.insert(a)
	assert !s.insert(a)
	assert s.contains(a)
	assert s.remove(a)
	assert s.is_empty()
}
