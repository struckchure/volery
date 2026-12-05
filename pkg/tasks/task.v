@[has_globals]
module tasks

import os
import runtime
import sync
import time

// Task is long-running work whose result is checked each frame with
// `poll` (Bevy's `Task<T>` polled with `block_on(poll_once(..))`).
@[heap]
pub struct Task[T] {
mut:
	mu     &sync.Mutex = sync.new_mutex()
	done   bool
	result T
}

// spawn_task runs `f` on the pool and returns its task. With no workers it
// runs at once.
pub fn spawn_task[T](mut p TaskPool, f fn () T) &Task[T] {
	mut t := &Task[T]{}
	p.spawn(fn [mut t, f] [T](_ int) {
		r := f()
		t.mu.lock()
		t.result = r
		t.done = true
		t.mu.unlock()
	})
	return t
}

// is_finished reports whether the task's result is ready.
pub fn (mut t Task[T]) is_finished() bool {
	t.mu.lock()
	d := t.done
	t.mu.unlock()
	return d
}

// poll returns the result once the task has finished, none before.
pub fn (mut t Task[T]) poll() ?T {
	t.mu.lock()
	defer {
		t.mu.unlock()
	}
	if t.done {
		return t.result
	}
	return none
}

// wait blocks until the task finishes, running queued jobs of `p` while it
// waits (Bevy's `block_on`).
pub fn (mut t Task[T]) wait(mut p TaskPool) T {
	me := p.current_worker()
	for {
		if r := t.poll() {
			return r
		}
		if !p.help(me) {
			time.sleep(20 * time.microsecond)
		}
	}
	return t.result
}

// MainThreadQueue holds jobs that must run on the main thread (Bevy's
// `ThreadExecutor`, which replaces `NonSend` dispatch). Any thread pushes;
// the main thread drains.
@[heap]
pub struct MainThreadQueue {
mut:
	mu   &sync.Mutex = sync.new_mutex()
	jobs []fn ()
}

// push queues a job for the main thread.
pub fn (mut q MainThreadQueue) push(f fn ()) {
	q.mu.lock()
	q.jobs << f
	q.mu.unlock()
}

// drain runs up to `max` queued jobs (all when max <= 0) and returns how
// many ran. Jobs pushed while draining wait for the next call.
pub fn (mut q MainThreadQueue) drain(max int) int {
	q.mu.lock()
	mut take := q.jobs.len
	if max > 0 && max < take {
		take = max
	}
	jobs := q.jobs[..take].clone()
	q.jobs = q.jobs[take..].clone()
	q.mu.unlock()
	for j in jobs {
		j()
	}
	return jobs.len
}

// len is the number of queued jobs.
pub fn (mut q MainThreadQueue) len() int {
	q.mu.lock()
	n := q.jobs.len
	q.mu.unlock()
	return n
}

// available_parallelism is the number of hardware threads.
pub fn available_parallelism() int {
	$if freestanding {
		return 1
	} $else {
		n := runtime.nr_cpus()
		return if n < 1 { 1 } else { n }
	}
}

__global volery_compute_pool = &TaskPool(unsafe { nil })
__global volery_async_compute_pool = &TaskPool(unsafe { nil })
__global volery_io_pool = &TaskPool(unsafe { nil })
__global volery_main_thread_queue = &MainThreadQueue(unsafe { nil })
__global volery_pools_mu = sync.new_mutex()

// compute_pool is Bevy's `ComputeTaskPool`: short CPU work that the frame
// waits for (the executor, `par_iter`). Created on first use with all
// hardware threads unless `TaskPoolPlugin` set it up.
pub fn compute_pool() &TaskPool {
	if isnil(volery_compute_pool) {
		init_pools(TaskPoolOptions{})
	}
	return volery_compute_pool
}

// async_compute_pool is Bevy's `AsyncComputeTaskPool`: work that may span
// frames.
pub fn async_compute_pool() &TaskPool {
	if isnil(volery_async_compute_pool) {
		init_pools(TaskPoolOptions{})
	}
	return volery_async_compute_pool
}

// io_pool is Bevy's `IoTaskPool`: blocking IO (asset loading).
pub fn io_pool() &TaskPool {
	if isnil(volery_io_pool) {
		init_pools(TaskPoolOptions{})
	}
	return volery_io_pool
}

// main_thread_queue is the process's main-thread queue.
pub fn main_thread_queue() &MainThreadQueue {
	if isnil(volery_main_thread_queue) {
		volery_pools_mu.lock()
		if isnil(volery_main_thread_queue) {
			volery_main_thread_queue = &MainThreadQueue{}
		}
		volery_pools_mu.unlock()
	}
	return volery_main_thread_queue
}

// ThreadPolicy is Bevy's `TaskPoolThreadAssignmentPolicy`.
pub struct ThreadPolicy {
pub:
	min_threads int
	max_threads int
	percent     f32
}

// threads is the number of threads this policy assigns.
pub fn (p ThreadPolicy) threads(remaining int, total int) int {
	proportion := f32(total) * p.percent
	mut desired := int(proportion)
	if proportion - f32(desired) >= 0.5 {
		desired++
	}
	if desired > remaining {
		desired = remaining
	}
	if desired < p.min_threads {
		desired = p.min_threads
	}
	if desired > p.max_threads {
		desired = p.max_threads
	}
	return desired
}

const max_int = int(0x7fffffff)

// TaskPoolOptions is Bevy's `TaskPoolOptions`, with its defaults.
pub struct TaskPoolOptions {
pub:
	min_total_threads int          = 1
	max_total_threads int          = max_int
	io                ThreadPolicy = ThreadPolicy{1, 4, 0.25}
	async_compute     ThreadPolicy = ThreadPolicy{1, 4, 0.25}
	compute           ThreadPolicy = ThreadPolicy{1, max_int, 1.0}
}

// TaskPoolOptions.with_num_threads forces a total thread count.
pub fn TaskPoolOptions.with_num_threads(n int) TaskPoolOptions {
	return TaskPoolOptions{
		min_total_threads: n
		max_total_threads: n
	}
}

// thread_counts returns (io, async_compute, compute) for `total` hardware
// threads, in Bevy's order (compute last, taking what is left).
pub fn (o TaskPoolOptions) thread_counts(available int) (int, int, int) {
	mut total := available
	if total < o.min_total_threads {
		total = o.min_total_threads
	}
	if total > o.max_total_threads {
		total = o.max_total_threads
	}
	mut remaining := total
	io := o.io.threads(remaining, total)
	remaining = if remaining > io { remaining - io } else { 0 }
	ac := o.async_compute.threads(remaining, total)
	remaining = if remaining > ac { remaining - ac } else { 0 }
	c := o.compute.threads(remaining, total)
	return io, ac, c
}

// init_pools creates the three global pools if they do not exist yet
// (Bevy's `create_default_pools`, which uses `get_or_init`).
pub fn init_pools(o TaskPoolOptions) {
	volery_pools_mu.lock()
	defer {
		volery_pools_mu.unlock()
	}
	mut io, mut ac, mut c := o.thread_counts(available_parallelism())
	// VOLERY_SINGLE_THREADED=1 is the runtime form of
	// `-d volery_single_threaded`: pools without workers, so every
	// schedule runs on the single-threaded executor (deterministic output,
	// used by `tools/check.vsh` for example output).
	$if !freestanding {
		if os.getenv('VOLERY_SINGLE_THREADED') == '1' {
			io, ac, c = 0, 0, 0
		}
	}
	if isnil(volery_io_pool) {
		volery_io_pool = TaskPool.new(io, 'IO Task Pool')
	}
	if isnil(volery_async_compute_pool) {
		volery_async_compute_pool = TaskPool.new(ac, 'Async Compute Task Pool')
	}
	if isnil(volery_compute_pool) {
		volery_compute_pool = TaskPool.new(c, 'Compute Task Pool')
	}
}
