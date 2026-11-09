// The chunk tier (spec §3.7 Q2), Bevy's contiguous iteration: one chunk per
// matched archetype, each column exposed as a V array that views the column
// memory directly (no copy). Plain indexed loops over these arrays are what
// the C compiler vectorises under `-prod`.
//
//   for ch in q.chunks_mut() {
//       mut pos := ch.column[Pos]()
//       vel := ch.column[Vel]()
//       for i in 0 .. ch.len { pos[i].x += vel[i].x }
//   }
//
// Chosen shape (T7): array views keyed by component type. The alternative,
// raw `&T` columns indexed in `unsafe`, is as fast but puts `unsafe` in user
// code. Views are flagged `nogrow | nofree`, so appending panics and the GC
// never frees column memory through them. Unlike query fields, the views do
// not enforce read-only access: chunks are the expert fast path.
module ecs

// Chunk is one archetype's rows.
pub struct Chunk {
pub:
	len      int
	entities []Entity
mut:
	arch  &Archetype
	world &World
}

// column returns the rows of component `T` as an array view, or an empty
// array when the archetype has no `T`.
pub fn (c &Chunk) column[T]() []T {
	mut w := c.world
	col := c.arch.column_index(w.component_id[T]())
	if col < 0 {
		return []T{}
	}
	return array_view[T](c.arch.columns[col].data, c.len)
}

fn array_view[T](data voidptr, len int) []T {
	mut a := []T{}
	unsafe {
		a.data = data
		a.len = len
		a.cap = len
		// Not managed: the memory has no array header; never grow or free it.
		a.flags = .noslices | .nofree | .nogrow | .noshrink
	}
	return a
}

// ChunkIter yields one chunk per non-empty matched archetype.
pub struct ChunkIter[D] {
mut:
	q    &Query[D]
	mi   int
	mark bool
}

// chunks returns read-only chunks.
pub fn (mut q Query[D]) chunks() ChunkIter[D] {
	return q.chunk_iter(false)
}

// chunks_mut returns chunks and marks every row of each yielded chunk
// changed in the plain `mut:` fields (Bevy marks a whole contiguous slice).
pub fn (mut q Query[D]) chunks_mut() ChunkIter[D] {
	return q.chunk_iter(true)
}

fn (mut q Query[D]) chunk_iter(mark bool) ChunkIter[D] {
	if q.state.row_filters.len > 0 {
		panic('chunks: `Added` / `Changed` filters select single rows; use iter() or each()')
	}
	q.state.update(q.world)
	return ChunkIter[D]{
		q:    unsafe { &q }
		mark: mark
	}
}

// next yields the next chunk, or none at the end.
pub fn (mut it ChunkIter[D]) next() ?Chunk {
	st := it.q.state
	for it.mi < st.matched.len {
		mi := it.mi
		it.mi++
		a := it.q.world.archetypes[st.matched[mi]]
		if a.len() == 0 {
			continue
		}
		if it.mark {
			n := st.slots.len
			for si, s in st.slots {
				col := st.cols[mi * n + si]
				if s.mark && col >= 0 {
					fill_ticks(a.columns[col].changed, a.len(), it.q.this_run)
				}
			}
		}
		return Chunk{
			len:      a.len()
			entities: a.entities
			arch:     a
			world:    it.q.world
		}
	}
	return none
}
