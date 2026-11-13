module ecs

// Entity access and cloning tests (adapted from Bevy's
// `world/entity_access` and `entity/clone_entities.rs`).

struct EaA {
	v int
}

struct EaB {
	s string
}

fn test_entity_world_mut() {
	mut w := World.new()
	e := w.spawn(EaA{1})
	mut em := w.entity(e)
	em.insert(EaB{'x'}).remove[EaA]()
	assert !em.contains[EaA]()
	assert em.get[EaB]()?.s == 'x'
	assert w.get_entity(e) != none
	em.despawn()
	assert w.get_entity(e) == none
	er := w.entity_ref(w.spawn(EaA{3}))?
	assert er.get[EaA]()?.v == 3
}

fn test_clone_entity() {
	mut w := World.new()
	src := w.spawn(EaA{5})
	w.insert(src, EaB{'hi'})!
	dst := w.clone_entity(src)!
	assert w.get[EaA](dst)?.v == 5
	assert w.get[EaB](dst)?.s == 'hi'
	only_a := w.clone_entity_with(src, fn (mut c EntityCloner) {
		c.deny[EaB]()
	})!
	assert w.get[EaA](only_a)?.v == 5
	assert w.get[EaB](only_a) == none
	only_b := w.clone_entity_with(src, fn (mut c EntityCloner) {
		c.deny_all()
		c.allow[EaB]()
	})!
	assert w.get[EaA](only_b) == none
	assert w.get[EaB](only_b) != none
}
