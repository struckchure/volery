module ecs

import volery.pkg.tasks

// Parallel iteration (Bevy's `Query::par_iter` / `par_iter_mut`). Matching
// items are gathered on the calling thread, then handed out in batches to
// the compute pool; `f` gets the worker index (D12: it replaces Bevy's
// thread-local `Parallel<T>` scratch). Plain `mut:` fields are marked as in
// `each`.

// BatchingStrategy is Bevy's `BatchingStrategy`: batch size limits and
// batches per thread.
pub struct BatchingStrategy {
pub:
	min_batch_size     int = 1
	max_batch_size     int = max_i32
	batches_per_thread int = 1
}

// batch_size returns the batch size for `items` items on `threads` threads.
pub fn (b BatchingStrategy) batch_size(items int, threads int) int {
	per := if b.batches_per_thread < 1 { 1 } else { b.batches_per_thread }
	t := if threads < 1 { 1 } else { threads }
	mut size := (items + t * per - 1) / (t * per)
	if size < b.min_batch_size {
		size = b.min_batch_size
	}
	if size > b.max_batch_size {
		size = b.max_batch_size
	}
	return if size < 1 { 1 } else { size }
}

// QueryParIter is a parallel iterator over a query.
pub struct QueryParIter[Q] {
mut:
	q        Query[Q]
	mark     bool
	strategy BatchingStrategy
}

// par_iter returns a parallel read-only iterator.
pub fn (mut q Query[Q]) par_iter() QueryParIter[Q] {
	return QueryParIter[Q]{
		q: q
	}
}

// par_iter_mut returns a parallel iterator that marks plain `mut:` fields.
pub fn (mut q Query[Q]) par_iter_mut() QueryParIter[Q] {
	return QueryParIter[Q]{
		q:    q
		mark: true
	}
}

// batching_strategy sets the batching strategy.
pub fn (p QueryParIter[Q]) batching_strategy(s BatchingStrategy) QueryParIter[Q] {
	return QueryParIter[Q]{
		...p
		strategy: s
	}
}

// for_each calls `f(mut item, worker)` for every matching item, in
// parallel.
pub fn (p QueryParIter[Q]) for_each(f fn (mut item Q, worker int)) {
	mut q := p.q
	bulk := q.plan.dense && q.plan.row_filters.len == 0
	it := q.cursor(p.mark && !bulk)
	items := it.collect()
	if p.mark && bulk {
		q.mark_all()
	}
	if items.len == 0 {
		return
	}
	mut pool := tasks.compute_pool()
	batch := p.strategy.batch_size(items.len, pool.thread_num() + 1)
	data := &Q(items.data)
	pool.par_for(items.len, batch, fn [data, f] [Q](start int, end int, worker int) {
		for i in start .. end {
			unsafe {
				f(mut data[i], worker)
			}
		}
	})
}
