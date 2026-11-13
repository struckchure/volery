module ecs

// Events and observers (Bevy's `event/` and `observer/`).
//
// An event is any struct. `world.trigger(ev)` runs the observers of its
// type at once. An entity event has a field `entity Entity`: observers
// watching that entity run too (after the global ones, as in Bevy), and
// with `@[volery.ecs.Propagate]` the event then moves up the entity's
// `ChildOf` chain until an observer calls `propagate(false)`.
//
// An observer is a struct system whose `On[E]` field receives the event:
//
//	struct OnDamage {
//	mut:
//		ev     ecs.On[Damage]
//		health ecs.Query[HealthItem]
//	}
//	fn (mut o OnDamage) run() ! { … o.ev.event().amount … }
//
// Lifecycle events are `Add[C]`, `Insert[C]`, `Discard[C]`, `Remove[C]`,
// `Despawn[C]` (0.20's `On<Add, C>`). Observers are entities; despawning
// one removes it. Commands from observers are applied when the operation
// that triggered them ends.

// Propagate marks an entity event that bubbles up `ChildOf`:
// `@[volery.ecs.Propagate]`.
@[attribute]
pub struct Propagate {}

// Add is triggered when component `C` is added to `entity`.
pub struct Add[C] {
pub:
	entity Entity
}

// Insert is triggered when component `C` is inserted (added or replaced).
pub struct Insert[C] {
pub:
	entity Entity
}

// Discard is triggered before a value of `C` is replaced or removed
// (0.20's rename of `Replace`).
pub struct Discard[C] {
pub:
	entity Entity
}

// Remove is triggered before `C` is removed from `entity`.
pub struct Remove[C] {
pub:
	entity Entity
}

// Despawn is triggered for each component of a despawned entity.
pub struct Despawn[C] {
pub:
	entity Entity
}

// LifecycleEvent is implemented by the five lifecycle events.
pub interface LifecycleEvent {
	lifecycle_kind() LifecycleKind
	component_key(mut w World) ComponentId
}

// lifecycle_kind returns the kind of `Add`.
pub fn (e Add[C]) lifecycle_kind() LifecycleKind {
	return .add
}

// component_key returns the id of `C`.
pub fn (e Add[C]) component_key(mut w World) ComponentId {
	return w.register_component[C]()
}

// lifecycle_kind returns the kind of `Insert`.
pub fn (e Insert[C]) lifecycle_kind() LifecycleKind {
	return .insert
}

// component_key returns the id of `C`.
pub fn (e Insert[C]) component_key(mut w World) ComponentId {
	return w.register_component[C]()
}

// lifecycle_kind returns the kind of `Discard`.
pub fn (e Discard[C]) lifecycle_kind() LifecycleKind {
	return .discard
}

// component_key returns the id of `C`.
pub fn (e Discard[C]) component_key(mut w World) ComponentId {
	return w.register_component[C]()
}

// lifecycle_kind returns the kind of `Remove`.
pub fn (e Remove[C]) lifecycle_kind() LifecycleKind {
	return .remove
}

// component_key returns the id of `C`.
pub fn (e Remove[C]) component_key(mut w World) ComponentId {
	return w.register_component[C]()
}

// lifecycle_kind returns the kind of `Despawn`.
pub fn (e Despawn[C]) lifecycle_kind() LifecycleKind {
	return .despawn
}

// component_key returns the id of `C`.
pub fn (e Despawn[C]) component_key(mut w World) ComponentId {
	return w.register_component[C]()
}

// TriggerCtx is what an observer run receives.
struct TriggerCtx {
mut:
	event           voidptr
	entity          Entity // the current target (entity events)
	original_entity Entity
	observer        Entity
	propagate       &bool = unsafe { nil }
}

// ObserverParam is implemented by `On[E]`.
pub interface ObserverParam {
mut:
	set_trigger(ctx voidptr)
}

// On gives an observer its event (Bevy's `On<E>`).
pub struct On[E] {
mut:
	ctx TriggerCtx
}

// set_trigger receives the trigger.
pub fn (mut o On[E]) set_trigger(ctx voidptr) {
	o.ctx = unsafe { *&TriggerCtx(ctx) }
}

// init_param does nothing: the trigger arrives before each run.
pub fn (mut o On[E]) init_param(mut _ World, mut _ SystemMeta, _ FieldInfo) ! {}

// fetch_param does nothing.
pub fn (mut o On[E]) fetch_param(mut _ World, _ &SystemMeta, _ FieldInfo) ! {}

// event returns the event.
pub fn (o &On[E]) event() &E {
	return unsafe { &E(o.ctx.event) }
}

// event_mut returns the event for changing (later observers see it).
pub fn (mut o On[E]) event_mut() &E {
	return unsafe { &E(o.ctx.event) }
}

// entity returns the entity the event currently targets (entity and
// lifecycle events; `entity_placeholder` for global events).
pub fn (o &On[E]) entity() Entity {
	return o.ctx.entity
}

// original_entity returns the entity an propagating event was first
// triggered on.
pub fn (o &On[E]) original_entity() Entity {
	return o.ctx.original_entity
}

// observer returns the observer's own entity.
pub fn (o &On[E]) observer() Entity {
	return o.ctx.observer
}

// propagate stops (false) or continues (true) the propagation of an
// entity event marked `@[volery.ecs.Propagate]`.
pub fn (mut o On[E]) propagate(should bool) {
	if o.ctx.propagate != unsafe { nil } {
		unsafe {
			*o.ctx.propagate = should
		}
	}
}

fn set_observer_trigger[S](mut s S, ctx voidptr) bool {
	$for f in S.fields {
		$if f.typ is ObserverParam {
			s.$(f.name).set_trigger(ctx)
			return true
		}
	}
	return false
}

// ObserverState is the component of an observer entity.
pub struct ObserverState {
mut:
	runner     &BoxedSystem = unsafe { nil }
	key        u64
	watching   []Entity
	conditions []&BoxedCondition
	set_ctx    fn (ctx voidptr) = unsafe { nil }
}

fn (o &ObserverState) on_remove(mut w DeferredWorld, ctx HookContext) {
	w.world.unregister_observer(ctx.entity, o.key, o.watching)
}

// ObserverConfig is an observer ready to add.
pub struct ObserverConfig {
mut:
	runner     &BoxedSystem
	set_ctx    fn (ctx voidptr)     @[required]
	key_fn     fn (mut w World) u64 @[required]
	conditions []Condition
	watching   []Entity
}

// run_if runs the observer only when `cond` is true (Bevy's
// `Observer::run_if`).
pub fn (c ObserverConfig) run_if(cond Condition) ObserverConfig {
	mut out := c
	out.conditions << cond
	return out
}

// with_entity makes the observer watch `e` only.
pub fn (c ObserverConfig) with_entity(e Entity) ObserverConfig {
	mut out := c
	out.watching << e
	return out
}

const lifecycle_key_bit = u64(1) << 62

fn lifecycle_key(kind LifecycleKind, id ComponentId) u64 {
	return lifecycle_key_bit | (u64(kind) << 32) | u64(id)
}

fn event_key_of[E](mut w World) u64 {
	$if E is LifecycleEvent {
		ev := E{}
		return lifecycle_key(ev.lifecycle_kind(), ev.component_key(mut w))
	}
	return u64(typeof[E]().idx)
}

// observer turns an observer struct (one `On[E]` field, other params,
// `run() !`) into an `ObserverConfig`.
pub fn observer[S](s S) ObserverConfig {
	cfg := system(s)
	mut sys := cfg.system
	mut key_fn := fn (mut w World) u64 {
		return 0
	}
	$for f in S.fields {
		$if f.typ is ObserverParam {
			key_fn = observer_key_fn(s.$(f.name))
		}
	}
	return ObserverConfig{
		runner:  sys
		set_ctx: sys.trigger_fn or { fn (_ voidptr) {} }
		key_fn:  key_fn
	}
}

fn observer_key_fn[E](_ On[E]) fn (mut w World) u64 {
	return fn [E](mut w World) u64 {
		return event_key_of[E](mut w)
	}
}

struct ObserverList {
mut:
	global []Entity
	entity map[u64][]Entity // watched entity bits -> observers
}

// Observers is the world's observer registry.
struct Observers {
mut:
	lists map[u64]ObserverList
}

// add_observer spawns observer `o` and returns its entity (Bevy's
// `World::add_observer`).
pub fn (mut w World) add_observer(o ObserverConfig) Entity {
	key := o.key_fn(mut w)
	mut conds := []&BoxedCondition{}
	for c in o.conditions {
		conds << c.instance()
	}
	e := w.spawn(ObserverState{
		runner:     o.runner
		key:        key
		watching:   o.watching
		conditions: conds
		set_ctx:    o.set_ctx
	})
	mut list := w.observers.lists[key] or { ObserverList{} }
	if o.watching.len == 0 {
		list.global << e
	} else {
		for t in o.watching {
			mut l := list.entity[t.to_bits()] or { []Entity{} }
			l << e
			list.entity[t.to_bits()] = l
			w.add_observed_by(t, e)
		}
	}
	w.observers.lists[key] = list
	return e
}

// observe adds observer `o` watching entity `e` (Bevy's
// `EntityWorldMut::observe`).
pub fn (mut w World) observe(e Entity, o ObserverConfig) Entity {
	return w.add_observer(o.with_entity(e))
}

// ObservedBy lists the observers watching an entity; despawning the entity
// despawns observers that watched only it (Bevy's `ObservedBy`).
pub struct ObservedBy {
mut:
	observers []Entity
}

fn (o &ObservedBy) on_despawn(mut w DeferredWorld, _ HookContext) {
	for obs in o.observers {
		if st := w.world.get[ObserverState](obs) {
			if st.watching.len <= 1 {
				mut c := w.commands()
				c.entity(obs).despawn()
			}
		}
	}
}

fn (mut w World) add_observed_by(target Entity, obs Entity) {
	if mut ob := w.get_mut[ObservedBy](target) {
		ob.bypass().observers << obs
	} else {
		w.insert(target, ObservedBy{
			observers: [obs]
		}) or {}
	}
}

fn (mut w World) unregister_observer(obs Entity, key u64, watching []Entity) {
	mut list := w.observers.lists[key] or { return }
	list.global = list.global.filter(it != obs)
	for t in watching {
		if l := list.entity[t.to_bits()] {
			list.entity[t.to_bits()] = l.filter(it != obs)
		}
	}
	w.observers.lists[key] = list
}

fn (mut w World) run_observer(obs Entity, mut ctx TriggerCtx) {
	st := w.get[ObserverState](obs) or { return }
	mut runner := st.runner
	ctx.observer = obs
	for i in 0 .. st.conditions.len {
		mut c := unsafe { st.conditions[i] }
		ok := c.eval(mut w) or {
			default_error_handler(err, c.meta.name)
			false
		}
		if !ok {
			return
		}
	}
	st.set_ctx(voidptr(&ctx))
	runner.run(mut w) or {
		w.observer_error(err, runner.meta.name)
	}
	// Observer commands join the hook queue and are applied when the
	// triggering operation ends.
	for mut q in runner.meta.queues {
		w.hook_queue.append(mut q)
	}
	for b in runner.meta.buffers {
		b(mut w)
	}
}

fn (mut w World) observer_error(err IError, name string) {
	if w.contains_resource[FallbackErrorHandler]() {
		h := w.resource[FallbackErrorHandler]().handler
		h(err, ErrorContext{
			kind: .observer
			name: name
		})
		return
	}
	default_error_handler(err, name)
}

fn (mut w World) run_observers(key u64, target Entity, mut ctx TriggerCtx) {
	list := w.observers.lists[key] or { return }
	for obs in list.global.clone() {
		w.run_observer(obs, mut ctx)
	}
	if target != entity_placeholder {
		if l := list.entity[target.to_bits()] {
			for obs in l.clone() {
				w.run_observer(obs, mut ctx)
			}
		}
	}
}

// trigger runs the observers of event `ev` (Bevy's `World::trigger`). For
// an entity event (a struct with `entity Entity`), observers watching that
// entity run after the global ones, and a `@[volery.ecs.Propagate]` event
// then moves to the entity's parent.
pub fn (mut w World) trigger[E](ev E) {
	mut event := ev
	key := event_key_of[E](mut w)
	mut target := entity_placeholder
	$for f in E.fields {
		$if f.typ is Entity {
			if f.name == 'entity' {
				target = event.$(f.name)
			}
		}
	}
	mut propagates := false
	$for a in E.attributes {
		$if a is Propagate {
			propagates = true
		} $else $if a.name == 'Propagate' {
			propagates = true
		}
	}
	mut keep_going := propagates
	mut ctx := TriggerCtx{
		event:           voidptr(&event)
		entity:          target
		original_entity: target
		propagate:       &keep_going
	}
	w.run_observers(key, target, mut ctx)
	if propagates && target != entity_placeholder {
		mut visited := 0
		for keep_going {
			parent := w.propagation_parent(ctx.entity) or { break }
			visited++
			if visited > 10000 {
				break
			}
			ctx.entity = parent
			w.run_observers(key, parent, mut ctx)
		}
	}
	w.flush_hook_commands()
}

// propagation_parent returns the next entity of a propagating event (the
// `ChildOf` parent, once relationships exist).
fn (w &World) propagation_parent(e Entity) ?Entity {
	if f := w.parent_fn {
		return f(w, e)
	}
	return none
}

// trigger queues `world.trigger(ev)` (Bevy's `Commands::trigger`).
pub fn (mut c Commands) trigger[E](ev E) {
	c.queue(fn [ev] [E](mut w World) ! {
		w.trigger(ev)
	})
}

// add_observer queues the creation of an observer.
pub fn (mut c Commands) add_observer(o ObserverConfig) {
	c.queue(fn [o] (mut w World) ! {
		w.add_observer(o)
	})
}

// observe queues an observer watching the entity (Bevy's
// `EntityCommands::observe`).
pub fn (ec EntityCommands) observe(o ObserverConfig) EntityCommands {
	return ec.queue(fn [o] (e Entity, mut w World) ! {
		w.observe(e, o)
	})
}

// trigger_lifecycle_observers runs observers of a lifecycle event for each
// component.
fn (mut w World) trigger_lifecycle_observers(kind LifecycleKind, e Entity, ids []ComponentId) {
	if w.observers.lists.len == 0 {
		return
	}
	for id in ids {
		key := lifecycle_key(kind, id)
		if key !in w.observers.lists {
			continue
		}
		mut ev := Add[Marker0]{
			entity: e
		}
		mut ctx := TriggerCtx{
			event:           voidptr(&ev)
			entity:          e
			original_entity: e
		}
		w.run_observers(key, e, mut ctx)
	}
}

// Marker0 stands in for the component type of a lifecycle event's payload:
// every lifecycle event is laid out as `{ entity Entity }`.
struct Marker0 {}
