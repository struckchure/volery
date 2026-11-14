module ecs

// The chunk tier, Bevy's contiguous iteration (`contiguous_iter`): one chunk
// per matched table, each column exposed as a V array that views the column
// memory directly (no copy). Plain indexed loops over these arrays are what
// the C compiler vectorises under `-prod`.
//
//	for ch in q.chunks_mut()! {
//		mut pos := ch.column[Position]()
//		vel := ch.column[Velocity]()
//		for i in 0 .. ch.len { pos[i].x += vel[i].x }
//	}
//
// Views are flagged `nogrow | nofree`, so appending panics and the GC never
// frees column memory through them. Unlike query fields, the views do not
// enforce read-only access: chunks are the expert fast path. A query over a
// sparse-set component is not dense and has no chunks (an error, as Bevy's
// `QueryNotDenseError`); `Added` / `Changed` filters select single rows, so
// they are rejected too.

// Chunk is one table's matching rows.
pub struct Chunk {
pub:
	len      int
	entities []Entity
mut:
	table &Table
	world &World
}

// column returns the rows of component `K` as an array view, or an empty
// array when the table has no `K` (a `?&K` field).
pub fn (c &Chunk) column[K]() []K {
	id := c.world.components.component_id[K]() or { return []K{} }
	col := c.table.get_column(id) or { return []K{} }
	for entity in c.entities {
		c.world.mark_reference_write(entity, id)
	}
	return array_view[K](col.data, c.len)
}

fn array_view[K](data voidptr, len int) []K {
	mut a := []K{}
	unsafe {
		a.data = data
		a.len = len
		a.cap = len
		// Not managed: the memory has no array header; never grow or free it.
		a.flags = .noslices | .nofree | .nogrow | .noshrink
	}
	return a
}

// ChunkIter yields one chunk per non-empty matched table.
pub struct ChunkIter[Q] {
mut:
	q    Query[Q]
	mi   int
	mark bool
}

// chunks returns read-only chunks, or an error for a non-dense query or one
// with `Added` / `Changed` filters.
pub fn (mut q Query[Q]) chunks() !ChunkIter[Q] {
	return q.chunk_iter(false)
}

// chunks_mut returns chunks and marks every row of each yielded chunk
// changed in the plain `mut:` fields (Bevy marks a whole contiguous slice).
pub fn (mut q Query[Q]) chunks_mut() !ChunkIter[Q] {
	return q.chunk_iter(true)
}

// chunks returns read-only chunks of `w`.
pub fn (qs QueryState[Q]) chunks(w &World) !ChunkIter[Q] {
	mut q := qs.query(w)
	return q.chunks()
}

// chunks_mut returns chunks of `w`, marking plain `mut:` fields.
pub fn (qs QueryState[Q]) chunks_mut(mut w World) !ChunkIter[Q] {
	mut q := qs.query(w)
	return q.chunks_mut()
}

fn (mut q Query[Q]) chunk_iter(mark bool) !ChunkIter[Q] {
	if !q.plan.dense {
		return error('Cannot contiguously iterate non-dense query ${q.plan.name}')
	}
	if q.plan.row_filters.len > 0 {
		return error('chunks: `Added` / `Changed` filters select single rows; use iter() or each()')
	}
	q.plan.update(q.world)
	return ChunkIter[Q]{
		q:    q
		mark: mark
	}
}

// next yields the next chunk, or none at the end.
pub fn (mut it ChunkIter[Q]) next() ?Chunk {
	plan := it.q.plan
	for it.mi < plan.matched_tables.len {
		t := it.q.world.tables.get(plan.matched_tables[it.mi])
		it.mi++
		n := int(t.entity_count())
		if n == 0 {
			continue
		}
		if it.mark {
			for s in plan.slots {
				if s.mark {
					if col := t.get_column(s.id) {
						fill_ticks(col.changed, n, it.q.this_run)
					}
				}
			}
		}
		return Chunk{
			len:      n
			entities: t.entities
			table:    t
			world:    it.q.world
		}
	}
	return none
}
