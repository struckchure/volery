module ecs

// A read-only view of a schedule's graph, for tools that describe
// schedules: `dev_tools.schedule_data` (Bevy's `ScheduleData`) and the
// remote protocol's `schedule.graph`. Indices are graph indices: systems in
// the order they were added, sets in the order they were first named.

// ScheduleNodeRef is a system or a set of a snapshot (Bevy's
// `ScheduleIndex`).
pub struct ScheduleNodeRef {
pub:
	is_set bool
	index  int
}

// ScheduleEdge is an edge between two nodes.
pub struct ScheduleEdge {
pub:
	from ScheduleNodeRef
	to   ScheduleNodeRef
}

// SystemSnapshot describes one system.
pub struct SystemSnapshot {
pub:
	name           string
	apply_deferred bool
	exclusive      bool
	// deferred: the system queues work for the next sync point.
	deferred          bool
	filtered_accesses []FilteredAccess
	conditions        []string
}

// SetSnapshot describes one system set and its run conditions.
pub struct SetSnapshot {
pub:
	name       string
	conditions []string
}

// ConflictSnapshot is a pair of systems with conflicting access and no
// order between them; `all` means they conflict on the whole world.
pub struct ConflictSnapshot {
pub:
	system_1   int
	system_2   int
	all        bool
	components []ComponentId
}

// ScheduleSnapshot is a schedule's systems, sets, edges and ambiguities.
pub struct ScheduleSnapshot {
pub:
	name       string
	systems    []SystemSnapshot
	sets       []SetSnapshot
	hierarchy  []ScheduleEdge // set -> member (system or set)
	dependency []ScheduleEdge // before -> after
	conflicts  []ConflictSnapshot
}

fn node_ref(n u64) ScheduleNodeRef {
	return ScheduleNodeRef{node_is_set(n), node_index(n)}
}

// snapshot initializes the schedule on `w` (systems, conditions and the
// build) and returns its description.
pub fn (mut s Schedule) snapshot(mut w World) !ScheduleSnapshot {
	s.initialize(mut w)!
	g := &s.graph
	mut systems := []SystemSnapshot{cap: g.systems.len}
	for i, sys in g.systems {
		conds := g.system_conds[i] or { []&BoxedCondition{} }
		systems << SystemSnapshot{
			name:              sys.meta.name
			apply_deferred:    is_apply_deferred(sys)
			exclusive:         sys.meta.access.is_exclusive()
			deferred:          sys.meta.has_deferred
			filtered_accesses: sys.meta.access.set.filtered_accesses.clone()
			conditions:        conds.map(it.meta.name)
		}
	}
	mut sets := []SetSnapshot{cap: g.sets.len}
	for i, sn in g.sets {
		conds := g.set_conds[i] or { []&BoxedCondition{} }
		sets << SetSnapshot{
			name:       sn.set.name
			conditions: conds.map(it.meta.name)
		}
	}
	mut hierarchy := []ScheduleEdge{}
	hg := g.hierarchy.graph()
	for n in hg.nodes() {
		for c in hg.neighbors(n) {
			hierarchy << ScheduleEdge{node_ref(n), node_ref(c)}
		}
	}
	mut dependency := []ScheduleEdge{}
	dg := g.dependency.graph()
	for n in dg.nodes() {
		for c in dg.neighbors(n) {
			dependency << ScheduleEdge{node_ref(n), node_ref(c)}
		}
	}
	return ScheduleSnapshot{
		name:       s.label.name
		systems:    systems
		sets:       sets
		hierarchy:  hierarchy
		dependency: dependency
		conflicts:  s.conflict_snapshots()
	}
}

// conflict_snapshots is `conflicting_systems` with graph indices and the
// conflicting components.
fn (s &Schedule) conflict_snapshots() []ConflictSnapshot {
	mut graph_index := map[voidptr]int{}
	for i, sys in s.graph.systems {
		graph_index[voidptr(sys)] = i
	}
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
	mut out := []ConflictSnapshot{}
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
			if bit_test(reach[i], j) || bit_test(reach[j], i) || s.ambiguous_with_ok(a, b) {
				continue
			}
			ai := graph_index[voidptr(a)] or { continue }
			bi := graph_index[voidptr(b)] or { continue }
			c := if a.meta.access.is_exclusive() || b.meta.access.is_exclusive() {
				AccessConflicts{
					all: true
				}
			} else {
				a.meta.access.set.combined.get_conflicts(&b.meta.access.set.combined)
			}
			out << ConflictSnapshot{
				system_1:   ai
				system_2:   bi
				all:        c.all
				components: c.ids
			}
		}
	}
	return out
}

// schedule_labels returns the labels of the world's schedules, sorted by
// name.
pub fn (w &World) schedule_labels() []ScheduleLabel {
	ss := w.get_schedules() or { return [] }
	mut names := ss.schedules.keys()
	names.sort()
	mut out := []ScheduleLabel{cap: names.len}
	for n in names {
		if sch := ss.schedules[n] {
			out << sch.label
		}
	}
	return out
}

// schedule_snapshot initializes the schedule labelled `label` and returns
// its description.
pub fn (mut w World) schedule_snapshot(label ScheduleLabel) !ScheduleSnapshot {
	ss := w.get_schedules() or { return error('The schedule with the label ${label} was not found.') }
	mut s := ss.get(label) or { return error('The schedule with the label ${label} was not found.') }
	return s.snapshot(mut w)
}

// schedule_is_empty reports whether the schedule labelled `label` has no
// systems (Bevy's `Schedules::get_empty_labels`).
pub fn (w &World) schedule_is_empty(label ScheduleLabel) bool {
	ss := w.get_schedules() or { return true }
	s := ss.get(label) or { return true }
	return s.graph.systems.len == 0
}
