module ecs

// Run conditions (Bevy's `schedule/condition.rs`). A condition is a struct
// system whose `run()` returns `!bool`; its fields are params, as for any
// system. `ecs.condition(MyCond{})` wraps one; combinators (`and`, `or`,
// `nand`, `nor`, `xor`, `xnor`, `not`) build new conditions. A `Condition`
// is a factory, so the same condition can be given to many systems
// (`distributive_run_if`) and each gets its own state.

// BoxedCondition is an initialised condition instance.
@[heap]
pub struct BoxedCondition {
pub mut:
	meta        SystemMeta
	initialized bool
mut:
	init_fn fn (mut w World, mut meta SystemMeta) !  @[required]
	eval_fn fn (mut w World, meta &SystemMeta) !bool @[required]
}

// initialize records the condition's access.
pub fn (mut c BoxedCondition) initialize(mut w World) ! {
	if c.initialized {
		return
	}
	c.meta.world_id = w.id
	c.meta.last_run = w.change_tick - max_change_age
	c.init_fn(mut w, mut c.meta)!
	c.initialized = true
}

// eval runs the condition once with a fresh change tick.
pub fn (mut c BoxedCondition) eval(mut w World) !bool {
	c.initialize(mut w)!
	c.meta.this_run = w.increment_change_tick().tick
	defer {
		c.meta.last_run = c.meta.this_run
	}
	return c.eval_fn(mut w, &c.meta)!
}

// Condition makes condition instances.
pub struct Condition {
pub:
	name string
mut:
	make fn () &BoxedCondition @[required]
}

// instance returns a fresh condition instance.
pub fn (c Condition) instance() &BoxedCondition {
	return c.make()
}

// condition wraps a struct condition: a struct with param fields and
// `fn (mut c K) run() !bool`.
pub fn condition[K](c K) Condition {
	return Condition{
		name: K.name
		make: fn [c] [K]() &BoxedCondition {
			mut state := &K{
				...c
			}
			return &BoxedCondition{
				meta:    SystemMeta{
					name: K.name
				}
				init_fn: fn [mut state] [K](mut w World, mut meta SystemMeta) ! {
					init_params(mut state, mut w, mut meta, '')!
				}
				eval_fn: fn [mut state] [K](mut w World, meta &SystemMeta) !bool {
					fetch_params(mut state, mut w, meta, '')!
					return state.run()!
				}
			}
		}
	}
}

// condition_fn wraps a closure with no params.
pub fn condition_fn(name string, f fn () bool) Condition {
	return Condition{
		name: name
		make: fn [f] () &BoxedCondition {
			return &BoxedCondition{
				meta:    SystemMeta{
					name: 'condition_fn'
				}
				init_fn: fn (mut _ World, mut _ SystemMeta) ! {}
				eval_fn: fn [f] (mut _ World, _ &SystemMeta) !bool {
					return f()
				}
			}
		}
	}
}

enum CombineOp {
	and
	or
	nand
	nor
	xor
	xnor
}

fn combine(a Condition, b Condition, op CombineOp, name string) Condition {
	return Condition{
		name: name
		make: fn [a, b, op] () &BoxedCondition {
			mut ca := a.instance()
			mut cb := b.instance()
			return &BoxedCondition{
				meta:    SystemMeta{
					name: '${a.name} ${op} ${b.name}'
				}
				init_fn: fn [mut ca, mut cb] (mut w World, mut meta SystemMeta) ! {
					ca.initialize(mut w)!
					cb.initialize(mut w)!
					meta.access.extend(ca.meta.access)
					meta.access.extend(cb.meta.access)
				}
				eval_fn: fn [mut ca, mut cb, op] (mut w World, _ &SystemMeta) !bool {
					// Short-circuits like Bevy's combinators.
					return match op {
						.and { ca.eval(mut w)! && cb.eval(mut w)! }
						.or { ca.eval(mut w)! || cb.eval(mut w)! }
						.nand { !(ca.eval(mut w)! && cb.eval(mut w)!) }
						.nor { !(ca.eval(mut w)! || cb.eval(mut w)!) }
						.xor { ca.eval(mut w)! != cb.eval(mut w)! }
						.xnor { ca.eval(mut w)! == cb.eval(mut w)! }
					}
				}
			}
		}
	}
}

// and is true when both are; `b` runs only when `a` is true.
pub fn (a Condition) and(b Condition) Condition {
	return combine(a, b, .and, '${a.name} && ${b.name}')
}

// or is true when either is; `b` runs only when `a` is false.
pub fn (a Condition) or(b Condition) Condition {
	return combine(a, b, .or, '${a.name} || ${b.name}')
}

// nand is `!(a && b)`.
pub fn (a Condition) nand(b Condition) Condition {
	return combine(a, b, .nand, '!(${a.name} && ${b.name})')
}

// nor is `!(a || b)`.
pub fn (a Condition) nor(b Condition) Condition {
	return combine(a, b, .nor, '!(${a.name} || ${b.name})')
}

// xor is true when exactly one is.
pub fn (a Condition) xor(b Condition) Condition {
	return combine(a, b, .xor, '${a.name} ^ ${b.name}')
}

// xnor is true when both agree.
pub fn (a Condition) xnor(b Condition) Condition {
	return combine(a, b, .xnor, '!(${a.name} ^ ${b.name})')
}

// not inverts a condition (Bevy's `not(c)`).
pub fn not(c Condition) Condition {
	return Condition{
		name: '!${c.name}'
		make: fn [c] () &BoxedCondition {
			mut inner := c.instance()
			return &BoxedCondition{
				meta:    SystemMeta{
					name: '!${c.name}'
				}
				init_fn: fn [mut inner] (mut w World, mut meta SystemMeta) ! {
					inner.initialize(mut w)!
					meta.access.extend(inner.meta.access)
				}
				eval_fn: fn [mut inner] (mut w World, _ &SystemMeta) !bool {
					return !inner.eval(mut w)!
				}
			}
		}
	}
}

// Common conditions (Bevy's `common_conditions`).

struct RunOnce {
mut:
	has_run bool
}

fn (mut c RunOnce) run() !bool {
	if c.has_run {
		return false
	}
	c.has_run = true
	return true
}

// run_once is true the first time it runs only.
pub fn run_once() Condition {
	return condition(RunOnce{})
}

struct ResourceExistsCond[T] {
	r Res[T] @[optional]
}

fn (mut c ResourceExistsCond[T]) run() !bool {
	return c.r.opt() != none
}

// resource_exists is true while resource `T` exists.
pub fn resource_exists[T]() Condition {
	return condition(ResourceExistsCond[T]{})
}

struct ResourceAddedCond[T] {
	r Res[T] @[optional]
}

fn (mut c ResourceAddedCond[T]) run() !bool {
	if _ := c.r.opt() {
		return c.r.is_added()
	}
	return false
}

// resource_added is true when resource `T` was added since the condition
// last ran.
pub fn resource_added[T]() Condition {
	return condition(ResourceAddedCond[T]{})
}

struct ResourceChangedCond[T] {
	r Res[T]
}

fn (mut c ResourceChangedCond[T]) run() !bool {
	return c.r.is_changed()
}

// resource_changed is true when resource `T` changed since the condition
// last ran. Like Bevy's, it fails (and so is false) when `T` is missing.
pub fn resource_changed[T]() Condition {
	return condition(ResourceChangedCond[T]{})
}

struct ResourceExistsAndChangedCond[T] {
	r Res[T] @[optional]
}

fn (mut c ResourceExistsAndChangedCond[T]) run() !bool {
	if _ := c.r.opt() {
		return c.r.is_changed()
	}
	return false
}

// resource_exists_and_changed is `resource_changed` that is false, not an
// error, when `T` is missing.
pub fn resource_exists_and_changed[T]() Condition {
	return condition(ResourceExistsAndChangedCond[T]{})
}

struct ResourceEqualsCond[T] {
	value T
	r     Res[T]
}

fn (mut c ResourceEqualsCond[T]) run() !bool {
	return *c.r.get() == c.value
}

// resource_equals is true when resource `T` equals `value`.
pub fn resource_equals[T](value T) Condition {
	return condition(ResourceEqualsCond[T]{
		value: value
	})
}

struct ResourceExistsAndEqualsCond[T] {
	value T
	r     Res[T] @[optional]
}

fn (mut c ResourceExistsAndEqualsCond[T]) run() !bool {
	if v := c.r.opt() {
		return *v == c.value
	}
	return false
}

// resource_exists_and_equals is true when `T` exists and equals `value`.
pub fn resource_exists_and_equals[T](value T) Condition {
	return condition(ResourceExistsAndEqualsCond[T]{
		value: value
	})
}

struct OnMessageCond[M] {
mut:
	reader MessageReader[M]
}

fn (mut c OnMessageCond[M]) run() !bool {
	// Bevy's `on_message` reads (and so consumes) the messages.
	return c.reader.read().len > 0
}

// on_message is true when messages of type `M` arrived since the condition
// last ran.
pub fn on_message[M]() Condition {
	return condition(OnMessageCond[M]{})
}

struct WithComponentItem[T] {
	with_t With[T]
	e      Entity
}

struct AnyWithComponentCond[T] {
mut:
	q Query[WithComponentItem[T]]
}

fn (mut c AnyWithComponentCond[T]) run() !bool {
	return !c.q.is_empty()
}

// any_with_component is true when some entity has component `T`.
pub fn any_with_component[T]() Condition {
	return condition(AnyWithComponentCond[T]{})
}

// collect_conditions records, per executable system, its own conditions
// and the condition-carrying sets it belongs to.
fn (mut s Schedule) collect_conditions() {
	mut pos_of := map[u64]int{}
	for i, sys in s.graph.systems {
		pos_of[u64(voidptr(sys))] = i
	}
	mut set_members := map[int][]int{} // system index -> set indices
	for si, _ in s.graph.set_conds {
		for m in s.graph.groups[node_set(si)] or { []u64{} } {
			mut l := set_members[node_index(m)] or { []int{} }
			l << si
			set_members[node_index(m)] = l
		}
	}
	s.exec_conds = [][]&BoxedCondition{len: s.executable.len, init: []&BoxedCondition{}}
	s.exec_sets = [][]int{len: s.executable.len}
	for i, sys in s.executable {
		gi := pos_of[u64(voidptr(sys))] or { continue }
		s.exec_conds[i] = s.graph.system_conds[gi] or { []&BoxedCondition{} }
		mut sets := set_members[gi] or { []int{} }
		sets.sort()
		s.exec_sets[i] = sets
	}
}

// condition_access is the access of every condition that gates system i,
// which the executor adds to the system's own when checking conflicts.
fn (s &Schedule) condition_access(i int) SystemAccess {
	mut a := SystemAccess{}
	for c in s.exec_conds[i] {
		a.extend(c.meta.access)
	}
	for si in s.exec_sets[i] {
		for c in s.graph.set_conds[si] or { []&BoxedCondition{} } {
			a.extend(c.meta.access)
		}
	}
	return a
}

// should_run evaluates the conditions gating system i: set conditions
// first (once per schedule run, cached in `set_results`), then the
// system's own. Every condition of a set or system is evaluated, so change
// detection inside them stays current (Bevy folds them the same way). A
// condition error goes to the error handler and counts as false.
fn (mut s Schedule) should_run(i int, mut w World, mut set_results map[int]bool, handler fn (err IError, system string)) bool {
	mut ok := true
	for si in s.exec_sets[i] {
		r := set_results[si] or {
			mut all := true
			for mut c in s.graph.set_conds[si] or { []&BoxedCondition{} } {
				v := c.eval(mut w) or {
					handler(err, c.meta.name)
					false
				}
				all = all && v
			}
			set_results[si] = all
			all
		}
		ok = ok && r
	}
	if !ok {
		return false
	}
	for mut c in s.exec_conds[i] {
		v := c.eval(mut w) or {
			handler(err, c.meta.name)
			false
		}
		ok = ok && v
	}
	return ok
}
