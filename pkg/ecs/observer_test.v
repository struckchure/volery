module ecs

// Observer tests, adapted from Bevy's `observer/mod.rs`.

struct ObsLog {
mut:
	items []string
}

struct ObsA {
	v int
}

struct OnAddA {
mut:
	ev  On[Add[ObsA]]
	log ResMut[ObsLog]
}

fn (mut o OnAddA) run() ! {
	o.log.get_mut().items << 'add'
}

struct OnInsertA {
mut:
	ev  On[Insert[ObsA]]
	log ResMut[ObsLog]
}

fn (mut o OnInsertA) run() ! {
	o.log.get_mut().items << 'insert'
}

struct OnDiscardA {
mut:
	ev  On[Discard[ObsA]]
	log ResMut[ObsLog]
}

fn (mut o OnDiscardA) run() ! {
	o.log.get_mut().items << 'discard'
}

struct OnRemoveA {
mut:
	ev  On[Remove[ObsA]]
	log ResMut[ObsLog]
}

fn (mut o OnRemoveA) run() ! {
	o.log.get_mut().items << 'remove'
}

fn obs_world() &World {
	mut w := World.new()
	w.insert_resource(ObsLog{})
	return w
}

fn obs_items(w &World) []string {
	return w.resource[ObsLog]().items
}

fn test_observer_order_spawn_despawn() {
	mut w := obs_world()
	w.add_observer(observer(OnAddA{}))
	w.add_observer(observer(OnInsertA{}))
	w.add_observer(observer(OnDiscardA{}))
	w.add_observer(observer(OnRemoveA{}))
	e := w.spawn(ObsA{1})
	w.insert(e, ObsA{2})!
	w.despawn(e)
	assert obs_items(w) == ['add', 'insert', 'discard', 'insert', 'discard', 'remove']
}

struct Ping {
	n int
}

struct OnPing {
mut:
	ev  On[Ping]
	log ResMut[ObsLog]
}

fn (mut o OnPing) run() ! {
	o.log.get_mut().items << 'ping ${o.ev.event().n}'
}

fn test_global_event_and_despawned_observer() {
	mut w := obs_world()
	obs := w.add_observer(observer(OnPing{}))
	w.trigger(Ping{1})
	w.despawn(obs)
	w.trigger(Ping{2})
	assert obs_items(w) == ['ping 1']
}

struct Hit {
	entity Entity
	amount int
}

struct OnHit {
	tag string
mut:
	ev  On[Hit]
	log ResMut[ObsLog]
}

fn (mut o OnHit) run() ! {
	o.log.get_mut().items << '${o.tag} ${o.ev.event().amount} on ${o.ev.entity().index()}'
}

fn test_entity_event_targets() {
	mut w := obs_world()
	a := w.spawn(ObsA{})
	b := w.spawn(ObsA{})
	w.add_observer(observer(OnHit{ tag: 'global' }))
	w.observe(a, observer(OnHit{ tag: 'a' }))
	w.trigger(Hit{
		entity: a
		amount: 3
	})
	w.trigger(Hit{
		entity: b
		amount: 4
	})
	assert obs_items(w) == ['global 3 on ${a.index()}', 'a 3 on ${a.index()}',
		'global 4 on ${b.index()}']
	// Despawning the watched entity despawns its observer.
	w.despawn(a)
	assert w.observers.lists[event_key_of[Hit](mut w)].entity.len <= 1
}

@[Propagate]
struct Bubble {
	entity Entity
}

struct OnBubble {
	stop_at u64
mut:
	ev  On[Bubble]
	log ResMut[ObsLog]
}

fn (mut o OnBubble) run() ! {
	o.log.get_mut().items << 'at ${o.ev.entity().index()}'
	if o.ev.entity().to_bits() == o.stop_at {
		o.ev.propagate(false)
	}
}

struct TestParent {
	p Entity
}

fn test_propagation() {
	mut w := obs_world()
	root := w.spawn(ObsA{})
	mid := w.spawn(TestParent{root})
	leaf := w.spawn(TestParent{mid})
	w.parent_fn = fn (w &World, e Entity) ?Entity {
		return w.get[TestParent](e)?.p
	}
	w.add_observer(observer(OnBubble{ stop_at: mid.to_bits() }))
	w.trigger(Bubble{leaf})
	assert obs_items(w) == ['at ${leaf.index()}', 'at ${mid.index()}']
}

struct SpawnOnPing {
mut:
	ev       On[Ping]
	commands Commands
}

fn (mut o SpawnOnPing) run() ! {
	o.commands.spawn(ObsA{o.ev.event().n})
}

struct CountA {
	a &ObsA
}

fn test_observer_commands_and_run_if() {
	mut w := obs_world()
	w.add_observer(observer(SpawnOnPing{}).run_if(run_once()))
	w.trigger(Ping{9})
	w.trigger(Ping{10})
	mut q := w.query[CountA]()
	assert q.count(w) == 1
}

// A propagating event with its own route: up `TestParent`, then to `hop`.
@[Propagate]
struct Routed {
	entity Entity
	hop    u64
}

fn (_ Routed) event_traversal() {}

fn (r &Routed) traverse(w &World, current Entity) ?Entity {
	if p := w.get[TestParent](current) {
		return p.p
	}
	if current.to_bits() != r.hop {
		return Entity.from_bits(r.hop)
	}
	return none
}

struct OnRouted {
mut:
	ev  On[Routed]
	log ResMut[ObsLog]
}

fn (mut o OnRouted) run() ! {
	// The event's own target follows the propagation (Bevy's `set_event_target`).
	assert o.ev.event().entity == o.ev.entity()
	o.log.get_mut().items << 'at ${o.ev.entity().index()}'
}

fn test_custom_traversal() {
	mut w := obs_world()
	extra := w.spawn(ObsA{})
	root := w.spawn(ObsA{})
	leaf := w.spawn(TestParent{root})
	w.add_observer(observer(OnRouted{}))
	w.trigger(Routed{leaf, extra.to_bits()})
	assert obs_items(w) == ['at ${leaf.index()}', 'at ${root.index()}', 'at ${extra.index()}']
}
