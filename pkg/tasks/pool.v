// Module tasks is Bevy's `bevy_tasks` without async (D12): persistent worker
// threads, blocking scopes where the caller helps run jobs, batch claiming
// for parallel loops, a worker index on every job, pollable tasks and a
// main-thread queue.
module tasks

import sync
import sync.stdatomic
import time

// JobFn is a unit of work. `worker` is the index of the thread running it:
// 0..thread_num()-1 for pool workers, thread_num() for any other thread
// (the caller helping in a scope). It replaces thread-local storage.
pub type JobFn = fn (worker int)

// DataJobFn is a job given as a plain function and its data (`spawn_data`):
// long-lived jobs use it instead of a closure, since on wasm32 each live
// closure holds one slot of a fixed pool.
pub type DataJobFn = fn (data voidptr, worker int)

// Job is a queued job: a closure, or a function and its data.
struct Job {
	f      JobFn     = unsafe { nil }
	data_f DataJobFn = unsafe { nil }
	data   voidptr
}

fn (j Job) run(worker int) {
	if j.data_f != unsafe { nil } {
		j.data_f(j.data, worker)
	} else {
		j.f(worker)
	}
}

// TaskPool owns `n` threads created once (V's `spawn` makes one OS thread
// per call, so jobs never spawn threads).
@[heap]
pub struct TaskPool {
pub:
	name string
mut:
	mu      &sync.Mutex
	work    &sync.Semaphore
	queue   []Job
	head    int
	ids     []u64
	threads []thread
	n       int
	stopped bool
}

// TaskPool.new creates a pool with `threads` workers. With
// `-d volery_single_threaded` or `-freestanding` (no OS threads, Bevy's
// `no_std` task pools) the pool has no workers and jobs run on the thread
// that waits for them, in spawn order.
pub fn TaskPool.new(threads int, name string) &TaskPool {
	mut n := if threads < 0 { 0 } else { threads }
	$if volery_single_threaded ?|| freestanding {
		n = 0
	}
	mut p := &TaskPool{
		name: name
		mu:   sync.new_mutex()
		work: sync.new_semaphore()
		n:    n
	}
	p.ids = []u64{len: n}
	mut ready := sync.new_semaphore()
	for i in 0 .. n {
		p.threads << spawn worker_loop(mut p, i, mut ready)
	}
	for _ in 0 .. n {
		ready.wait()
	}
	return p
}

fn worker_loop(mut p TaskPool, index int, mut ready sync.Semaphore) {
	p.mu.lock()
	p.ids[index] = sync.thread_id()
	p.mu.unlock()
	ready.post()
	for {
		p.work.wait()
		if p.stopped {
			break
		}
		if job := p.try_pop() {
			job.run(index)
		}
	}
}

// thread_num is the number of worker threads.
pub fn (p &TaskPool) thread_num() int {
	return p.n
}

// worker_count is the number of worker-index slots a job can see:
// thread_num() + 1 (the extra one is any thread outside the pool).
pub fn (p &TaskPool) worker_count() int {
	return p.n + 1
}

// current_worker is the worker index of the calling thread in this pool.
pub fn (mut p TaskPool) current_worker() int {
	id := sync.thread_id()
	for i, t in p.ids {
		if t == id {
			return i
		}
	}
	return p.n
}

fn (mut p TaskPool) push(job Job) {
	p.mu.lock()
	p.queue << job
	p.mu.unlock()
	p.work.post()
}

fn (mut p TaskPool) try_pop() ?Job {
	p.mu.lock()
	defer {
		p.mu.unlock()
	}
	if p.head >= p.queue.len {
		return none
	}
	job := p.queue[p.head]
	p.head++
	if p.head == p.queue.len {
		p.queue.clear()
		p.head = 0
	} else if p.head > 1024 && p.head * 2 > p.queue.len {
		p.queue = p.queue[p.head..].clone()
		p.head = 0
	}
	return job
}

// help runs one queued job on the calling thread; false when the queue is
// empty.
pub fn (mut p TaskPool) help(worker int) bool {
	if job := p.try_pop() {
		job.run(worker)
		return true
	}
	return false
}

// spawn queues a detached job (Bevy's `TaskPool::spawn(..).detach()`).
// With no workers it runs at once.
pub fn (mut p TaskPool) spawn(f JobFn) {
	if p.n == 0 {
		f(p.n)
		return
	}
	p.push(Job{
		f: f
	})
}

// spawn_data is `spawn` with a plain function and its data.
pub fn (mut p TaskPool) spawn_data(f DataJobFn, data voidptr) {
	if p.n == 0 {
		f(data, p.n)
		return
	}
	p.push(Job{
		data_f: f
		data:   data
	})
}

// shutdown stops the workers after the jobs they are running (Bevy drops
// the pools on app exit). Queued jobs that did not start are dropped.
pub fn (mut p TaskPool) shutdown() {
	if p.stopped {
		return
	}
	p.stopped = true
	for _ in 0 .. p.n {
		p.work.post()
	}
	for t in p.threads {
		t.wait()
	}
	p.threads.clear()
}

// ScopeState tracks the jobs of one scope.
@[heap]
struct ScopeState {
mut:
	pending i64
	done    &sync.Semaphore
	mu      &sync.Mutex
	errs    []?IError
}

fn (mut st ScopeState) finish() {
	if stdatomic.sub_i64(&st.pending, 1) == 0 {
		st.done.post()
	}
}

// Scope spawns jobs that all finish before `TaskPool.scope` returns.
pub struct Scope {
mut:
	pool &TaskPool
	st   &ScopeState
}

// spawn queues a job in the scope. A job's error is stored in its slot;
// the scope reports the first error in spawn order (D8).
pub fn (mut s Scope) spawn(f fn (worker int) !) {
	mut st := s.st
	st.mu.lock()
	idx := st.errs.len
	st.errs << none
	st.mu.unlock()
	stdatomic.add_i64(&st.pending, 1)
	s.pool.push(Job{
		f: fn [mut st, idx, f] (worker int) {
			f(worker) or {
				st.mu.lock()
				st.errs[idx] = err
				st.mu.unlock()
			}
			st.finish()
		}
	})
}

// pool_threads is the number of worker threads in the scope's pool.
pub fn (s &Scope) pool_threads() int {
	return s.pool.n
}

// scope runs `f`, which spawns jobs, then blocks until they all finish.
// While waiting, the calling thread runs queued jobs itself, so nested
// scopes cannot deadlock. Returns the first job error in spawn order.
pub fn (mut p TaskPool) scope(f fn (mut s Scope)) ! {
	mut st := &ScopeState{
		done: sync.new_semaphore()
		mu:   sync.new_mutex()
	}
	// One extra count for `f` itself, so the scope cannot finish early.
	st.pending = 1
	mut s := Scope{
		pool: p
		st:   st
	}
	f(mut s)
	me := p.current_worker()
	if stdatomic.sub_i64(&st.pending, 1) != 0 {
		for stdatomic.load_i64(&st.pending) != 0 {
			if !p.help(me) {
				st.done.timed_wait(50 * time.microsecond)
			}
		}
	}
	for e in st.errs {
		if err := e {
			return err
		}
	}
}

// scope_map runs `f(i, worker)` for i in 0..n on the pool and returns the
// results in index order.
pub fn scope_map[T](mut p TaskPool, n int, f fn (i int, worker int) T) []T {
	mut out := []T{len: n}
	if n == 0 {
		return out
	}
	data := &T(out.data)
	p.scope(fn [n, f, data] [T](mut s Scope) {
		for i in 0 .. n {
			s.spawn(fn [i, f, data] [T](worker int) ! {
				v := f(i, worker)
				unsafe {
					data[i] = v
				}
			})
		}
	}) or {}
	return out
}

// par_for splits 0..n into batches of `batch` and runs
// `f(start, end, worker)` on each, workers claiming batches from an atomic
// counter (Bevy's `par_iter` batching). The caller takes part. It runs
// sequentially when the pool has no workers or there is one batch.
pub fn (mut p TaskPool) par_for(n int, batch int, f fn (start int, end int, worker int)) {
	if n <= 0 {
		return
	}
	b := if batch < 1 { 1 } else { batch }
	batches := (n + b - 1) / b
	if p.n == 0 || batches == 1 {
		f(0, n, p.current_worker())
		return
	}
	mut next := &i64(unsafe { malloc(sizeof(i64)) })
	unsafe {
		*next = 0
	}
	run := fn [next, n, b, f] (worker int) ! {
		for {
			i := stdatomic.add_i64(next, 1) - 1
			start := int(i) * b
			if start >= n {
				break
			}
			end := if start + b > n { n } else { start + b }
			f(start, end, worker)
		}
	}
	// One claimer per worker plus one the caller picks up while it waits.
	jobs := if batches < p.n + 1 { batches } else { p.n + 1 }
	p.scope(fn [jobs, run] (mut s Scope) {
		for _ in 0 .. jobs {
			s.spawn(run)
		}
	}) or {}
	unsafe { free(next) }
}
