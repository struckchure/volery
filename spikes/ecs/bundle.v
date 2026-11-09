// Bundles (D10, spec §3.7 Q5). A bundle is a struct marked `@[ecs.Bundle]`;
// its fields are components or nested bundles (named or embedded), flattened
// by comptime recursion into an ordered list of (component id, byte offset,
// size). The list is built once per bundle type and cached with the
// archetype each spawn or insert leads to, so a repeated spawn is a cache
// lookup plus one memcpy per component.
module ecs

// Bundle marks a struct whose fields are spawned as separate components:
// `@[ecs.Bundle]`. Without it, a struct is one component.
@[attribute]
pub struct Bundle {}

// BundlePart is one component inside a bundle value.
struct BundlePart {
	id     ComponentId
	offset int // byte offset in the bundle value
	size   int
}

struct BundleInfo {
	parts  []BundlePart
	sorted []ComponentId
}

// is_bundle reports whether `T` has `@[ecs.Bundle]`.
pub fn is_bundle[T]() bool {
	$for a in T.attributes {
		$if a is Bundle {
			return true
		}
	}
	return false
}

fn bundle_parts[B](mut w World, b &B, base u64, mut parts []BundlePart) {
	$for f in B.fields {
		bundle_field(mut w, unsafe { &b.$(f.name) }, base, mut parts)
	}
}

fn bundle_field[T](mut w World, v &T, base u64, mut parts []BundlePart) {
	$for a in T.attributes {
		$if a is Bundle {
			bundle_parts(mut w, v, base, mut parts)
			return
		}
	}
	parts << BundlePart{
		id:     w.component_id[T]()
		offset: int(u64(voidptr(v)) - base)
		size:   int(sizeof(T))
	}
}

// bundle_info returns the cached part list of `B`, building it on first use.
// A component that appears twice is an error here: V cannot compare two
// field types at compile time (`$if f.typ is g.typ` is unsupported), so the
// check runs once per bundle type, at its first use.
fn (mut w World) bundle_info[B](b &B) !BundleInfo {
	idx := typeof[B]().idx
	if info := w.bundles[idx] {
		return info
	}
	mut parts := []BundlePart{}
	bundle_parts(mut w, b, u64(voidptr(b)), mut parts)
	mut sorted := parts.map(it.id)
	sorted.sort()
	for i in 1 .. sorted.len {
		if sorted[i] == sorted[i - 1] {
			return EcsError{
				message: 'bundle ${B.name} contains ${w.registry.infos[sorted[i]].name} twice'
			}
		}
	}
	info := BundleInfo{
		parts:  parts
		sorted: sorted
	}
	w.bundles[idx] = info
	return info
}

// erase_parts flattens a single component or a bundle into parts, for the
// bundle cache and for commands.
fn (mut w World) erase_parts[T](v &T) ![]BundlePart {
	$for a in T.attributes {
		$if a is Bundle {
			return w.bundle_info[T](v)!.parts
		}
	}
	return [BundlePart{
		id:   w.component_id[T]()
		size: int(sizeof(T))
	}]
}

// no_edge marks a component set with no cacheable type (merged commands).
const no_edge = -1

// target_archetype returns the archetype `from` moves to when `ids` are
// added, cached as an edge keyed by `edge` (the bundle or component type).
fn (mut w World) target_archetype(from u32, ids []ComponentId, edge int) &Archetype {
	if edge != no_edge {
		if to := w.archetypes[from].edges[edge] {
			return w.archetypes[to]
		}
	}
	mut all := w.archetypes[from].components.clone()
	for id in ids {
		if id !in all {
			all << id
		}
	}
	all.sort()
	to := w.archetype_for(all)
	w.archetypes[from].edges[edge] = to.id
	return to
}

// write_parts copies each part from `src` into the entity's row, sets its
// ticks (added only when `fresh`) and runs `on_add` hooks for new ones.
fn (mut w World) write_parts(e Entity, parts []BundlePart, src voidptr, fresh []bool) {
	loc := w.entities.locations[e.index]
	mut a := w.archetypes[loc.archetype]
	for i, p in parts {
		col := a.column_index(p.id)
		unsafe {
			vmemcpy(a.columns[col].ptr(loc.row), &u8(src) + p.offset, p.size)
		}
		if fresh[i] {
			a.columns[col].set_ticks(loc.row, w.change_tick, w.change_tick)
		} else {
			unsafe {
				a.columns[col].changed[loc.row] = w.change_tick
			}
		}
	}
	for i, p in parts {
		if fresh[i] {
			w.run_on_add(p.id, a, loc.row, e)
		}
	}
}

// place puts a reserved, unplaced entity into the archetype for `parts`:
// one archetype move.
fn (mut w World) place(e Entity, parts []BundlePart, src voidptr, edge int) {
	mut to := w.target_archetype(0, parts.map(it.id), edge)
	row := to.push_row(e)
	w.entities.locations[e.index] = EntityLocation{to.id, row}
	w.moves++
	w.write_parts(e, parts, src, []bool{len: parts.len, init: true})
}

// insert_parts adds or replaces several components with at most one
// archetype move.
fn (mut w World) insert_parts(e Entity, parts []BundlePart, src voidptr, edge int) ! {
	if !w.entities.contains(e) {
		return error('insert: entity ${e} does not exist')
	}
	loc := w.entities.locations[e.index]
	mut from := w.archetypes[loc.archetype]
	fresh := parts.map(!from.has(it.id))
	if fresh.any(it) {
		mut to := w.target_archetype(from.id, parts.map(it.id), edge)
		w.move_entity(e, mut from, mut to)
	}
	w.write_parts(e, parts, src, fresh)
}

// warn_unmarked_bundle warns, once per type and in debug builds only, when
// a struct spawned as one component looks like a bundle: two or more fields,
// all registered component types. A forgotten `@[ecs.Bundle]` otherwise
// fails silently (D10).
fn (mut w World) warn_unmarked_bundle[T](v &T) {
	$if debug || test {
		idx := typeof[T]().idx
		if idx in w.warned {
			return
		}
		w.warned[idx] = true
		mut fields := 0
		mut registered := 0
		$for f in T.fields {
			fields++
			if field_type_idx(unsafe { &v.$(f.name) }) in w.registry.by_type {
				registered++
			}
		}
		if fields >= 2 && registered == fields {
			msg := '${T.name} is spawned as one component, but all its fields are components; did you forget @[ecs.Bundle]?'
			w.warnings << msg
			eprintln('volery: warning: ${msg}')
		}
	}
}

fn field_type_idx[T](_ &T) int {
	return typeof[T]().idx
}
