// Module world_serialization is Bevy's `bevy_world_serialization` (the
// pre-BSN scene model): `DynamicWorld` captures entities and resources
// through reflection, writes and reads Bevy's `.scn.ron` format, and
// spawns into a world with entity mapping. `DynamicWorldRoot` spawns a
// loaded scene asset as children of its entity.
module world_serialization

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.reflect

// DynamicComponent is one reflected component value.
pub struct DynamicComponent {
pub mut:
	type_path string
	value     reflect.Value
}

// DynamicEntity is one entity of a scene.
pub struct DynamicEntity {
pub mut:
	entity     ecs.Entity
	components []DynamicComponent
}

// DynamicWorld is a reflected copy of (part of) a world (Bevy's
// `DynamicWorld`, formerly `DynamicScene`).
pub struct DynamicWorld {
pub mut:
	resources []DynamicComponent
	entities  []DynamicEntity
}

// WorldFilter selects which component types a builder extracts (Bevy's
// `WorldFilter`): all but denied, or only allowed ones.
pub struct WorldFilter {
pub mut:
	allow_all bool = true
	allow     []string // type paths
	deny      []string
}

// allows reports whether a type path passes the filter.
pub fn (f &WorldFilter) allows(path string) bool {
	if path in f.deny {
		return false
	}
	return f.allow_all || path in f.allow
}

// DynamicWorldBuilder extracts entities and resources (Bevy's
// `DynamicWorldBuilder`).
pub struct DynamicWorldBuilder {
pub mut:
	component_filter WorldFilter
	resource_filter  WorldFilter
mut:
	world  &ecs.World = unsafe { nil }
	result DynamicWorld
}

// DynamicWorldBuilder.from_world starts a builder over `w`.
pub fn DynamicWorldBuilder.from_world(w &ecs.World) DynamicWorldBuilder {
	return DynamicWorldBuilder{
		world: w
	}
}

fn registration_of(w &ecs.World, id ecs.ComponentId) ?&reflect.TypeRegistration {
	if w.type_registry_ptr_get() == unsafe { nil } {
		return none
	}
	info := w.components().get_info(id)?
	return w.type_registry_ptr_get().get_by_idx(info.type_idx)
}

// extract_entities adds `entities` with every registered, allowed
// component. Resource entities are skipped (Bevy's `IS_RESOURCE` check).
pub fn (mut b DynamicWorldBuilder) extract_entities(entities []ecs.Entity) &DynamicWorldBuilder {
	w := b.world
	for e in entities {
		if w.is_resource_entity(e) {
			continue
		}
		mut de := DynamicEntity{
			entity: e
		}
		loc := w.location(e) or { continue }
		for id in w.archetypes().get(loc.archetype_id).components {
			reg := registration_of(w, id) or { continue }
			if !b.component_filter.allows(reg.info.type_path) {
				continue
			}
			rc := reflect.data[ecs.ReflectComponent](reg) or { continue }
			if v := rc.get(w, e) {
				de.components << DynamicComponent{reg.info.type_path, v}
			}
		}
		b.result.entities << de
	}
	return unsafe { b }
}

// extract_resources adds every registered, allowed resource.
pub fn (mut b DynamicWorldBuilder) extract_resources() &DynamicWorldBuilder {
	w := b.world
	if w.type_registry_ptr_get() == unsafe { nil } {
		return unsafe { b }
	}
	for reg in w.type_registry_ptr_get().iter() {
		rc := reflect.data[ecs.ReflectComponent](reg) or { continue }
		if !rc.is_resource || !b.resource_filter.allows(reg.info.type_path) {
			continue
		}
		get := rc.get_resource or { continue }
		if v := get(w) {
			b.result.resources << DynamicComponent{reg.info.type_path, v}
		}
	}
	return unsafe { b }
}

// build returns the extracted world.
pub fn (b &DynamicWorldBuilder) build() DynamicWorld {
	return b.result
}

// DynamicWorld.from_world extracts every non-resource entity and every registered
// resource (Bevy's `DynamicWorld::from_world`).
pub fn DynamicWorld.from_world(w &ecs.World) DynamicWorld {
	mut b := DynamicWorldBuilder.from_world(w)
	b.extract_entities(w.all_entities())
	b.extract_resources()
	return b.build()
}

// to_value returns the scene in Bevy's layout: `resources` then
// `entities`, entities sorted by id bits, components sorted by type path.
pub fn (d &DynamicWorld) to_value() reflect.Value {
	mut res := d.resources.clone()
	res.sort(a.type_path < b.type_path)
	mut ents := d.entities.clone()
	ents.sort(a.entity.to_bits() < b.entity.to_bits())
	mut res_entries := []reflect.Entry{}
	for r in res {
		res_entries << reflect.Entry{reflect.str_value(r.type_path), r.value}
	}
	mut ent_entries := []reflect.Entry{}
	for e in ents {
		mut comps := e.components.clone()
		comps.sort(a.type_path < b.type_path)
		mut ce := []reflect.Entry{}
		for c in comps {
			ce << reflect.Entry{reflect.str_value(c.type_path), c.value}
		}
		ent_entries << reflect.Entry{reflect.number(e.entity.to_bits().str()), reflect.struct_value('', [
			reflect.Field{'components', reflect.map_value(ce)},
		])}
	}
	return reflect.struct_value('', [
		reflect.Field{'resources', reflect.map_value(res_entries)},
		reflect.Field{'entities', reflect.map_value(ent_entries)},
	])
}

// serialize writes the scene as RON with Bevy's settings.
pub fn (d &DynamicWorld) serialize() string {
	return d.to_value().to_ron()
}

// DynamicWorld.parse reads a scene file.
pub fn DynamicWorld.parse(text string) !DynamicWorld {
	v := reflect.parse_ron(text)!
	mut out := DynamicWorld{}
	if res := v.field('resources') {
		mut seen := map[string]bool{}
		for e in res.entries {
			if e.key.text in seen {
				return error('duplicate reflect type `${e.key.text}` in resources')
			}
			seen[e.key.text] = true
			out.resources << DynamicComponent{e.key.text, e.value}
		}
	}
	if ents := v.field('entities') {
		for e in ents.entries {
			bits := e.key.text.u64()
			if bits & 0xffff_ffff == 0 {
				return error('invalid entity id ${bits}')
			}
			mut de := DynamicEntity{
				entity: ecs.Entity.from_bits(bits)
			}
			if comps := e.value.field('components') {
				mut seen := map[string]bool{}
				for c in comps.entries {
					if c.key.text in seen {
						return error('duplicate reflect type `${c.key.text}`')
					}
					seen[c.key.text] = true
					de.components << DynamicComponent{c.key.text, c.value}
				}
			}
			out.entities << de
		}
	}
	return out
}

// write_to_world spawns the scene's entities into `w` (or reuses those in
// `mapper`), inserts their components, maps entity references through
// the mapper and inserts resources last (Bevy's `write_to_world_with`).
pub fn (d &DynamicWorld) write_to_world(mut w ecs.World, mut mapper ecs.EntityMapper) ! {
	registry := w.type_registry()
	for de in d.entities {
		if de.entity.to_bits() !in mapper.map {
			mapper.map[de.entity.to_bits()] = w.spawn_empty()
		}
	}
	for de in d.entities {
		target := mapper.get(de.entity)
		for c in de.components {
			reg := registry.get_by_path(c.type_path) or {
				return error('no registration found for type `${c.type_path}` (call app.register_type)')
			}
			rc := reflect.data[ecs.ReflectComponent](reg) or {
				return error('type `${c.type_path}` is registered but not as a component')
			}
			rc.insert_mapped(mut w, target, c.value, mapper)!
		}
	}
	for r in d.resources {
		reg := registry.get_by_path(r.type_path) or {
			return error('no registration found for type `${r.type_path}`')
		}
		rc := reflect.data[ecs.ReflectComponent](reg) or { continue }
		ins := rc.insert_resource or { continue }
		ins(mut w, r.value)!
	}
}

// DynamicWorldLoader loads `.scn` / `.scn.ron` files (Bevy's
// `WorldAssetLoader`).
pub struct DynamicWorldLoader {}

// SceneSettings has no settings.
pub struct SceneSettings {}

// extensions lists the scene extensions.
pub fn (l &DynamicWorldLoader) extensions() []string {
	return ['scn', 'scn.ron']
}

// load parses a scene.
pub fn (l &DynamicWorldLoader) load(bytes []u8, _ &SceneSettings, mut _ asset.LoadContext) !DynamicWorld {
	return DynamicWorld.parse(bytes.bytestr())!
}

// DynamicWorldRoot spawns its scene asset as children of its entity
// (Bevy's `DynamicWorldRoot`).
pub struct DynamicWorldRoot {
pub:
	handle asset.Handle[world_serialization.DynamicWorld]
}

// WorldInstanceReady is triggered on the root entity once its scene is
// spawned (Bevy's entity event).
pub struct WorldInstanceReady {
pub:
	entity ecs.Entity
}

// WorldInstance marks a root whose scene was spawned.
pub struct WorldInstance {
pub:
	// Top-level entities created beneath a WorldAssetRoot.
	entities []ecs.Entity
}

// WorldSerializationPlugin registers the scene asset, its loader and the
// spawner (Bevy's `WorldSerializationPlugin`).
pub struct WorldSerializationPlugin {}

// build registers the asset type, loader and spawner.
pub fn (p WorldSerializationPlugin) build(mut a app.App) {
	a.insert_resource(WorldAssetDiagnostics{})
	asset.init_asset[DynamicWorld](mut a)
	asset.init_asset[WorldAsset](mut a)
	asset.register_loader[DynamicWorldLoader, DynamicWorld, SceneSettings](mut a, DynamicWorldLoader{})
	a.add_systems(app.spawn_scene, ecs.system(SpawnDynamicWorlds{}))
	a.add_systems(app.spawn_scene, ecs.system(SpawnWorldAssets{}))
}

// SpawnDynamicWorlds spawns loaded scenes under their roots, re-queuing
// roots whose asset is still loading.
struct SpawnDynamicWorlds {
mut:
	world ecs.WorldAccess
}

fn (mut s SpawnDynamicWorlds) run() ! {
	mut w := s.world.get_mut()
	root_id := w.register_component[DynamicWorldRoot]()
	inst_id := w.register_component[WorldInstance]()
	scenes := w.resource[asset.Assets[DynamicWorld]]()
	for e in w.entities_with_id(root_id) {
		if _ := w.get[WorldAssetRoot](e) {
			set_world_asset_error(mut w, e.to_bits(), 'WorldAssetRoot and DynamicWorldRoot are mutually exclusive')
			continue
		}
		if _ := w.get_by_id(e, inst_id) {
			continue
		}
		p := w.get_by_id(e, root_id) or { continue }
		root := unsafe { &DynamicWorldRoot(p) }
		scene := scenes.get_handle(root.handle) or { continue }
		mut mapper := ecs.EntityMapper{}
		scene.write_to_world(mut w, mut mapper)!
		for _, child in mapper.map {
			if _ := w.parent(child) {
				continue
			}
			w.insert(child, ecs.ChildOf{e})!
		}
		w.insert(e, WorldInstance{})!
		w.trigger(WorldInstanceReady{e})
	}
}
