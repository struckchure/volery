module ecs

import volery.pkg.reflect

// The bridge between reflection and the ECS (Bevy's `bevy_ecs::reflect`):
// `AppTypeRegistry`, the `ReflectComponent` type data used by scenes and
// BRP, and entity mapping.
//
// Components are registered for reflection explicitly with
// `World.register_reflect[T]()` (`app.register_type[T]()`): first-use
// registration from `spawn` would compile reflection code for every
// component, including engine-internal ones holding pointers and closures.

// AppTypeRegistry is the world's type registry (Bevy's resource).
pub struct AppTypeRegistry {
pub mut:
	registry &reflect.TypeRegistry = reflect.TypeRegistry.new()
}

// ReflectComponent is the type data scenes and BRP use to read and write
// a component without knowing its type (Bevy's `ReflectComponentFns`).
pub struct ReflectComponent {
pub:
	// register registers the component with the world.
	register fn (mut w World) ComponentId @[required]
	// insert inserts or replaces the component on `e` from a value.
	insert fn (mut w World, e Entity, v reflect.Value) ! @[required]
	// insert_mapped is `insert` with entity fields mapped first, so hooks
	// see the final references (Bevy's `apply_or_insert_mapped`).
	insert_mapped fn (mut w World, e Entity, v reflect.Value, mapper &EntityMapper) ! @[required]
	// get returns `e`'s component as a value.
	get fn (w &World, e Entity) ?reflect.Value @[required]
	// remove removes the component from `e`.
	remove fn (mut w World, e Entity) ! @[required]
	// map_entities rewrites the `Entity` fields of `e`'s component.
	map_entities fn (mut w World, e Entity, mapper &EntityMapper) @[required]
	// insert_resource and get_resource are set for resources.
	insert_resource ?fn (mut w World, v reflect.Value) !
	get_resource    ?fn (w &World) ?reflect.Value
	// is_resource is true for types registered as resources.
	is_resource bool
}

// type_registry returns the world's registry, creating it on first use.
pub fn (mut w World) type_registry() &reflect.TypeRegistry {
	if w.type_registry_ptr == unsafe { nil } {
		w.type_registry_ptr = reflect.TypeRegistry.new()
	}
	return w.type_registry_ptr
}

// register_reflect registers component `T` for reflection, with its
// `ReflectComponent` data (Bevy's `register_type::<T>()` on a component).
pub fn (mut w World) register_reflect[T]() &reflect.TypeRegistration {
	mut r := w.type_registry()
	mut reg := r.register[T]()
	if _ := reflect.data[ReflectComponent](reg) {
		return reg
	}
	rc := &ReflectComponent{
		register:      fn [T](mut w World) ComponentId {
			return w.components.register_with(typeof[T]().idx, component_descriptor[T])
		}
		insert:        fn [T](mut w World, e Entity, v reflect.Value) ! {
			val := reflect.from_value[T](v)!
			w.insert(e, val)!
		}
		insert_mapped: fn [T](mut w World, e Entity, v reflect.Value, mapper &EntityMapper) ! {
			mut val := reflect.from_value[T](v)!
			map_entity_fields(mut val, mapper)
			w.insert(e, val)!
		}
		get:           fn [T](w &World, e Entity) ?reflect.Value {
			p := w.get[T](e)?
			return reflect.to_value(p)
		}
		remove:        fn [T](mut w World, e Entity) ! {
			w.remove[T](e)!
		}
		map_entities:  fn [T](mut w World, e Entity, mapper &EntityMapper) {
			id := w.components.register_with(typeof[T]().idx, component_descriptor[T])
			if p := w.get_by_id(e, id) {
				mut t := unsafe { &T(p) }
				map_entity_fields(mut t, mapper)
			}
		}
	}
	reflect.insert_data(mut reg, rc)
	return reg
}

// register_reflect_resource registers resource `T` for reflection; in 0.20
// resources are entities, so it is `register_reflect` marked as a
// resource.
pub fn (mut w World) register_reflect_resource[T]() &reflect.TypeRegistration {
	mut reg := w.register_reflect[T]()
	if rc := reflect.data[ReflectComponent](reg) {
		mut c := unsafe { rc }
		unsafe {
			c.is_resource = true
			c.insert_resource = fn [T](mut w World, v reflect.Value) ! {
				val := reflect.from_value[T](v)!
				w.insert_resource(val)
			}
			c.get_resource = fn [T](w &World) ?reflect.Value {
				p := w.get_resource[T]()?
				return reflect.to_value(p)
			}
		}
	}
	return reg
}

// EntityMapper maps entity ids from one world (a scene) to another
// (Bevy's `SceneEntityMapper`).
pub struct EntityMapper {
pub mut:
	map map[u64]Entity
}

// get maps `e`, returning it unchanged when it has no mapping.
pub fn (m &EntityMapper) get(e Entity) Entity {
	return m.map[e.to_bits()] or { e }
}

fn map_entity_fields[T](mut t T, mapper &EntityMapper) {
	$if T is $struct {
		$for f in T.fields {
			$if f.typ is Entity {
				t.$(f.name) = mapper.get(t.$(f.name))
			} $else $if f.typ is []Entity {
				t.$(f.name) = t.$(f.name).map(mapper.get(it))
			}
		}
	}
}

// to_ron writes an entity as its bits (Bevy's `Entity` serialisation).
pub fn (e Entity) to_ron() reflect.Value {
	return reflect.number(e.to_bits().str())
}

// from_ron reads an entity from its bits.
pub fn (mut e Entity) from_ron(v reflect.Value) ! {
	e = Entity.from_bits(v.text.u64())
}

// type_registry_ptr_get returns the registry, or nil before any
// registration (read-only access for scene extraction).
pub fn (w &World) type_registry_ptr_get() &reflect.TypeRegistry {
	return w.type_registry_ptr
}

// is_resource_entity reports whether `e` holds a resource.
pub fn (w &World) is_resource_entity(e Entity) bool {
	return w.get_by_id(e, w.is_resource) != none
}

// all_entities returns every spawned entity, in archetype order.
pub fn (w &World) all_entities() []Entity {
	mut out := []Entity{}
	for a in w.archetypes.all() {
		for ae in a.entities() {
			out << ae.entity
		}
	}
	return out
}
