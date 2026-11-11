module utils

fn test_once_fires_once_per_key() {
	reset_once()
	assert once('a')
	assert !once('a')
	assert once('b')
	assert !once('b')
	assert !once('a')
	reset_once()
	assert once('a')
}

fn test_once_keyed_by_call_site() {
	reset_once()
	mut fired := 0
	for _ in 0 .. 5 {
		if once(@FILE_LINE) {
			fired++
		}
	}
	assert fired == 1
}

fn once_worker(n int, ch chan int) {
	mut c := 0
	for _ in 0 .. n {
		if once('threads') {
			c++
		}
	}
	ch <- c
}

fn test_once_is_thread_safe() {
	reset_once()
	ch := chan int{cap: 8}
	for _ in 0 .. 8 {
		spawn once_worker(10_000, ch)
	}
	mut total := 0
	for _ in 0 .. 8 {
		total += <-ch
	}
	assert total == 1
}

struct MeshMarker {}

struct BufferMarker {}

fn test_atomic_ids_start_at_one_and_increase() {
	c := new_atomic_id_counter[MeshMarker]()
	a := c.new_id()
	b := c.new_id()
	assert a.id == 1
	assert b.id == 2
	assert a < b
	assert a != b
	// A second counter is independent and gives a different type.
	d := new_atomic_id_counter[BufferMarker]()
	assert d.new_id().id == 1
	assert typeof(d.new_id()).name != typeof(a).name
}

const shared_ids = new_atomic_id_counter[MeshMarker]()

fn id_worker(n int, ch chan []u32) {
	mut got := []u32{cap: n}
	for _ in 0 .. n {
		got << shared_ids.new_id().id
	}
	ch <- got
}

fn test_atomic_ids_are_unique_across_threads() {
	ch := chan []u32{cap: 8}
	for _ in 0 .. 8 {
		spawn id_worker(5_000, ch)
	}
	mut seen := map[u32]bool{}
	for _ in 0 .. 8 {
		got := <-ch
		// Each thread sees its own ids in increasing order.
		for i in 1 .. got.len {
			assert got[i] > got[i - 1]
		}
		for id in got {
			assert id !in seen
			seen[id] = true
		}
	}
	assert seen.len == 40_000
	for id in 1 .. u32(40_001) {
		assert id in seen
	}
}
