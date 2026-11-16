module ecs

import volery.pkg.reflect

struct RbPos {
	x f32
	y f32
}

struct RbLink {
	target Entity
}

fn test_reflect_component() {
	mut w := World.new()
	reg := w.register_reflect[RbPos]()
	e := w.spawn_empty()
	rc := reflect.data[ReflectComponent](reg)?
	rc.insert(mut w, e, reflect.parse_ron('(x: 1.0, y: 2.0)')!)!
	assert w.get[RbPos](e)?.y == 2
	assert rc.get(w, e)?.to_ron().contains('y: 2.0')
	rc.remove(mut w, e)!
	assert w.get[RbPos](e) == none
}

fn test_entity_mapping() {
	mut w := World.new()
	reg := w.register_reflect[RbLink]()
	a := w.spawn_empty()
	b := w.spawn_empty()
	e := w.spawn(RbLink{a})
	mut m := EntityMapper{}
	m.map[a.to_bits()] = b
	rc := reflect.data[ReflectComponent](reg)?
	rc.map_entities(mut w, e, &m)
	assert w.get[RbLink](e)?.target == b
	assert reflect.to_value(&e).text == e.to_bits().str()
}
