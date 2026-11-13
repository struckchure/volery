module tasks

import sync
import sync.stdatomic

// Ports of `bevy_tasks/src/task_pool.rs` tests, adapted to blocking scopes.

fn test_spawn() {
	mut p := TaskPool.new(4, 'test')
	defer {
		p.shutdown()
	}
	mut count := &i64(unsafe { malloc(8) })
	unsafe {
		*count = 0
	}
	out := scope_map[int](mut p, 100, fn [count] (i int, _ int) int {
		stdatomic.add_i64(count, 1)
		return i * 2
	})
	assert out.len == 100
	for i, v in out {
		assert v == i * 2
	}
	assert stdatomic.load_i64(count) == 100
}

fn test_nested_scopes() {
	mut p := TaskPool.new(2, 'test')
	defer {
		p.shutdown()
	}
	mut count := &i64(unsafe { malloc(8) })
	unsafe {
		*count = 0
	}
	p.scope(fn [mut p, count] (mut s Scope) {
		for _ in 0 .. 10 {
			s.spawn(fn [mut p, count] (_ int) ! {
				p.scope(fn [count] (mut s2 Scope) {
					for _ in 0 .. 10 {
						s2.spawn(fn [count] (_ int) ! {
							stdatomic.add_i64(count, 1)
						})
					}
				})!
			})
		}
	})!
	assert stdatomic.load_i64(count) == 100
}

fn test_scope_first_error_in_spawn_order() {
	mut p := TaskPool.new(3, 'test')
	defer {
		p.shutdown()
	}
	p.scope(fn (mut s Scope) {
		s.spawn(fn (_ int) ! {})
		s.spawn(fn (_ int) ! {
			return error('first')
		})
		s.spawn(fn (_ int) ! {
			return error('second')
		})
	}) or {
		assert err.msg() == 'first'
		return
	}
	assert false
}

fn test_worker_index_in_range() {
	mut p := TaskPool.new(3, 'test')
	defer {
		p.shutdown()
	}
	n := p.worker_count()
	out := scope_map[int](mut p, 64, fn (_ int, w int) int {
		return w
	})
	for w in out {
		assert w >= 0 && w < n
	}
}

fn test_par_for_covers_every_index_once() {
	mut p := TaskPool.new(4, 'test')
	defer {
		p.shutdown()
	}
	mut hits := []i64{len: 1000}
	data := &i64(hits.data)
	mut mu := sync.new_mutex()
	p.par_for(1000, 7, fn [data, mut mu] (start int, end int, _ int) {
		for i in start .. end {
			unsafe { stdatomic.add_i64(&data[i], 1) }
		}
	})
	for h in hits {
		assert h == 1
	}
	_ = mu
}

fn test_single_threaded_runs_in_spawn_order() {
	mut p := TaskPool.new(0, 'inline')
	mut order := []int{}
	mut o := &order
	p.scope(fn [mut o] (mut s Scope) {
		for i in 0 .. 5 {
			s.spawn(fn [mut o, i] (_ int) ! {
				o << i
			})
		}
	})!
	assert order == [0, 1, 2, 3, 4]
}

fn test_task_poll() {
	mut p := TaskPool.new(1, 'test')
	defer {
		p.shutdown()
	}
	mut t := spawn_task[int](mut p, fn () int {
		return 42
	})
	assert t.wait(mut p) == 42
	assert t.poll()? == 42
	assert t.is_finished()
}

fn test_main_thread_queue_drain_limit() {
	mut q := MainThreadQueue{}
	mut n := &i64(unsafe { malloc(8) })
	unsafe {
		*n = 0
	}
	for _ in 0 .. 150 {
		q.push(fn [n] () {
			stdatomic.add_i64(n, 1)
		})
	}
	assert q.drain(100) == 100
	assert q.len() == 50
	assert q.drain(0) == 50
	assert stdatomic.load_i64(n) == 150
}

// `task_pool_plugin.rs`: thread assignment.
fn test_thread_counts() {
	io, ac, c := TaskPoolOptions{}.thread_counts(8)
	assert io == 2 && ac == 2 && c == 4
	io1, ac1, c1 := TaskPoolOptions{}.thread_counts(1)
	assert io1 == 1 && ac1 == 1 && c1 == 1
	io2, ac2, c2 := TaskPoolOptions.with_num_threads(16).thread_counts(4)
	assert io2 == 4 && ac2 == 4 && c2 == 8
}
