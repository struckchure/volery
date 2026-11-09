module ecs

struct Pos {
mut:
	x f32
}

struct Tag {
	n int
}

struct Counts {
mut:
	changed []int // per frame: rows the watcher saw
	added   []int
}

fn counts(mut r Runner) &Counts {
	return r.world.resource[Counts]() or { panic('no Counts') }
}

fn runner_with(n int) &Runner {
	mut r := Runner.new()
	r.world.insert_resource(Counts{})
	for i in 0 .. n {
		e := r.world.spawn(Pos{f32(i)})
		r.world.insert(e, Tag{i}) or { panic(err) }
	}
	return r
}

// Watcher records how many rows changed / were added since its last run.
struct ChangedPos {
	p &Pos
	c Changed[Pos]
}

struct AddedPos {
	p &Pos
	a Added[Pos]
}

struct Watcher {
mut:
	changed Query[ChangedPos]
	added   Query[AddedPos]
	counts  ResMut[Counts]
}

fn (mut s Watcher) run() ! {
	mut c := s.counts.bypass()
	c.changed << s.changed.count()
	c.added << s.added.count()
}

struct PosRow {
mut:
	pos &Pos
}

// Yields every row through iter_mut without writing.
struct TouchAll {
mut:
	q Query[PosRow]
}

fn (mut s TouchAll) run() ! {
	for mut m in s.q.iter_mut() {
		_ = m
	}
}

// Reads every row through iter.
struct ReadAllRows {
mut:
	q Query[PosRow]
}

fn (mut s ReadAllRows) run() ! {
	for m in s.q.iter() {
		_ = m.pos.x
	}
}

fn test_plain_mut_marks_every_yielded_row() {
	mut r := runner_with(10)
	r.add_systems[TouchAll](.update)!
	r.add_systems[Watcher](.update)!
	r.update()
	r.update()
	r.update()
	// First run sees the spawns; later runs see TouchAll's marks.
	assert counts(mut r).changed == [10, 10, 10]
	assert counts(mut r).added == [10, 0, 0]
}

fn test_read_only_iteration_never_marks() {
	mut r := runner_with(10)
	r.add_systems[ReadAllRows](.update)!
	r.add_systems[Watcher](.update)!
	r.update()
	r.update()
	assert counts(mut r).changed == [10, 0]
}

struct MutRow {
	t &Tag
mut:
	pos Mut[Pos]
}

// Writes even rows with get_mut, odd rows with set_if_neq(same value),
// and every fifth row through bypass().
struct ExplicitWriter {
mut:
	q Query[MutRow]
}

fn (mut s ExplicitWriter) run() ! {
	for mut m in s.q.iter_mut() {
		n := m.t.n
		if n % 5 == 4 {
			mut p := m.pos.bypass()
			p.x += 100
		} else if n % 2 == 0 {
			mut p := m.pos.get_mut()
			p.x += 1
		} else {
			cur := *m.pos.get()
			assert !m.pos.set_if_neq(cur)
		}
	}
}

fn test_mut_marks_only_explicit_writes() {
	mut r := runner_with(10) // tags 0..9: even = 0,2,4,6,8; n%5==4 → 4, 9
	r.add_systems[ExplicitWriter](.update)!
	r.add_systems[Watcher](.update)!
	r.update()
	r.update()
	// Frame 2: get_mut on 0, 2, 6, 8 (4 goes through bypass); 9 bypass; odd
	// rows set_if_neq with an equal value.
	assert counts(mut r).changed == [10, 4]
}

struct SetIfNeqWriter {
mut:
	q     Query[MutRow]
	frame int // local state
}

// Frame 2 writes -1 into rows 0..2; frame 3 writes the same value again.
fn (mut s SetIfNeqWriter) run() ! {
	s.frame++
	if s.frame < 2 {
		return
	}
	for mut m in s.q.iter_mut() {
		if m.t.n < 3 {
			wrote := m.pos.set_if_neq(Pos{-1})
			assert wrote == (s.frame == 2)
		}
	}
}

fn test_set_if_neq_marks_only_when_different() {
	mut r := runner_with(10)
	r.add_systems[SetIfNeqWriter](.update)!
	r.add_systems[Watcher](.update)!
	r.update()
	r.update()
	r.update()
	assert counts(mut r).changed == [10, 3, 0]
}

struct RefRow {
	t &Tag
	p Ref[Pos]
}

struct RefReader {
mut:
	q      Query[RefRow]
	counts ResMut[Counts]
}

fn (mut s RefReader) run() ! {
	mut added := 0
	mut changed := 0
	for m in s.q.iter() {
		if m.p.is_added() {
			added++
		}
		if m.p.is_changed() {
			changed++
		}
		assert m.p.last_changed() > 0
	}
	mut c := s.counts.bypass()
	c.added << added
	c.changed << changed
}

struct BumpFirst {
mut:
	q Query[MutRow]
}

fn (mut s BumpFirst) run() ! {
	for mut m in s.q.iter_mut() {
		if m.t.n == 0 {
			mut p := m.pos.get_mut()
			p.x += 1
		}
	}
}

fn test_ref_reports_ticks_without_filtering() {
	mut r := runner_with(5)
	r.add_systems[BumpFirst](.update)!
	r.add_systems[RefReader](.update)!
	r.update()
	r.update()
	assert counts(mut r).added == [5, 0]
	assert counts(mut r).changed == [5, 1]
}

fn test_insert_replace_changes_but_does_not_add() {
	mut w := World.new()
	e := w.spawn(Pos{1})
	w.increment_change_tick()
	mut q := Query.new[AddedPos](mut w)
	mut qc := Query.new[ChangedPos](mut w)
	q.last_run = w.change_tick
	qc.last_run = w.change_tick
	w.increment_change_tick()
	w.insert(e, Pos{2})!
	q.this_run = w.change_tick
	qc.this_run = w.change_tick
	assert q.count() == 0
	assert qc.count() == 1
}

struct EitherChanged {
	t      &Tag
	either Or[TagOrPos]
}

struct TagOrPos {
	a Changed[Pos]
	b Changed[Tag]
}

fn test_or_of_changed_filters() {
	mut w := World.new()
	mut es := []Entity{}
	for i in 0 .. 6 {
		e := w.spawn(Pos{f32(i)})
		w.insert(e, Tag{i})!
		es << e
	}
	mut q := Query.new[EitherChanged](mut w)
	q.last_run = w.increment_change_tick()
	w.increment_change_tick()
	w.insert(es[1], Pos{9})!
	w.insert(es[4], Tag{9})!
	q.this_run = w.change_tick
	mut seen := []u32{}
	for m in q.iter() {
		seen << u32(m.t.n)
	}
	seen.sort()
	assert seen == [u32(1), 9]
}

fn test_is_newer_handles_wraparound() {
	assert is_newer(5, 3, 10)
	assert !is_newer(3, 3, 10)
	assert !is_newer(2, 3, 10)
	// The clock wrapped: last_run near u32 max, tick and this_run after zero.
	assert is_newer(2, u32(0xffff_fff0), 5)
	assert !is_newer(u32(0xffff_ffe0), u32(0xffff_fff0), 5)
}

fn test_tick_wrapper_layout() {
	// The query writes Ref / Mut / Res / ResMut fields at fixed offsets.
	r := Ref[Pos]{}
	base := u64(voidptr(&r))
	assert u64(voidptr(&r.added)) - base == tick_ref_added_offset
	assert u64(voidptr(&r.changed)) - base == tick_ref_changed_offset
	assert u64(voidptr(&r.last_run)) - base == tick_ref_last_run_offset
	assert u64(voidptr(&r.this_run)) - base == tick_ref_this_run_offset
	assert sizeof(Mut[Pos]) == sizeof(Ref[Pos])
	assert sizeof(Res[Pos]) == sizeof(Ref[Pos])
	assert sizeof(ResMut[Pos]) == sizeof(Ref[Pos])
}

// --- Port of examples/ecs/change_detection.rs ---------------------------
//
// Bevy's example changes each component with 10% probability per frame
// through `set_if_neq`, in two systems, changes a resource the same way, and
// a fourth system prints what `Changed<MyComponent>` and `Res::is_changed`
// report. The port replaces randomness with fixed rules so the expected
// output is exact: the detector must report exactly the rows that really
// changed since its last run, not every row (D9's reason for `Mut[T]`).

struct MyComponent {
	v f32
}

struct MyResource {
	v f32
}

struct Frame {
mut:
	n int
}

struct Report {
mut:
	really_changed map[u32]bool // entities whose value changed this frame
	resource_set   bool
	lines          []string
	mismatches     int
}

struct Setup {
mut:
	world WorldAccess
}

fn (mut s Setup) run() ! {
	mut w := s.world.get()
	for _ in 0 .. 40 {
		w.spawn(MyComponent{0})
	}
	w.insert_resource(MyResource{0})
}

struct Advance {
mut:
	frame  ResMut[Frame]
	report ResMut[Report]
}

fn (mut s Advance) run() ! {
	s.frame.get_mut().n++
	mut rep := s.report.bypass()
	rep.really_changed = map[u32]bool{}
	rep.resource_set = false
}

struct ChangeView {
	e Entity
mut:
	c Mut[MyComponent]
}

struct ChangeComponent {
mut:
	q      Query[ChangeView]
	frame  Res[Frame]
	report ResMut[Report]
}

fn (mut s ChangeComponent) run() ! {
	n := s.frame.get().n
	for mut m in s.q.iter_mut() {
		if (int(m.e.index) + n) % 10 == 0 {
			// Values repeat every third frame, so some writes are equal.
			if m.c.set_if_neq(MyComponent{f32(n / 3)}) {
				mut rep := s.report.bypass()
				rep.really_changed[m.e.index] = true
			}
		}
	}
}

struct ChangeComponent2 {
mut:
	q      Query[ChangeView]
	frame  Res[Frame]
	report ResMut[Report]
}

fn (mut s ChangeComponent2) run() ! {
	n := s.frame.get().n
	for mut m in s.q.iter_mut() {
		if (int(m.e.index) * 7 + n) % 10 == 3 {
			if m.c.set_if_neq(MyComponent{f32(n / 3)}) {
				mut rep := s.report.bypass()
				rep.really_changed[m.e.index] = true
			}
		}
	}
}

struct ChangeResource {
mut:
	res    ResMut[MyResource]
	frame  Res[Frame]
	report ResMut[Report]
}

fn (mut s ChangeResource) run() ! {
	n := s.frame.get().n
	if n % 4 == 0 && s.res.set_if_neq(MyResource{f32(n / 8)}) {
		mut rep := s.report.bypass()
		rep.resource_set = true
	}
}

struct DetectView {
	e Entity
	c Ref[MyComponent]
	f Changed[MyComponent]
}

struct ChangeDetection {
mut:
	changed Query[DetectView]
	res     Res[MyResource]
	frame   Res[Frame]
	report  ResMut[Report]
}

fn (mut s ChangeDetection) run() ! {
	n := s.frame.get().n
	mut rep := s.report.bypass()
	mut seen := 0
	mut added := 0
	for m in s.changed.iter() {
		seen++
		if m.c.is_added() {
			added++
		}
		if n > 1 && m.e.index !in rep.really_changed {
			rep.mismatches++
		}
	}
	expected := if n == 1 { 40 } else { rep.really_changed.len }
	if seen != expected {
		rep.mismatches++
	}
	res_expected := n == 1 || rep.resource_set
	if s.res.is_changed() != res_expected {
		rep.mismatches++
	}
	rep.lines << 'frame ${n}: ${seen} changed (${added} added), resource changed: ${s.res.is_changed()}'
}

fn test_change_detection_example_port() {
	mut r := Runner.new()
	r.world.insert_resource(Frame{})
	r.world.insert_resource(Report{})
	r.add_systems[Setup](.startup)!
	r.add_systems[Advance](.update)!
	r.add_systems[ChangeComponent](.update)!
	r.add_systems[ChangeComponent2](.update)!
	r.add_systems[ChangeResource](.update)!
	r.add_systems[ChangeDetection](.update)!
	for _ in 0 .. 30 {
		r.update()
	}
	assert r.errors.len == 0, r.errors.str()
	rep := r.world.resource[Report]() or { panic('no Report') }
	assert rep.mismatches == 0, rep.lines.join('\n')
	assert rep.lines[0] == 'frame 1: 40 changed (40 added), resource changed: true'
	// Over 30 frames some rows changed and some frames saw nothing: the
	// detector is not reporting every row every frame.
	totals := rep.lines[1..].map(it.all_after('frame ').all_after(': ').all_before(' changed').int())
	assert totals.any(it == 0)
	assert totals.any(it > 0)
	assert totals.all(it < 40)
}
