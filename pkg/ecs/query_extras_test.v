module ecs

// Query extras tests (adapted from Bevy's `query/mod.rs` combination and
// sort tests, `entity_disabling.rs` `Allow`).

struct Qx {
	v int
}

struct QxItem {
	x &Qx
}

struct QxAllowItem {
	x     &Qx
	allow Allow[Disabled]
}

fn test_iter_combinations() {
	mut w := World.new()
	for i in 0 .. 4 {
		w.spawn(Qx{i})
	}
	mut q := w.query[QxItem]().query(w)
	pairs := q.iter_combinations()
	assert pairs.len == 6
}

fn test_sort_by() {
	mut w := World.new()
	for i in [3, 1, 2] {
		w.spawn(Qx{i})
	}
	mut q := w.query[QxItem]().query(w)
	sorted := q.sort_by(fn (a &QxItem, b &QxItem) int {
		return a.x.v - b.x.v
	})
	assert sorted.map(it.x.v) == [1, 2, 3]
}

fn test_allow_disabled() {
	mut w := World.new()
	w.spawn(Qx{1})
	e := w.spawn(Qx{2})
	w.insert(e, Disabled{})!
	assert w.query[QxItem]().count(w) == 1
	assert w.query[QxAllowItem]().count(w) == 2
}
