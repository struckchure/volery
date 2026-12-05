module ecs

import sync
import time
import volery.pkg.tasks

// Multi-threaded executor (Bevy's `MultiThreadedExecutor`). At build time
// each system gets a bitset of the systems it conflicts with, from its
// access; at run time a system starts when its predecessors have finished
// and it conflicts with nothing running. Exclusive systems and sync points
// run alone on the calling thread, which schedules and also runs pool jobs
// while it waits. Change ticks are taken on the calling thread, so systems
// running in parallel never touch the world's clock.

// ExecutorKind selects a schedule's executor (Bevy's `ExecutorKind`).
pub enum ExecutorKind {
	single_threaded
	multi_threaded
}

// LogLevel is how a schedule reports a build-time finding (Bevy's
// `LogLevel`).
pub enum LogLevel {
	ignore
	warn
	error
}

struct ExecPlan {
mut:
	conflicts [][]u64 // per system: bitset of systems it conflicts with
	main_only []bool  // exclusive systems and sync points
	indeg     []int
}

@[inline]
fn bit_test(b []u64, i int) bool {
	return b[i >> 6] & (u64(1) << (i & 63)) != 0
}

@[inline]
fn bit_set(mut b []u64, i int) {
	b[i >> 6] |= u64(1) << (i & 63)
}

@[inline]
fn bit_clear(mut b []u64, i int) {
	b[i >> 6] &= ~(u64(1) << (i & 63))
}

fn bits_intersect(a []u64, b []u64) bool {
	for i in 0 .. a.len {
		if a[i] & b[i] != 0 {
			return true
		}
	}
	return false
}

fn (s &Schedule) system_is_main_only(sys &BoxedSystem) bool {
	return is_apply_deferred(sys) || sys.meta.access.is_exclusive() || sys.meta.main_thread
}

// build_exec_plan computes conflicts and in-degrees, and reports
// ambiguities when the build settings ask for it.
fn (mut s Schedule) build_exec_plan() ! {
	n := s.executable.len
	words := (n + 63) / 64
	mut plan := ExecPlan{
		conflicts: [][]u64{len: n, init: []u64{len: words}}
		main_only: []bool{len: n}
		indeg:     []int{len: n}
	}
	mut access := []SystemAccess{cap: n}
	for i, sys in s.executable {
		plan.main_only[i] = s.system_is_main_only(sys)
		mut a := sys.meta.access
		a.extend(s.condition_access(i))
		access << a
	}
	for i in 0 .. n {
		for j in i + 1 .. n {
			a := s.executable[i]
			b := s.executable[j]
			conflict := is_apply_deferred(a) || is_apply_deferred(b)
				|| !access[i].is_compatible(unsafe { &access[j] })
			if conflict {
				bit_set(mut plan.conflicts[i], j)
				bit_set(mut plan.conflicts[j], i)
			}
		}
	}
	for i in 0 .. n {
		for t in s.succ[i] {
			plan.indeg[t]++
		}
	}
	s.plan = plan
	s.jobs = []&ExecJob{cap: n}
	for i in 0 .. n {
		s.jobs << &ExecJob{
			s: s
			i: i
		}
	}
	s.run_ticks = []u32{len: n}
	if s.settings.ambiguity_detection != .ignore {
		amb := s.conflicting_systems()
		if amb.len > 0 {
			mut lines := []string{}
			for p in amb {
				lines << ' -- ${p.a} and ${p.b}'
			}
			msg := '${amb.len} pairs of systems with conflicting data access have indeterminate execution order in schedule ${s.label}:\n${lines.join('\n')}'
			if s.settings.ambiguity_detection == .error {
				return ScheduleBuildError{
					kind:    .ambiguity
					message: msg
				}
			}
			logger.warn(msg)
		}
	}
}

// SystemPair is a pair of system names.
pub struct SystemPair {
pub:
	a string
	b string
}

// conflicting_systems returns the pairs of systems whose accesses conflict
// and that have no ordering between them (Bevy's ambiguity detection).
// Sync points are not reported. Valid after `initialize`.
pub fn (s &Schedule) conflicting_systems() []SystemPair {
	n := s.executable.len
	words := (n + 63) / 64
	mut reach := [][]u64{len: n, init: []u64{len: words}}
	for i := n - 1; i >= 0; i-- {
		for t in s.succ[i] {
			bit_set(mut reach[i], t)
			for w in 0 .. words {
				reach[i][w] |= reach[t][w]
			}
		}
	}
	mut out := []SystemPair{}
	for i in 0 .. n {
		a := s.executable[i]
		if is_apply_deferred(a) {
			continue
		}
		for j in i + 1 .. n {
			b := s.executable[j]
			if is_apply_deferred(b) || a.meta.access.is_compatible(&b.meta.access) {
				continue
			}
			if bit_test(reach[i], j) || bit_test(reach[j], i) {
				continue
			}
			if s.ambiguous_with_ok(a, b) {
				continue
			}
			out << SystemPair{a.meta.name, b.meta.name}
		}
	}
	return out
}

fn (s &Schedule) ambiguous_with_ok(a &BoxedSystem, b &BoxedSystem) bool {
	return a.meta.ambiguous_with_all || b.meta.ambiguous_with_all
}

@[heap]
struct ExecState {
mut:
	mu        &sync.Mutex
	wake      &sync.Semaphore
	indeg     []int
	running   []u64
	nrunning  int
	ready     []int
	completed int
	applied   []bool
	finished  []int // systems with deferred buffers, not yet applied
}

fn (mut st ExecState) finish(i int, succ []int, has_deferred bool) {
	st.mu.lock()
	bit_clear(mut st.running, i)
	st.nrunning--
	st.completed++
	for t in succ {
		st.indeg[t]--
		if st.indeg[t] == 0 {
			st.ready << t
		}
	}
	if has_deferred {
		st.finished << i
	}
	st.mu.unlock()
	st.wake.post()
}

fn (mut s Schedule) apply_finished(mut st ExecState, mut w World) {
	st.mu.lock()
	mut fin := st.finished.clone()
	st.finished.clear()
	st.mu.unlock()
	fin.sort()
	for i in fin {
		mut sys := s.executable[i]
		sys.apply_deferred(mut w)
	}
}

fn (mut s Schedule) run_multi_threaded(mut w World, mut pool tasks.TaskPool) {
	n := s.executable.len
	words := (n + 63) / 64
	mut st := &ExecState{
		mu:      sync.new_mutex()
		wake:    sync.new_semaphore()
		indeg:   s.plan.indeg.clone()
		running: []u64{len: words}
		applied: []bool{len: n}
	}
	for i in 0 .. n {
		if st.indeg[i] == 0 {
			st.ready << i
		}
	}
	s.run_state = st
	s.run_world = w
	defer {
		s.run_state = unsafe { nil }
		s.run_world = unsafe { nil }
	}
	me := pool.current_worker()
	handler := s.error_handler
	mut set_results := map[int]bool{}
	for {
		st.mu.lock()
		if st.completed == n {
			st.mu.unlock()
			break
		}
		st.ready.sort()
		mut local := -1
		mut keep := []int{cap: st.ready.len}
		mut launched := []int{}
		mut ticks := []u32{}
		mut skipped := []int{}
		for i in st.ready {
			if bits_intersect(s.plan.conflicts[i], st.running) {
				keep << i
				continue
			}
			if s.step_skip.len > 0 && s.step_skip[i] {
				skipped << i
				continue
			}
			// Conditions run here, on the scheduling thread, once nothing
			// conflicting with the system or its conditions is running.
			if !is_apply_deferred(s.executable[i])
				&& (s.exec_conds[i].len > 0 || s.exec_sets[i].len > 0)
				&& !s.should_run(i, mut w, mut set_results, handler) {
				skipped << i
				continue
			}
			if s.plan.main_only[i] {
				if local >= 0 || (s.executable[i].meta.access.is_exclusive()
					|| is_apply_deferred(s.executable[i])) && st.nrunning > 0 {
					keep << i
					continue
				}
				local = i
			} else {
				launched << i
				ticks << w.increment_change_tick().tick
			}
			bit_set(mut st.running, i)
			st.nrunning++
		}
		st.ready = keep
		for i in skipped {
			st.completed++
			for t in s.succ[i] {
				st.indeg[t]--
				if st.indeg[t] == 0 {
					st.ready << t
				}
			}
		}
		local_tick := if local >= 0 { w.increment_change_tick().tick } else { u32(0) }
		st.mu.unlock()
		for k, i in launched {
			s.run_ticks[i] = ticks[k]
			pool.spawn_data(exec_job, s.jobs[i])
		}
		if local >= 0 {
			mut sys := s.executable[local]
			if is_apply_deferred(sys) {
				s.apply_finished(mut st, mut w)
			} else {
				sys.run_at(mut w, local_tick) or { handler(err, sys.meta.name) }
			}
			st.finish(local, s.succ[local], sys.meta.has_deferred && !is_apply_deferred(sys))
			continue
		}
		if launched.len == 0 && skipped.len == 0 {
			if !pool.help(me) {
				st.wake.timed_wait(50 * time.microsecond)
			}
		}
	}
	s.apply_finished(mut st, mut w)
}

// ExecJob is the pool job's data for executable system `i`: made with the
// plan and reused by every run (a function and data, not a closure).
struct ExecJob {
	s &Schedule
	i int
}

// exec_job runs executable system `job.i` in the current multi-threaded run.
fn exec_job(data voidptr, _ int) {
	job := unsafe { &ExecJob(data) }
	mut s := job.s
	i := job.i
	mut sys := s.executable[i]
	mut st := s.run_state
	mut w := s.run_world
	sys.run_at(mut w, s.run_ticks[i]) or { s.error_handler(err, sys.meta.name) }
	st.finish(i, s.succ[i], sys.meta.has_deferred)
}

fn compute_pool_threads() int {
	return tasks.compute_pool().thread_num()
}

// MainThread is a marker param: a system with a `MainThread` field runs on
// the thread that runs the schedule (the main thread for `Main`), never on
// a pool worker. It replaces Bevy's `NonSend` / `NonSendMut` params, which
// exist for data that must stay on one thread (window handles, some C
// libraries).
pub struct MainThread {}

// system_param marks `MainThread` as SystemParam; it is never called.
pub fn (_ MainThread) system_param() {}

// init_param marks the system as main-thread only.
pub fn (mut m MainThread) init_param(mut _ World, mut meta SystemMeta, _ FieldInfo) ! {
	meta.main_thread = true
}

// fetch_param does nothing.
pub fn (mut m MainThread) fetch_param(mut _ World, _ &SystemMeta, _ FieldInfo) ! {}
