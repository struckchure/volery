// How closures capture state. Matters for `Query.each(fn)` (D1, Q2): a user
// who counts or collects inside the closure must capture correctly.

fn call(f fn ()) {
	f()
}

fn test_mut_int_capture_does_not_write_back() {
	mut count := 0
	call(fn [mut count] () {
		count++
	})
	// Captures are copies: the outer variable is unchanged.
	assert count == 0
}

fn test_mut_array_capture_append_does_not_write_back() {
	mut items := []int{}
	call(fn [mut items] () {
		items << 1
	})
	assert items.len == 0
}

fn test_reference_capture_writes_back() {
	mut count := 0
	c := &count
	call(fn [c] () {
		unsafe {
			(*c)++
		}
	})
	assert count == 1
}

struct Counter {
mut:
	n int
}

fn test_heap_struct_capture_writes_back() {
	mut counter := &Counter{}
	call(fn [mut counter] () {
		counter.n++
	})
	assert counter.n == 1
}
