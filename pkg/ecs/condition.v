module ecs

// Run conditions (Bevy's `schedule/condition.rs`). A condition is a struct
// system whose `run()` returns `!bool`; its fields are params, as for any
// system. `ecs.condition(MyCond{})` wraps one; combinators (`and`, `or`,
// `nand`, `nor`, `xor`, `xnor`, `not`) build new conditions. A `Condition`
// is a factory, so the same condition can be given to many systems
// (`distributive_run_if`) and each gets its own state.

// BoxedCondition is an initialised condition instance: a state pointer and
// plain functions that take it (no closures; see system.v).
@[heap]
pub struct BoxedCondition {
pub mut:
	meta        SystemMeta
	initialized bool
mut:
	state   voidptr
	init_fn fn (state voidptr, mut w World, mut meta SystemMeta) ! = unsafe { nil }
	eval_fn fn (state voidptr, mut w World, meta &SystemMeta) !bool @[required]
}

// initialize records the condition's access.
pub fn (mut c BoxedCondition) initialize(mut w World) ! {
	if c.initialized {
		return
	}
	c.meta.world_id = w.id
	c.meta.last_run = w.change_tick - max_change_age
	if c.init_fn != unsafe { nil } {
		c.init_fn(c.state, mut w, mut c.meta)!
	}
	c.initialized = true
}

// eval runs the condition once with a fresh change tick.
pub fn (mut c BoxedCondition) eval(mut w World) !bool {
	c.initialize(mut w)!
	c.meta.this_run = w.increment_change_tick().tick
	defer {
		c.meta.last_run = c.meta.this_run
	}
	return c.eval_fn(c.state, mut w, &c.meta)!
}

// Condition makes condition instances: `make(proto)` returns a fresh one.
pub struct Condition {
pub:
	name string
mut:
	proto voidptr
	make  fn (proto voidptr) &BoxedCondition @[required]
}

// instance returns a fresh condition instance.
pub fn (c Condition) instance() &BoxedCondition {
	return c.make(c.proto)
}

// condition wraps a struct condition: a struct with param fields and
// `fn (mut c K) run() !bool`.
pub fn condition[K](c K) Condition {
	proto := &K{
		...c
	}
	return Condition{
		name:  K.name
		proto: voidptr(proto)
		make:  condition_make[K]
	}
}

fn condition_make[K](proto voidptr) &BoxedCondition {
	state := &K{
		...unsafe { *&K(proto) }
	}
	return &BoxedCondition{
		meta:    SystemMeta{
			name: K.name
		}
		state:   voidptr(state)
		init_fn: condition_init[K]
		eval_fn: condition_eval[K]
	}
}

fn condition_init[K](state voidptr, mut w World, mut meta SystemMeta) ! {
	mut sp := unsafe { &K(state) }
	init_params(mut sp, mut w, mut meta, '')!
}

fn condition_eval[K](state voidptr, mut w World, meta &SystemMeta) !bool {
	mut sp := unsafe { &K(state) }
	fetch_params(mut sp, mut w, meta, '')!
	return sp.run()!
}

// condition_fn wraps a function with no params.
pub fn condition_fn(name string, f fn () bool) Condition {
	return Condition{
		name:  name
		proto: &FnCondition{f}
		make:  fn_condition_make
	}
}

struct FnCondition {
	f fn () bool @[required]
}

fn fn_condition_make(proto voidptr) &BoxedCondition {
	return &BoxedCondition{
		meta:    SystemMeta{
			name: 'condition_fn'
		}
		state:   proto
		eval_fn: fn_condition_eval
	}
}

fn fn_condition_eval(state voidptr, mut _ World, _ &SystemMeta) !bool {
	c := unsafe { &FnCondition(state) }
	return c.f()
}

enum CombineOp {
	and
	or
	nand
	nor
	xor
	xnor
}

// CombineProto makes combined conditions; CombineState is one instance.
struct CombineProto {
	a  Condition
	b  Condition
	op CombineOp
}

@[heap]
struct CombineState {
mut:
	ca &BoxedCondition
	cb &BoxedCondition
	op CombineOp
}

fn combine(a Condition, b Condition, op CombineOp, name string) Condition {
	return Condition{
		name:  name
		proto: &CombineProto{a, b, op}
		make:  combine_make
	}
}

fn combine_make(proto voidptr) &BoxedCondition {
	p := unsafe { &CombineProto(proto) }
	return &BoxedCondition{
		meta:    SystemMeta{
			name: '${p.a.name} ${p.op} ${p.b.name}'
		}
		state:   &CombineState{
			ca: p.a.instance()
			cb: p.b.instance()
			op: p.op
		}
		init_fn: combine_init
		eval_fn: combine_eval
	}
}

fn combine_init(state voidptr, mut w World, mut meta SystemMeta) ! {
	mut sp := unsafe { &CombineState(state) }
	sp.ca.initialize(mut w)!
	sp.cb.initialize(mut w)!
	meta.access.extend(sp.ca.meta.access)
	meta.access.extend(sp.cb.meta.access)
}

fn combine_eval(state voidptr, mut w World, _ &SystemMeta) !bool {
	mut sp := unsafe { &CombineState(state) }
	mut ca := sp.ca
	mut cb := sp.cb
	// Short-circuits like Bevy's combinators.
	return match sp.op {
		.and { ca.eval(mut w)! && cb.eval(mut w)! }
		.or { ca.eval(mut w)! || cb.eval(mut w)! }
		.nand { !(ca.eval(mut w)! && cb.eval(mut w)!) }
		.nor { !(ca.eval(mut w)! || cb.eval(mut w)!) }
		.xor { ca.eval(mut w)! != cb.eval(mut w)! }
		.xnor { ca.eval(mut w)! == cb.eval(mut w)! }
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
		name:  '!${c.name}'
		proto: &Condition{
			...c
		}
		make:  not_make
	}
}

fn not_make(proto voidptr) &BoxedCondition {
	c := unsafe { &Condition(proto) }
	return &BoxedCondition{
		meta:    SystemMeta{
			name: '!${c.name}'
		}
		state:   c.instance()
		init_fn: not_init
		eval_fn: not_eval
	}
}

fn not_init(state voidptr, mut w World, mut meta SystemMeta) ! {
	mut inner := unsafe { &BoxedCondition(state) }
	inner.initialize(mut w)!
	meta.access.extend(inner.meta.access)
}

fn not_eval(state voidptr, mut w World, _ &SystemMeta) !bool {
	mut inner := unsafe { &BoxedCondition(state) }
	return !inner.eval(mut w)!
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
