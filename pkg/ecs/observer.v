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
// Lifecycle events are `Add[K]`, `Insert[K]`, `Discard[K]`, `Remove[K]`,
// `Despawn[K]` (0.20's `On<Add, K>`). Observers are entities; despawning
// one removes it. Commands from observers are applied when the operation
// that triggered them ends.

// Propagate marks an entity event that bubbles up `ChildOf`:
// `@[volery.ecs.Propagate]`.
@[attribute]
pub struct Propagate {}

// EventTraversal is a propagating event with its own route (Bevy's
// `Traversal`, given with `#[entity_event(propagate = T, auto_propagate)]`):
// besides the marker it has `fn (e &E) traverse(w &World, current Entity)
// ?Entity`, returning the next entity or none to stop. Such an event
// propagates without `@[Propagate]`. Other `@[Propagate]` events follow
// `ChildOf`.
pub interface EventTraversal {
	event_traversal()
}

// Add is triggered when component `K` is added to `entity`.
pub struct Add[K] {
pub:
	entity Entity
}

// Insert is triggered when component `K` is inserted (added or replaced).
pub struct Insert[K] {
pub:
	entity Entity
}

// Discard is triggered before a value of `K` is replaced or removed
// (0.20's rename of `Replace`).
pub struct Discard[K] {
pub:
	entity Entity
}

// Remove is triggered before `K` is removed from `entity`.
pub struct Remove[K] {
pub:
	entity Entity
}

// Despawn is triggered for each component of a despawned entity.
pub struct Despawn[K] {
pub:
	entity Entity
}

// LifecycleEvent is implemented by the five lifecycle events, which have
// `lifecycle_kind() LifecycleKind` and
// `component_key(mut w World) ComponentId`.
// The interface is a marker: code tests `$if T is LifecycleEvent` and calls the
// methods on the concrete type. It declares only `lifecycle_event`, which nothing
// calls, because the compiler checks every used generic method whose name
// an interface declares by scanning all used functions per specialization
// (see QueryTerm).
pub interface LifecycleEvent {
	lifecycle_event()
}

// lifecycle_event marks `Add` as LifecycleEvent; it is never called.
pub fn (_ Add[K]) lifecycle_event() {}

// lifecycle_kind returns the kind of `Add`.
pub fn (e Add[K]) lifecycle_kind() LifecycleKind {
	return .add
}

// component_key returns the id of `K`.
pub fn (e Add[K]) component_key(mut w World) ComponentId {
	return w.components.register_with(typeof[K]().idx, component_descriptor[K])
}

// lifecycle_event marks `Insert` as LifecycleEvent; it is never called.
pub fn (_ Insert[K]) lifecycle_event() {}

// lifecycle_kind returns the kind of `Insert`.
pub fn (e Insert[K]) lifecycle_kind() LifecycleKind {
	return .insert
}

// component_key returns the id of `K`.
pub fn (e Insert[K]) component_key(mut w World) ComponentId {
	return w.components.register_with(typeof[K]().idx, component_descriptor[K])
}

// lifecycle_event marks `Discard` as LifecycleEvent; it is never called.
pub fn (_ Discard[K]) lifecycle_event() {}

// lifecycle_kind returns the kind of `Discard`.
pub fn (e Discard[K]) lifecycle_kind() LifecycleKind {
	return .discard
}

// component_key returns the id of `K`.
pub fn (e Discard[K]) component_key(mut w World) ComponentId {
	return w.components.register_with(typeof[K]().idx, component_descriptor[K])
}

// lifecycle_event marks `Remove` as LifecycleEvent; it is never called.
pub fn (_ Remove[K]) lifecycle_event() {}

// lifecycle_kind returns the kind of `Remove`.
pub fn (e Remove[K]) lifecycle_kind() LifecycleKind {
	return .remove
}

// component_key returns the id of `K`.
pub fn (e Remove[K]) component_key(mut w World) ComponentId {
	return w.components.register_with(typeof[K]().idx, component_descriptor[K])
}

// lifecycle_event marks `Despawn` as LifecycleEvent; it is never called.
pub fn (_ Despawn[K]) lifecycle_event() {}

// lifecycle_kind returns the kind of `Despawn`.
pub fn (e Despawn[K]) lifecycle_kind() LifecycleKind {
	return .despawn
}

// component_key returns the id of `K`.
pub fn (e Despawn[K]) component_key(mut w World) ComponentId {
	return w.components.register_with(typeof[K]().idx, component_descriptor[K])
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

// ObserverParam is implemented by `On[E]`, which has
// `set_trigger(ctx voidptr)`. It is a marker, like SystemParam: only
// `observer_param`, which nothing calls, is declared.
pub interface ObserverParam {
	observer_param()
}

// On gives an observer its event (Bevy's `On<E>`).
pub struct On[E] {
mut:
	ctx TriggerCtx
}

// observer_param marks `On` as ObserverParam; it is never called.
pub fn (_ On[E]) observer_param() {}

// set_trigger receives the trigger.
pub fn (mut o On[E]) set_trigger(ctx voidptr) {
	o.ctx = unsafe { *&TriggerCtx(ctx) }
}

// system_param marks `On` as SystemParam; it is never called.
pub fn (_ On[E]) system_param() {}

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

// set_observer_trigger gives the `On` field of the system state `state`
// points at (an `S`) its trigger. It is a `BoxedSystem.trigger_fn`.
fn set_observer_trigger[S](state voidptr, ctx voidptr) {
	mut s := unsafe { &S(state) }
	$for f in S.fields {
		$if f.typ is ObserverParam {
			s.$(f.name).set_trigger(ctx)
			return
		}
	}
}

// ObserverState is the component of an observer entity.
pub struct ObserverState {
mut:
	runner     &BoxedSystem = unsafe { nil }
	key        u64
	watching   []Entity
	conditions []&BoxedCondition
}

fn (o &ObserverState) on_remove(mut w DeferredWorld, ctx HookContext) {
	w.world.unregister_observer(ctx.entity, o.key, o.watching)
}

// ObserverConfig is an observer ready to add.
pub struct ObserverConfig {
mut:
	runner     &BoxedSystem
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
		runner: sys
		key_fn: key_fn
	}
}

fn observer_key_fn[E](_ On[E]) fn (mut w World) u64 {
	return event_key_of[E]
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
	runner.set_trigger(voidptr(&ctx))
	runner.run(mut w) or {
		w.observer_error(err, runner.meta.name)
	}
	// Observer commands join the hook queue and are applied when the
	// triggering operation ends.
	for mut q in runner.meta.queues {
		w.hook_queue.append(mut q)
	}
	for b in runner.meta.buffers {
		b.apply(mut w)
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
	// An event with its own route propagates, as Bevy's `propagate = T`; this
	// also covers generic events, whose attributes V does not expose.
	mut propagates := false
	$if E is EventTraversal {
		propagates = true
	}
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
			mut next := ?Entity(none)
			$if E is EventTraversal {
				next = event.traverse(w, ctx.entity)
			} $else {
				next = w.propagation_parent(ctx.entity)
			}
			parent := next or { break }
			visited++
			if visited > 10000 {
				break
			}
			ctx.entity = parent
			// The event's own target follows, as Bevy's `set_event_target`.
			$for f in E.fields {
				$if f.typ is Entity {
					if f.name == 'entity' {
						unsafe {
							*(&Entity(voidptr(&event.$(f.name)))) = parent
						}
					}
				}
			}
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
	c.queue_command(TriggerCommand[E]{ev})
}

struct TriggerCommand[E] {
	ev E
}

fn (c TriggerCommand[E]) apply(mut w World) ! {
	w.trigger(c.ev)
}

struct AddObserverCommand {
	o ObserverConfig
}

fn (c AddObserverCommand) apply(mut w World) ! {
	w.add_observer(c.o)
}

struct ObserveCommand {
	o ObserverConfig
}

fn (c ObserveCommand) apply(e Entity, mut w World) ! {
	w.observe(e, c.o)
}

// add_observer queues the creation of an observer.
pub fn (mut c Commands) add_observer(o ObserverConfig) {
	c.queue_command(AddObserverCommand{o})
}

// observe queues an observer watching the entity (Bevy's
// `EntityCommands::observe`).
pub fn (ec EntityCommands) observe(o ObserverConfig) EntityCommands {
	return ec.queue_command(ObserveCommand{o})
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
