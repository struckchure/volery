module world_serialization

import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.transform

// The pinned V emitter can emit public scene-root layouts from an imported
// module without emitting their generic Handle layouts when only the explicit
// glTF spawn API is used. Instantiate those layouts in their defining module;
// this creates no stores, plugins, ownership claims or GPU resources.
fn init() {
	dynamic := asset.Handle[world_serialization.DynamicWorld]{}
	typed := asset.Handle[world_serialization.WorldAsset]{}
	_ = dynamic.id.untyped()
	_ = typed.id.untyped()
}

// WorldBlueprint is a reusable, immutable typed scene recipe. Implementations
// preflight before inserting entities and return the top-level entities they
// own. All created entities must descend from root. Implementations must not
// overwrite existing components/resources or remove existing entities. Missing
// root defaults may be supplied after preflight; registration belongs to App.
pub interface WorldBlueprint {
	instantiate(mut world ecs.World, root ecs.Entity) !WorldInstance
}

// WorldAsset is the typed, non-serialized scene format. Dependencies held inside
// the blueprint interface MUST be listed explicitly; interface values are opaque
// to the automatic asset visitor. DynamicWorld remains the reflected RON format.
pub struct WorldAsset {
pub:
	blueprint    WorldBlueprint
	dependencies []asset.ExplicitDependency
}

pub struct WorldAssetRoot {
pub:
	handle asset.Handle[world_serialization.WorldAsset]
}

// required supplies the spatial hierarchy root needed by TransformPlugin.
// An explicitly authored Transform is preserved by normal required insertion.
pub fn (_ WorldAssetRoot) required() []ecs.Required {
	return [ecs.require(transform.identity)]
}

// instantiate also supports explicit instantiation without a scheduled root.
pub fn (scene &WorldAsset) instantiate(mut world ecs.World, root ecs.Entity) !WorldInstance {
	if !world.entities().contains(root) {
		return error('WorldAsset: root is not alive')
	}
	return scene.blueprint.instantiate(mut world, root)
}

// instantiate maps reflected components into descendants of a typed scene root.
pub fn (scene DynamicWorld) instantiate(mut world ecs.World, root ecs.Entity) !WorldInstance {
	if scene.resources.len != 0 {
		return error('WorldAsset: DynamicWorld blueprints cannot contain resources')
	}
	mut mapper := ecs.EntityMapper{}
	scene.write_to_world(mut world, mut mapper) or {
		for _, entity in mapper.map {
			world.despawn(entity)
		}
		return err
	}
	mut entities := []ecs.Entity{}
	for _, entity in mapper.map {
		if _ := world.parent(entity) {
			continue
		}
		world.insert(entity, ecs.ChildOf{root})!
		entities << entity
	}
	return WorldInstance{ entities: entities }
}

struct SpawnedWorldAsset {
	handle   asset.Handle[world_serialization.WorldAsset]
	revision u64
	instance WorldInstance
}

// WorldAssetDiagnostics records the latest per-root spawn/reload failure.
// Failures preserve the previous instance and do not abort the App schedule.
pub struct WorldAssetDiagnostics {
pub mut:
	errors map[u64]string
}

fn set_world_asset_error(mut world ecs.World, entity u64, message string) {
	if previous := world.resource[world_serialization.WorldAssetDiagnostics]().errors[entity] {
		if previous == message {
			return
		}
	}
	mut access := world.resource_mut[world_serialization.WorldAssetDiagnostics]()
	mut diagnostics := access.get_mut()
	diagnostics.errors[entity] = message
}

fn clear_world_asset_error(mut world ecs.World, entity u64) {
	if entity !in world.resource[world_serialization.WorldAssetDiagnostics]().errors {
		return
	}
	mut access := world.resource_mut[world_serialization.WorldAssetDiagnostics]()
	mut diagnostics := access.get_mut()
	diagnostics.errors.delete(entity)
}

// State is held by the system, so removing a root component can still clean up
// its spawned hierarchy. Root despawn is already recursively handled by ECS.
struct SpawnWorldAssets {
mut:
	world     ecs.WorldAccess
	instances map[u64]SpawnedWorldAsset
}

fn (mut system SpawnWorldAssets) run() ! {
	mut world := system.world.get_mut()
	scenes := world.resource[asset.Assets[WorldAsset]]()
	mut roots := map[u64]WorldAssetRoot{}
	id := world.register_component[WorldAssetRoot]()
	for entity in world.entities_with_id(id) {
		roots[entity.to_bits()] = world.get[WorldAssetRoot](entity) or { continue }
	}
	for bits in world.resource[WorldAssetDiagnostics]().errors.keys() {
		if bits !in roots {
			clear_world_asset_error(mut world, bits)
		}
	}
	for bits, previous in system.instances {
		entity := ecs.Entity.from_bits(bits)
		if bits !in roots {
			// A despawned root has already taken its hierarchy with it.
			for child in previous.instance.entities {
				if world.contains(child) {
					world.despawn(child)
				}
			}
			system.instances.delete(bits)
			if world.contains(entity) {
				world.remove[WorldInstance](entity)!
			}
		}
	}
	for bits, root in roots {
		entity := ecs.Entity.from_bits(bits)
		if _ := world.get[DynamicWorldRoot](entity) {
			set_world_asset_error(mut world, bits, 'WorldAssetRoot and DynamicWorldRoot are mutually exclusive')
			continue
		}
		scene := scenes.get_handle(root.handle) or { continue }
		revision := scenes.revision(root.handle.id) or { u64(0) }
		if previous := system.instances[bits] {
			if previous.handle == root.handle && previous.revision == revision {
				clear_world_asset_error(mut world, bits)
				continue
			}
		}
		// Stage the replacement alongside the old hierarchy. Blueprint contracts
		// prohibit existing-state mutation. Discard new children on failure.
		before := world.children(entity).clone()
		instance := scene.instantiate(mut world, entity) or {
			for child in world.children(entity) {
				if child !in before {
					world.despawn(child)
				}
			}
			set_world_asset_error(mut world, bits, err.msg())
			continue
		}
		if previous := system.instances[bits] {
			for child in previous.instance.entities {
				if world.contains(child) {
					world.despawn(child)
				}
			}
		}
		world.insert(entity, instance)!
		clear_world_asset_error(mut world, bits)
		system.instances[bits] = SpawnedWorldAsset{
			handle:   root.handle
			revision: revision
			instance: instance
		}
		world.trigger(WorldInstanceReady{entity})
	}
}
