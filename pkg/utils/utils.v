// volery.pkg.utils: the parts of `bevy_utils` later phases need
// (crates/bevy_utils): `once` (Bevy's `once!` macro) and atomic id
// counters (`define_atomic_id!`). Bevy's `default()`, `OnDrop`, `Parallel`
// and `BufferedChannel` have V equivalents (field defaults, `defer`,
// per-worker arrays) and are not reproduced. Parity notes are in README.md.
module utils

import sync
import sync.stdatomic

// --- once -----------------------------------------------------------------------

struct OnceRegistry {
mut:
	mu   &sync.Mutex = sync.new_mutex()
	seen map[string]bool
}

// A const holding a reference keeps the registry module-level without
// `__global` (which would need `-enable-globals` in every program).
const once_registry = &OnceRegistry{}

// once returns true the first time it is called with `key` in this process
// and false afterwards; safe to call from any thread. It replaces Bevy's
// `once!(expr)` macro, which keys a static flag by call site: pass the call
// site, `if utils.once(@FILE_LINE) { … }`, or any other stable key.
pub fn once(key string) bool {
	mut r := unsafe { once_registry }
	r.mu.lock()
	defer {
		r.mu.unlock()
	}
	if key in r.seen {
		return false
	}
	r.seen[key] = true
	return true
}

// reset_once forgets every key, so `once` fires again; for tests.
pub fn reset_once() {
	mut r := unsafe { once_registry }
	r.mu.lock()
	r.seen.clear()
	r.mu.unlock()
}

// --- atomic ids -------------------------------------------------------------------

// AtomicId is a process-unique, non-zero id from an AtomicIdCounter (Bevy's
// `define_atomic_id!` types, a `NonZero<u32>`). `T` is a marker type, so
// ids from different counters are different types.
pub struct AtomicId[T] {
pub:
	id u32
}

// AtomicIdCounter hands out AtomicIds in increasing order starting at 1,
// from any thread. Keep one per id type, usually in a module const:
// `const buffer_ids = utils.new_atomic_id_counter[BufferIdMarker]()`.
pub struct AtomicIdCounter[T] {
	next &stdatomic.AtomicVal[u32] = unsafe { nil }
}

// new_atomic_id_counter returns a counter whose first id is 1.
pub fn new_atomic_id_counter[T]() AtomicIdCounter[T] {
	return AtomicIdCounter[T]{
		next: stdatomic.new_atomic(u32(1))
	}
}

// new_id returns the next id (Bevy's `AtomicIdType::new()`); panics once
// the u32 range is exhausted, as Bevy does.
pub fn (c AtomicIdCounter[T]) new_id() AtomicId[T] {
	mut n := c.next
	// AtomicVal.add returns the previous value (a fetch-add).
	id := n.add(1)
	if id == 0 {
		panic('the system ran out of unique ids for ${T.name}')
	}
	return AtomicId[T]{id}
}

// < orders ids by creation (Bevy derives `Ord`).
pub fn (a AtomicId[T]) < (b AtomicId[T]) bool {
	return a.id < b.id
}
