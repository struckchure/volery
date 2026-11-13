module world_serialization

import volery.ecs
import volery.math

// Scene tests (adapted from Bevy's `serde.rs` and `dynamic_world.rs`).

@[volery.reflect.TypePath('world_serialization::ComponentA')]
struct ComponentA {
	x f32
	y f32
}

@[volery.reflect.TypePath('world_serialization::ResourceA')]
struct ResourceA {
	score int
}

@[volery.reflect.TypePath('world_serialization::Link')]
struct Link {
	other ecs.Entity
}

@[volery.reflect.TypePath('world_serialization::Pos')]
struct Pos {
	v math.Vec3
}

fn setup() &ecs.World {
	mut w := ecs.World.new()
	w.register_reflect[ComponentA]()
	w.register_reflect[Link]()
	w.register_reflect[Pos]()
	w.register_reflect_resource[ResourceA]()
	return w
}

fn test_serialize_layout() {
	mut w := setup()
	a := w.spawn(ComponentA{1, 2})
	w.insert(a, Pos{math.Vec3{1, 0, 0}})!
	w.insert_resource(ResourceA{1})
	text := DynamicWorld.from_world(w).serialize()
	expected := '(
  resources: {
    "world_serialization::ResourceA": (
      score: 1,
    ),
  },
  entities: {
    ${a.to_bits()}: (
      components: {
        "world_serialization::ComponentA": (
          x: 1.0,
          y: 2.0,
        ),
        "world_serialization::Pos": (
          v: (1.0, 0.0, 0.0),
        ),
      },
    ),
  },
)'
	assert text == expected
}

fn test_round_trip_with_entity_mapping() {
	mut w := setup()
	a := w.spawn(ComponentA{3, 4})
	b := w.spawn(Link{a})
	w.insert_resource(ResourceA{7})
	text := DynamicWorld.from_world(w).serialize()
	mut w2 := setup()
	w2.spawn(ComponentA{9, 9}) // occupies ids so mapping is needed
	scene := DynamicWorld.parse(text)!
	mut m := ecs.EntityMapper{}
	scene.write_to_world(mut w2, mut m)!
	na := m.get(a)
	nb := m.get(b)
	assert w2.get[ComponentA](na)?.y == 4
	assert w2.get[Link](nb)?.other == na
	assert w2.resource[ResourceA]().score == 7
}

fn test_unregistered_type_errors() {
	mut w := ecs.World.new()
	scene := DynamicWorld.parse('(resources: {}, entities: {4294967297: (components: {"nope::X": ()})})')!
	mut m := ecs.EntityMapper{}
	scene.write_to_world(mut w, mut m) or {
		assert err.msg().contains('nope::X')
		return
	}
	assert false
}
