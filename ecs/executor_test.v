module ecs

import sync
import sync.stdatomic
import time

// Multi-threaded executor tests (Bevy's `schedule/executor/*` and
// `schedule/mod.rs` parallelism tests, adapted to struct systems).

@[heap]
struct ExecProbe {
mut:
	mu      &sync.Mutex = sync.new_mutex()
	now     i64
	peak    i64
	order   []string
	overlap bool
	busy    map[string]bool
}

fn (mut p ExecProbe) enter(name string, holds []string) {
	p.mu.lock()
	for h in holds {
		if p.busy[h] {
			p.overlap = true
		}
		p.busy[h] = true
	}
	p.order << name
	p.mu.unlock()
	n := stdatomic.add_i64(&p.now, 1)
	p.mu.lock()
	if n > p.peak {
		p.peak = n
	}
	p.mu.unlock()
}

fn (mut p ExecProbe) leave(holds []string) {
	stdatomic.sub_i64(&p.now, 1)
	p.mu.lock()
	for h in holds {
		p.busy[h] = false
	}
	p.mu.unlock()
}

struct ExA {
mut:
	v int
}

struct ExB {
	v int
}

struct ReadA {
	a &ExA
}

struct WriteA {
mut:
	a &ExA
}

struct ExReader {
	probe voidptr
mut:
	q Query[ReadA]
}

fn (mut s ExReader) run() ! {
	mut p := unsafe { &ExecProbe(s.probe) }
	p.enter('reader', [])
	time.sleep(20 * time.millisecond)
	p.leave([])
}

struct ExWriter {
	probe voidptr
	name  string
mut:
	q Query[WriteA]
}

fn (mut s ExWriter) run() ! {
	mut p := unsafe { &ExecProbe(s.probe) }
	p.enter(s.name, ['a'])
	time.sleep(10 * time.millisecond)
	p.leave(['a'])
}

struct ExExclusive {
	probe voidptr
mut:
	w WorldAccess
}

fn (mut s ExExclusive) run() ! {
	mut p := unsafe { &ExecProbe(s.probe) }
	p.enter('exclusive', ['a', 'world'])
	time.sleep(5 * time.millisecond)
	p.leave(['a', 'world'])
}

fn exec_world() World {
	mut w := World.new()
	w.spawn(ExA{1})
	return w
}

fn test_readers_run_in_parallel() {
	if tasks_threads() < 2 {
		return
	}
	mut probe := &ExecProbe{}
	mut w := exec_world()
	mut s := Schedule.new(schedule_label('Par'))
	for _ in 0 .. 4 {
		s.add_systems(system(ExReader{
			probe: probe
		}))
	}
	s.run(mut w)
	assert probe.peak >= 2
}

fn test_writers_never_overlap() {
	mut probe := &ExecProbe{}
	mut w := exec_world()
	mut s := Schedule.new(schedule_label('Write'))
	for i in 0 .. 6 {
		s.add_systems(system(ExWriter{
			probe: probe
			name:  'w${i}'
		}))
	}
	s.add_systems(system(ExExclusive{
		probe: probe
	}))
	s.run(mut w)
	assert !probe.overlap
	assert probe.order.len == 7
}

fn test_chain_order_kept() {
	mut probe := &ExecProbe{}
	mut w := exec_world()
	mut s := Schedule.new(schedule_label('Chain'))
	s.add_systems(chain([
		IntoSystemConfigs(system(ExWriter{ probe: probe, name: 'first' })),
		system(ExReader{
			probe: probe
		}),
		system(ExWriter{ probe: probe, name: 'last' }),
	]))
	s.run(mut w)
	assert probe.order == ['first', 'reader', 'last']
}

fn test_ambiguity_detection() {
	mut probe := &ExecProbe{}
	mut w := exec_world()
	mut s := Schedule.new(schedule_label('Amb'))
	s.add_systems(system(ExWriter{ probe: probe, name: 'x' }), system(ExReader{
		probe: probe
	}))
	s.initialize(mut w)!
	amb := s.conflicting_systems()
	assert amb.len == 1
	mut s2 := Schedule.new(schedule_label('Amb2'))
	s2.set_build_settings(ScheduleBuildSettings{
		ambiguity_detection: .error
	})
	s2.add_systems(system(ExWriter{ probe: probe, name: 'x' }), system(ExReader{
		probe: probe
	}))
	s2.initialize(mut w) or {
		assert (err as ScheduleBuildError).kind == .ambiguity
		return
	}
	assert false
}

struct ParItem {
mut:
	a &ExA
}

struct ParSys {
mut:
	q Query[ParItem]
}

fn (mut s ParSys) run() ! {
	s.q.par_iter_mut().for_each(fn (mut it ParItem, _ int) {
		it.a.v *= 2
	})
}

fn test_par_iter_mut_visits_all() {
	mut w := World.new()
	for i in 0 .. 1000 {
		w.spawn(ExA{i})
	}
	w.run_system_once(ParSys{})!
	mut qs := w.query[ReadA]()
	mut sum := 0
	for it in qs.iter(w) {
		sum += it.a.v
	}
	assert sum == 2 * (999 * 1000 / 2)
}

fn test_batch_size() {
	assert BatchingStrategy{}.batch_size(1000, 4) == 250
	assert BatchingStrategy{
		min_batch_size: 300
	}.batch_size(1000, 4) == 300
	assert BatchingStrategy{
		batches_per_thread: 2
	}.batch_size(1000, 4) == 125
}

fn tasks_threads() int {
	import_pool := compute_pool_threads()
	return import_pool
}

struct ExMain {
	probe voidptr
mut:
	main MainThread
}

fn (mut s ExMain) run() ! {
	mut p := unsafe { &ExecProbe(s.probe) }
	p.enter('main ${sync.thread_id()}', [])
	p.leave([])
}

fn test_main_thread_system_runs_on_caller() {
	mut probe := &ExecProbe{}
	mut w := exec_world()
	mut s := Schedule.new(schedule_label('Main'))
	for _ in 0 .. 3 {
		s.add_systems(system(ExMain{
			probe: probe
		}))
	}
	s.add_systems(system(ExReader{
		probe: probe
	}))
	s.run(mut w)
	me := 'main ${sync.thread_id()}'
	assert probe.order.filter(it.starts_with('main')).all(it == me)
}
