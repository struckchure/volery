module ecs

import volery.pkg.tasks
import volery.pkg.log as vlog

// Schedules (Bevy's schedule/), with the Phase 2 subset of ordering:
// `before` / `after` between systems and sets, `chain`, `group`, `in_set`,
// `configure_sets` (nested sets, ordering, chained sets), automatic sync
// points, single- and multi-threaded executors (executor.v) and ambiguity
// detection. Run conditions and weak edges are Phase 3 T3.
//
// Bevy's labels are types with derived traits; Volery's are values:
// `ecs.schedule_label('Update')`, `ecs.set(MySet.a)`, `ecs.system_set[S]()`.

// ScheduleLabel names a schedule; two labels with the same name are the
// same schedule (Bevy's interned `ScheduleLabel`).
pub struct ScheduleLabel {
pub:
	name string
}

// schedule_label returns the label `name`.
pub fn schedule_label(name string) ScheduleLabel {
	return ScheduleLabel{name}
}

// str returns the label's name.
pub fn (l ScheduleLabel) str() string {
	return l.name
}

// default_schedule_label is the label of `Schedule.new()` (Bevy's
// `DefaultSchedule`).
pub const default_schedule_label = ScheduleLabel{'DefaultSchedule'}

// SystemSetKind says what a set is.
pub enum SystemSetKind {
	named       // a value: an enum variant or a unit struct
	system_type // every system of one type (Bevy's `SystemTypeSet`)
	anonymous   // a group's own set, for its collective `run_if`
}

// SystemSet names a group of systems (Bevy's `SystemSet`).
pub struct SystemSet {
pub:
	key  string
	name string
	kind SystemSetKind
}

// set makes a set from an enum value or a struct value: `ecs.set(MySet.a)`.
pub fn set[E](e E) SystemSet {
	$if E is $enum {
		return SystemSet{
			key:  'e${typeof[E]().idx}:${int(e)}'
			name: '${E.name}.${e}'
		}
	} $else {
		return SystemSet{
			key:  's${typeof[E]().idx}'
			name: E.name
		}
	}
}

// system_set returns the set of every system of type `S` (Bevy's system
// type set): order against a system with `after(ecs.system_set[S]())`.
pub fn system_set[S]() SystemSet {
	return SystemSet{
		key:  't${typeof[S]().idx}'
		name: 'SystemTypeSet<${S.name}>'
		kind: .system_type
	}
}

fn type_set_of(sys &BoxedSystem) SystemSet {
	return SystemSet{
		key:  't${sys.type_idx}'
		name: 'SystemTypeSet<${sys.meta.name}>'
		kind: .system_type
	}
}

// ApplyDeferred is an explicit sync point: running it applies the commands
// of the systems before it (Bevy's `ApplyDeferred`). The builder also
// inserts it automatically between a system with commands and a system
// ordered after it.
pub struct ApplyDeferred {}

// run does nothing; the executor applies deferred commands when it
// reaches an `ApplyDeferred`.
pub fn (mut a ApplyDeferred) run() ! {}

// apply_deferred returns an explicit sync point for `chain([...])`.
pub fn apply_deferred() SystemConfig {
	return system(ApplyDeferred{})
}

fn is_apply_deferred(sys &BoxedSystem) bool {
	return sys.type_idx == typeof[ApplyDeferred]().idx
}

// before orders the system before every system of `s`.
pub fn (c SystemConfig) before(s SystemSet) SystemConfig {
	mut out := c
	out.before << s
	return out
}

// after orders the system after every system of `s`.
pub fn (c SystemConfig) after(s SystemSet) SystemConfig {
	mut out := c
	out.after << s
	return out
}

// in_set puts the system in `s`.
pub fn (c SystemConfig) in_set(s SystemSet) SystemConfig {
	mut out := c
	out.in_sets << s
	return out
}

// run_if runs the system only when `cond` is true (Bevy's `run_if`).
pub fn (c SystemConfig) run_if(cond Condition) SystemConfig {
	mut out := c
	out.conditions << cond
	return out
}

// before_weak orders the system before `s` only where their accesses
// conflict (Bevy's `before_ignore_deferred`-free weak edge, 0.20).
pub fn (c SystemConfig) before_weak(s SystemSet) SystemConfig {
	mut out := c
	out.before_weak << s
	return out
}

// after_weak orders the system after `s` only where their accesses
// conflict.
pub fn (c SystemConfig) after_weak(s SystemSet) SystemConfig {
	mut out := c
	out.after_weak << s
	return out
}

// ambiguous_with_all hides the system from ambiguity reports.
pub fn (c SystemConfig) ambiguous_with_all() SystemConfig {
	mut out := c
	out.system.meta.ambiguous_with_all = true
	return out
}

// IntoSystemConfigs is a system or a group of them.
pub type IntoSystemConfigs = SystemConfig | SystemConfigs

// SystemConfigs is a group of systems, ordered (`chain`) or not (`group`),
// with options applied to every member (Bevy's tuple configs).
pub struct SystemConfigs {
pub mut:
	items   []IntoSystemConfigs
	chained bool
	// weak makes the chain's edges weak (`chain_weak`); ignore_deferred
	// keeps sync points off them (`chain_ignore_deferred`).
	weak            bool
	ignore_deferred bool
	in_sets         []SystemSet
	before          []SystemSet
	after           []SystemSet
	conditions      []Condition // collective: evaluated once for the group
	distributive    []Condition // copied to every member
}

// chain runs `items` in order (Bevy's `(a, b, c).chain()`).
pub fn chain(items []IntoSystemConfigs) SystemConfigs {
	return SystemConfigs{
		items:   items
		chained: true
	}
}

// chain_weak orders `items` only where neighbours conflict (Bevy 0.20's
// `chain_weak`).
pub fn chain_weak(items []IntoSystemConfigs) SystemConfigs {
	return SystemConfigs{
		items:   items
		chained: true
		weak:    true
	}
}

// chain_ignore_deferred orders `items` without sync points between them
// (Bevy's `chain_ignore_deferred`).
pub fn chain_ignore_deferred(items []IntoSystemConfigs) SystemConfigs {
	return SystemConfigs{
		items:           items
		chained:         true
		ignore_deferred: true
	}
}

// run_if runs the whole group only when `cond` is true; the condition is
// evaluated once per schedule run (Bevy's collective `run_if`).
pub fn (c SystemConfigs) run_if(cond Condition) SystemConfigs {
	mut out := c
	out.conditions << cond
	return out
}

// distributive_run_if gives every system of the group its own copy of
// `cond` (Bevy's `distributive_run_if`).
pub fn (c SystemConfigs) distributive_run_if(cond Condition) SystemConfigs {
	mut out := c
	out.distributive << cond
	return out
}

// group gathers `items` without ordering them (a Rust tuple of systems).
pub fn group(items []IntoSystemConfigs) SystemConfigs {
	return SystemConfigs{
		items: items
	}
}

// before orders every system of the group before `s`.
pub fn (c SystemConfigs) before(s SystemSet) SystemConfigs {
	mut out := c
	out.before << s
	return out
}

// after orders every system of the group after `s`.
pub fn (c SystemConfigs) after(s SystemSet) SystemConfigs {
	mut out := c
	out.after << s
	return out
}

// in_set puts every system of the group in `s`.
pub fn (c SystemConfigs) in_set(s SystemSet) SystemConfigs {
	mut out := c
	out.in_sets << s
	return out
}

// SetConfig configures one set: its parent sets and its ordering.
pub struct SetConfig {
pub mut:
	set        SystemSet
	in_sets    []SystemSet
	before     []SystemSet
	after      []SystemSet
	conditions []Condition
}

// run_if runs the set's systems only when `cond` is true, evaluated once
// per schedule run.
pub fn (c SetConfig) run_if(cond Condition) SetConfig {
	mut out := c
	out.conditions << cond
	return out
}

// run_if is `set.config().run_if(cond)`.
pub fn (s SystemSet) run_if(cond Condition) SetConfig {
	return s.config().run_if(cond)
}

// before orders the set before `s`.
pub fn (s SystemSet) before(other SystemSet) SetConfig {
	return SetConfig{
		set:    s
		before: [other]
	}
}

// after orders the set after `s`.
pub fn (s SystemSet) after(other SystemSet) SetConfig {
	return SetConfig{
		set:   s
		after: [other]
	}
}

// in_set puts the set inside `s`.
pub fn (s SystemSet) in_set(other SystemSet) SetConfig {
	return SetConfig{
		set:     s
		in_sets: [other]
	}
}

// config returns the set with no options.
pub fn (s SystemSet) config() SetConfig {
	return SetConfig{
		set: s
	}
}

// before adds an ordering to a set config.
pub fn (c SetConfig) before(other SystemSet) SetConfig {
	mut out := c
	out.before << other
	return out
}

// after adds an ordering to a set config.
pub fn (c SetConfig) after(other SystemSet) SetConfig {
	mut out := c
	out.after << other
	return out
}

// in_set adds a parent set to a set config.
pub fn (c SetConfig) in_set(other SystemSet) SetConfig {
	mut out := c
	out.in_sets << other
	return out
}

// IntoSetConfigs is a set, a set config or a group of them.
pub type IntoSetConfigs = SystemSet | SetConfig | SetConfigs

// SetConfigs is a group of set configs, chained or not.
pub struct SetConfigs {
pub mut:
	items   []IntoSetConfigs
	chained bool
}

// chain_sets orders `items` one after another (Bevy's
// `(A, B, C).chain()` on sets).
pub fn chain_sets(items []IntoSetConfigs) SetConfigs {
	return SetConfigs{
		items:   items
		chained: true
	}
}

// group_sets configures `items` without ordering them.
pub fn group_sets(items []IntoSetConfigs) SetConfigs {
	return SetConfigs{
		items: items
	}
}

// ScheduleBuildErrorKind is the kind of a schedule build failure (Bevy's
// `ScheduleBuildError` variants).
pub enum ScheduleBuildErrorKind {
	hierarchy_loop
	hierarchy_cycle
	dependency_loop
	dependency_cycle
	flat_dependency_cycle
	system_type_set_ambiguity
	cross_dependency
	sets_have_order_but_intersect
	configure_system_type_set
	ambiguity
}

// ScheduleBuildError explains why a schedule cannot be built.
pub struct ScheduleBuildError {
	Error
pub:
	kind    ScheduleBuildErrorKind
	message string
}

// msg returns the description.
pub fn (e ScheduleBuildError) msg() string {
	return e.message
}

// ScheduleBuildSettings configures the builder (Bevy's struct).
pub struct ScheduleBuildSettings {
pub mut:
	auto_insert_apply_deferred bool = true
	// ambiguity_detection reports conflicting systems with no order
	// between them (Bevy's default: ignore).
	ambiguity_detection LogLevel = .ignore
}

struct SetNode {
	set SystemSet
}

// ScheduleGraph holds a schedule's systems, sets and edges (Bevy's
// `ScheduleGraph`).
pub struct ScheduleGraph {
mut:
	systems    []&BoxedSystem
	sets       []SetNode
	set_index  map[string]int
	hierarchy  Dag
	dependency Dag
	errors     []ScheduleBuildError // configuration errors raised at build
	// Conditions by system index and by set index.
	system_conds map[int][]&BoxedCondition
	set_conds    map[int][]&BoxedCondition
	// Node-level edges that become system edges only where accesses
	// conflict, and edges that never get a sync point.
	weak_edges    [][]u64
	no_sync_edges [][]u64
	anon_sets     int
	groups        map[u64][]u64 // set node -> member systems, after build
}

// members returns the systems of a node: itself for a system, its
// members for a set.
fn (g &ScheduleGraph) members(n u64, groups map[u64][]u64) []u64 {
	if node_is_set(n) {
		return groups[n] or { []u64{} }
	}
	return [n]
}

fn (mut g ScheduleGraph) set_node(s SystemSet) u64 {
	if i := g.set_index[s.key] {
		return node_set(i)
	}
	i := g.sets.len
	g.sets << SetNode{s}
	g.set_index[s.key] = i
	n := node_set(i)
	g.hierarchy.add_node(n)
	g.dependency.add_node(n)
	return n
}

fn (mut g ScheduleGraph) add_system_node(sys &BoxedSystem) u64 {
	i := g.systems.len
	g.systems << sys
	n := node_system(i)
	g.hierarchy.add_node(n)
	g.dependency.add_node(n)
	ts := g.set_node(type_set_of(sys))
	g.hierarchy.add_edge(ts, n)
	return n
}

// add_configs adds systems with inherited options and returns their nodes.
fn (mut g ScheduleGraph) add_configs(c IntoSystemConfigs, in_sets []SystemSet, before []SystemSet, after []SystemSet, distributive []Condition) []u64 {
	match c {
		SystemConfig {
			n := g.add_system_node(c.system)
			for s in in_sets {
				g.hierarchy.add_edge(g.set_node(s), n)
			}
			for s in c.in_sets {
				g.hierarchy.add_edge(g.set_node(s), n)
			}
			for s in before {
				g.dependency.add_edge(n, g.set_node(s))
			}
			for s in c.before {
				g.dependency.add_edge(n, g.set_node(s))
			}
			for s in after {
				g.dependency.add_edge(g.set_node(s), n)
			}
			for s in c.after {
				g.dependency.add_edge(g.set_node(s), n)
			}
			for s in c.before_weak {
				g.weak_edges << [n, g.set_node(s)]
			}
			for s in c.after_weak {
				g.weak_edges << [g.set_node(s), n]
			}
			mut conds := []&BoxedCondition{}
			for cond in c.conditions {
				conds << cond.instance()
			}
			for cond in distributive {
				conds << cond.instance()
			}
			if conds.len > 0 {
				g.system_conds[node_index(n)] = conds
			}
			return [n]
		}
		SystemConfigs {
			mut sets := in_sets.clone()
			sets << c.in_sets
			if c.conditions.len > 0 {
				g.anon_sets++
				anon := SystemSet{
					key:  'anon:${g.anon_sets}'
					name: 'AnonymousSet(${g.anon_sets})'
					kind: .anonymous
				}
				sn := g.set_node(anon)
				g.set_conds[node_index(sn)] = c.conditions.map(it.instance())
				sets << anon
			}
			mut dist := distributive.clone()
			dist << c.distributive
			mut bs := before.clone()
			bs << c.before
			mut as_ := after.clone()
			as_ << c.after
			mut all := []u64{}
			mut prev := []u64{}
			for item in c.items {
				nodes := g.add_configs(item, sets, bs, as_, dist)
				if c.chained {
					for a in prev {
						for b in nodes {
							if c.weak {
								g.weak_edges << [a, b]
							} else {
								g.dependency.add_edge(a, b)
								if c.ignore_deferred {
									g.no_sync_edges << [a, b]
								}
							}
						}
					}
				}
				prev = nodes.clone()
				all << nodes
			}
			return all
		}
	}
}

// add_set_configs configures sets and returns their nodes.
fn (mut g ScheduleGraph) add_set_configs(c IntoSetConfigs) []u64 {
	match c {
		SystemSet {
			return g.add_set_configs(c.config())
		}
		SetConfig {
			if c.set.kind == .system_type {
				g.errors << ScheduleBuildError{
					kind:    .configure_system_type_set
					message: 'configuring system type sets is not allowed: ${c.set.name}'
				}
				return []
			}
			n := g.set_node(c.set)
			if c.conditions.len > 0 {
				mut list := g.set_conds[node_index(n)] or { []&BoxedCondition{} }
				for cond in c.conditions {
					list << cond.instance()
				}
				g.set_conds[node_index(n)] = list
			}
			for s in c.in_sets {
				g.hierarchy.add_edge(g.set_node(s), n)
			}
			for s in c.before {
				g.dependency.add_edge(n, g.set_node(s))
			}
			for s in c.after {
				g.dependency.add_edge(g.set_node(s), n)
			}
			return [n]
		}
		SetConfigs {
			mut all := []u64{}
			mut prev := []u64{}
			for item in c.items {
				nodes := g.add_set_configs(item)
				if c.chained {
					for a in prev {
						for b in nodes {
							g.dependency.add_edge(a, b)
						}
					}
				}
				prev = nodes.clone()
				all << nodes
			}
			return all
		}
	}
}

// node_name names a node for error messages.
fn (g &ScheduleGraph) node_name(n u64) string {
	if node_is_set(n) {
		return 'set `${g.sets[node_index(n)].set.name}`'
	}
	return 'system `${g.systems[node_index(n)].meta.name}`'
}

fn (g &ScheduleGraph) sort_error(err IError, loop_kind ScheduleBuildErrorKind, cycle_kind ScheduleBuildErrorKind, what string) ScheduleBuildError {
	if err is ToposortError {
		names := err.cycles.map(it.map(g.node_name(it)).join(' -> ')).join('; ')
		if err.is_loop {
			return ScheduleBuildError{
				kind:    loop_kind
				message: '${g.node_name(err.cycles[0][0])} has a ${what} loop: it depends on itself'
			}
		}
		return ScheduleBuildError{
			kind:    cycle_kind
			message: 'schedule has a ${what} cycle: ${names}'
		}
	}
	return ScheduleBuildError{
		kind:    cycle_kind
		message: err.msg()
	}
}

// systems_in_set returns the systems in set `s` (directly or through
// nested sets).
pub fn (mut g ScheduleGraph) systems_in_set(s SystemSet) ![]&BoxedSystem {
	i := g.set_index[s.key] or { return error('set ${s.name} is not in the schedule') }
	groups := g.hierarchy.group_by_key(node_is_set)!
	return (groups[node_set(i)] or { []u64{} }).map(g.systems[node_index(it)])
}

// build checks the graph and returns the systems in run order, with sync
// points inserted.
fn (mut g ScheduleGraph) build(settings ScheduleBuildSettings) !([]&BoxedSystem, [][]int) {
	if g.errors.len > 0 {
		return g.errors[0]
	}
	g.hierarchy.toposort() or {
		return g.sort_error(err, .hierarchy_loop, .hierarchy_cycle, 'hierarchy')
	}
	g.dependency.toposort() or {
		return g.sort_error(err, .dependency_loop, .dependency_cycle, 'dependency')
	}
	groups := g.hierarchy.group_by_key(node_is_set)!
	// Ordering against a system type set with several systems is ambiguous.
	for i, sn in g.sets {
		if sn.set.kind != .system_type {
			continue
		}
		n := node_set(i)
		members := groups[n] or { []u64{} }
		if members.len > 1
			&& (g.dependency.graph.neighbors(n).len > 0 || g.dependency.graph.incoming(n).len > 0) {
			return ScheduleBuildError{
				kind:    .system_type_set_ambiguity
				message: 'Tried to order against `${sn.set.name}` in a schedule that has more than one `${sn.set.name}` instance. `${sn.set.name}` is a `SystemTypeSet` and cannot be used for ordering if ambiguous. Use a different set without this restriction.'
			}
		}
	}
	hier := g.hierarchy.analyze()!
	dep := g.dependency.analyze()!
	dep.check_for_cross_dependencies(&hier) or {
		return ScheduleBuildError{
			kind:    .cross_dependency
			message: '${err.msg()}: a set and its own member cannot be ordered against each other'
		}
	}
	mut set_groups := map[u64][]u64{}
	for k, v in groups {
		if node_is_set(k) {
			set_groups[k] = v
		}
	}
	dep.check_for_overlapping_groups(set_groups) or {
		return ScheduleBuildError{
			kind:    .sets_have_order_but_intersect
			message: err.msg()
		}
	}
	mut flat := g.flatten_dependencies(set_groups)
	// Weak edges become system edges only between conflicting systems.
	for e in g.weak_edges {
		for x in g.members(e[0], groups) {
			for y in g.members(e[1], groups) {
				if x != y && !g.systems[node_index(x)].meta.access.is_compatible(&g.systems[node_index(y)].meta.access) {
					flat.add_edge(x, y)
				}
			}
		}
	}
	mut no_sync := map[string]bool{}
	for e in g.no_sync_edges {
		for x in g.members(e[0], groups) {
			for y in g.members(e[1], groups) {
				no_sync['${x}-${y}'] = true
			}
		}
	}
	g.groups = groups.clone()
	flat.toposort() or {
		return g.sort_error(err, .flat_dependency_cycle, .flat_dependency_cycle, 'flattened dependency')
	}
	if settings.auto_insert_apply_deferred {
		g.insert_sync_points(mut flat, no_sync)!
	}
	order := flat.toposort() or {
		return g.sort_error(err, .flat_dependency_cycle, .flat_dependency_cycle, 'flattened dependency')
	}
	mut pos := map[u64]int{}
	for i, n in order {
		pos[n] = i
	}
	mut succ := [][]int{len: order.len}
	for i, n in order {
		for t in flat.neighbors(n) {
			succ[i] << pos[t]
		}
	}
	return order.map(g.systems[node_index(it)]), succ
}

// flatten_dependencies turns the system-and-set dependency graph into a
// system graph: an edge to or from a set becomes edges to or from its
// systems, and an empty set passes its incoming edges to its outgoing
// ones.
fn (g &ScheduleGraph) flatten_dependencies(groups map[u64][]u64) DiGraph {
	mut dep := g.dependency.graph
	mut work := DiGraph{}
	for n in dep.nodes {
		work.add_node(n)
	}
	for a in dep.nodes {
		for b in dep.neighbors(a) {
			work.add_edge(a, b)
		}
	}
	for n in dep.nodes {
		if node_is_set(n) && (groups[n] or { []u64{} }).len == 0 {
			for a in work.incoming(n) {
				for b in work.neighbors(n) {
					work.add_edge(a, b)
				}
			}
		}
	}
	return flatten_groups(work, groups, node_is_set)
}

// insert_sync_points adds `ApplyDeferred` systems on edges after systems
// with deferred params (Bevy's `AutoInsertApplyDeferredPass`): each system
// gets a distance (sync points before it); an edge between different
// distances gets the sync point of the target's distance, reusing an
// explicit `ApplyDeferred` at that distance.
fn (mut g ScheduleGraph) insert_sync_points(mut flat DiGraph, no_sync map[string]bool) ! {
	topo := flat.toposort()!
	mut distance := map[u64]int{}
	mut explicit := map[int]u64{}
	for n in topo {
		d := distance[n] or { 0 }
		sys := g.systems[node_index(n)]
		mut needs_sync := false
		if is_apply_deferred(sys) {
			explicit[d] = n
		} else {
			needs_sync = sys.meta.has_deferred
		}
		for t in flat.neighbors(n) {
			ignored := no_sync['${n}-${t}']
			weight := if (needs_sync && !ignored) || is_apply_deferred(g.systems[node_index(t)]) {
				1
			} else {
				0
			}
			td := distance[t] or { 0 }
			if d + weight > td {
				distance[t] = d + weight
			}
		}
	}
	mut auto := map[int]u64{}
	for n in topo {
		d := distance[n] or { 0 }
		for t in flat.neighbors(n).clone() {
			td := distance[t] or { 0 }
			if d == td || is_apply_deferred(g.systems[node_index(t)]) || no_sync['${n}-${t}'] {
				continue
			}
			sync := explicit[td] or {
				auto[td] or {
					mut cfg := system(ApplyDeferred{})
					g.systems << cfg.system
					s := node_system(g.systems.len - 1)
					auto[td] = s
					s
				}
			}
			flat.add_edge(n, sync)
			flat.add_edge(sync, t)
			flat.remove_edge(n, t)
		}
	}
}

// Schedule is a set of systems and their ordering (Bevy's `Schedule`).
@[heap]
pub struct Schedule {
pub:
	label ScheduleLabel
pub mut:
	settings ScheduleBuildSettings
	// error_handler receives errors from systems (`Skipped` included); it
	// defaults to `default_error_handler` (Phase 3 adds the
	// `FallbackErrorHandler` resource).
	error_handler fn (err IError, system string) = default_error_handler
	// executor picks the executor (Bevy's `ExecutorKind`); the
	// multi-threaded one falls back to single-threaded when the compute
	// pool has no workers (`-d volery_single_threaded`).
	executor ExecutorKind = .multi_threaded
mut:
	graph      ScheduleGraph
	executable []&BoxedSystem
	succ       [][]int // successors of each executable system
	// Per executable system: its own conditions, and the sets (indices
	// into set_conds) whose conditions gate it.
	exec_conds [][]&BoxedCondition
	exec_sets  [][]int
	step_skip  []bool // systems stepping skips this run (empty: none)
	plan       ExecPlan
	changed    bool = true
	// One pool job per executable system, made with the plan and reused by
	// every run: a function and data, not a closure (closures are never
	// freed, and on wasm32 each holds a slot of a fixed pool). A run
	// stores its state, world and launch ticks here for the jobs.
	jobs      []&ExecJob
	run_state &ExecState = unsafe { nil }
	run_world &World     = unsafe { nil }
	run_ticks []u32
	// The wrapper around the world's `FallbackErrorHandler`, made once per
	// handler rather than once per run.
	fallback_fn      voidptr
	fallback_handler fn (err IError, system string) = default_error_handler
}

// Schedule.new returns an empty schedule labelled `label`.
pub fn Schedule.new(label ScheduleLabel) &Schedule {
	return &Schedule{
		label: label
	}
}

// add_systems adds systems (a system, a `chain` or a `group`).
pub fn (mut s Schedule) add_systems(configs ...IntoSystemConfigs) &Schedule {
	for c in configs {
		s.graph.add_configs(c, [], [], [], [])
	}
	s.changed = true
	return s
}

// configure_sets configures sets (a set, a set config or a `chain_sets`).
pub fn (mut s Schedule) configure_sets(configs ...IntoSetConfigs) &Schedule {
	for c in configs {
		s.graph.add_set_configs(c)
	}
	s.changed = true
	return s
}

// set_build_settings changes how the schedule is built.
pub fn (mut s Schedule) set_build_settings(settings ScheduleBuildSettings) {
	s.settings = settings
	s.changed = true
}

// graph returns the schedule's graph.
pub fn (mut s Schedule) graph() &ScheduleGraph {
	return &s.graph
}

// executable_systems returns the systems in run order, sync points
// included (after `initialize`).
pub fn (s &Schedule) executable_systems() []&BoxedSystem {
	return s.executable
}

// initialize builds the schedule if it changed and initialises its
// systems; it returns the build error, if any.
pub fn (mut s Schedule) initialize(mut w World) ! {
	if !s.changed {
		return
	}
	for mut sys in s.graph.systems {
		sys.initialize(mut w)!
	}
	for _, mut list in s.graph.system_conds {
		for mut c in list {
			c.initialize(mut w)!
		}
	}
	for _, mut list in s.graph.set_conds {
		for mut c in list {
			c.initialize(mut w)!
		}
	}
	s.executable, s.succ = s.graph.build(s.settings)!
	for mut sys in s.executable {
		sys.initialize(mut w)!
	}
	s.collect_conditions()
	s.build_exec_plan()!
	s.changed = false
}

// run runs every system once, in order (single-threaded executor). Errors
// go to the error handler; commands apply at sync points and at the end.
// It panics when the schedule cannot be built, as Bevy does.
pub fn (mut s Schedule) run(mut w World) {
	span := vlog.trace_span('schedule', 'volery.ecs', s.label.name)
	defer {
		span.end()
	}
	w.maybe_check_change_ticks()
	s.initialize(mut w) or {
		panic('Error when initializing schedule ${s.label}: ${err.msg()}')
	}
	// The world's `FallbackErrorHandler` wins over the schedule's handler,
	// read once per run as in Bevy.
	saved_handler := s.error_handler
	if w.contains_resource[FallbackErrorHandler]() {
		h := w.resource[FallbackErrorHandler]().handler
		if s.fallback_fn != voidptr(h) {
			s.fallback_fn = voidptr(h)
			s.fallback_handler = fn [h] (err IError, system string) {
				h(err, ErrorContext{
					kind: .system
					name: system
				})
			}
		}
		s.error_handler = s.fallback_handler
	}
	defer {
		s.error_handler = saved_handler
	}
	s.step_skip = s.stepping_skips(mut w) or { []bool{} }
	if s.executor == .multi_threaded {
		mut pool := tasks.compute_pool()
		if pool.thread_num() > 0 && s.executable.len > 1 {
			s.run_multi_threaded(mut w, mut pool)
			return
		}
	}
	mut pending := []&BoxedSystem{}
	mut set_results := map[int]bool{}
	handler := s.error_handler
	for i, mut sys in s.executable {
		if s.step_skip.len > 0 && s.step_skip[i] {
			continue
		}
		if !is_apply_deferred(sys) && (s.exec_conds[i].len > 0 || s.exec_sets[i].len > 0)
			&& !s.should_run(i, mut w, mut set_results, handler) {
			continue
		}
		if is_apply_deferred(sys) {
			for mut p in pending {
				p.apply_deferred(mut w)
			}
			pending.clear()
			continue
		}
		sys.run(mut w) or { s.error_handler(err, sys.meta.name) }
		if sys.meta.has_deferred {
			pending << sys
		}
	}
	for mut p in pending {
		p.apply_deferred(mut w)
	}
}

// Schedules holds a world's schedules by label (Bevy's `Schedules`).
pub struct Schedules {
mut:
	schedules map[string]&Schedule
}

// insert adds or replaces a schedule.
pub fn (mut ss Schedules) insert(s &Schedule) {
	ss.schedules[s.label.name] = s
}

// get returns the schedule labelled `label`.
pub fn (ss &Schedules) get(label ScheduleLabel) ?&Schedule {
	return ss.schedules[label.name] or { return none }
}

// contains reports whether a schedule with `label` exists.
pub fn (ss &Schedules) contains(label ScheduleLabel) bool {
	return label.name in ss.schedules
}

// entry returns the schedule labelled `label`, creating it if needed.
pub fn (mut ss Schedules) entry(label ScheduleLabel) &Schedule {
	if s := ss.schedules[label.name] {
		return s
	}
	s := Schedule.new(label)
	ss.schedules[label.name] = s
	return s
}

// add_systems adds systems to schedule `label`, creating it if needed.
pub fn (mut ss Schedules) add_systems(label ScheduleLabel, configs ...IntoSystemConfigs) {
	mut s := ss.entry(label)
	for c in configs {
		s.add_systems(c)
	}
}

// configure_sets configures sets in schedule `label`, creating it if
// needed.
pub fn (mut ss Schedules) configure_sets(label ScheduleLabel, configs ...IntoSetConfigs) {
	mut s := ss.entry(label)
	for c in configs {
		s.configure_sets(c)
	}
}

// add_schedule adds a schedule to the world's `Schedules`.
pub fn (mut w World) add_schedule(s &Schedule) {
	mut schedules := w.schedules()
	schedules.insert(s)
}

// try_run_schedule runs schedule `label` once, or fails when it does not
// exist.
pub fn (mut w World) try_run_schedule(label ScheduleLabel) ! {
	ss := w.get_schedules() or {
		return error('The schedule with the label ${label} was not found.')
	}
	mut s := ss.get(label) or {
		return error('The schedule with the label ${label} was not found.')
	}
	s.run(mut w)
}

// run_schedule runs schedule `label` once; it panics when it does not
// exist, as Bevy does.
pub fn (mut w World) run_schedule(label ScheduleLabel) {
	w.try_run_schedule(label) or { panic(err) }
}
