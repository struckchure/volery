module extract

import volery.pkg.ecs
import volery.pkg.log as vlog

const log = vlog.target('volery.extract')

// Entity sync (Bevy's `sync_world.rs`). A main-world entity with
// `SyncToSubWorld` gets a mirror entity in each sub world that has an
// `ExtractPlugin`; the mirror holds `MainEntity`. Bevy inserts
// `SubEntity<L>` on the main entity (an archetype move per entity and
// label); Volery keeps a dense side table from the main entity's index to
// the sub entity in the sub-app's `SyncState` (spec §3.3), so main
// entities do not move, and `SyncState.sub_entity` is the accessor.

// SyncToSubWorld marks a main-world entity to mirror into the sub worlds
// (Bevy's `SyncToSubWorld<L>`). Bevy has one marker per sub-app label;
// Volery's labels are values, so one marker serves every sub-app with an
// `ExtractPlugin`.
@[volery.ecs.SparseSet]
pub struct SyncToSubWorld {}

// MainEntity is the main-world entity a sub-world entity mirrors (Bevy's
// `MainEntity`).
pub struct MainEntity {
pub:
	entity ecs.Entity
}

// id returns the main-world entity.
pub fn (m MainEntity) id() ecs.Entity {
	return m.entity
}

// TemporaryEntity marks a sub-world entity that is despawned at the end of
// each sub-app update, in the plugin's despawn set (Bevy's
// `TemporaryEntity<L>`).
pub struct TemporaryEntity {}

// RecordKind says what an `EntityRecord` asks the sync to do.
enum RecordKind {
	added
	removed
	component_removed
}

// ComponentRemover removes a synced component's extracted data from a sub
// entity.
pub type ComponentRemover = fn (mut sub ecs.World, e ecs.Entity)

// EntityRecord is one pending change (Bevy's `EntityRecord`).
struct EntityRecord {
	kind   RecordKind
	entity ecs.Entity // main entity (added, component_removed) or sub entity (removed)
	remove ?ComponentRemover
}

struct SyncSlot {
mut:
	main ecs.Entity = ecs.entity_placeholder
	sub  ecs.Entity = ecs.entity_placeholder
}

// SyncState is one sub-app's sync and extract state (Bevy's
// `PendingSyncEntity<L>` plus the `SubEntity<L>` components): the pending
// records, the main-index → sub-entity table and, during extract, the main
// world.
@[heap]
pub struct SyncState {
mut:
	pending []EntityRecord
	slots   []SyncSlot
	main    &ecs.World = unsafe { nil }
}

// SyncState.new returns an empty state.
pub fn SyncState.new() &SyncState {
	return &SyncState{}
}

// sub_entity returns the sub-world entity mirroring main entity `e` (Bevy's
// `SubEntity<L>` component), if it is synced.
pub fn (s &SyncState) sub_entity(e ecs.Entity) ?ecs.Entity {
	i := int(e.index_u32())
	if i < s.slots.len && s.slots[i].main == e {
		return s.slots[i].sub
	}
	return none
}

// synced_count returns how many main entities are mirrored.
pub fn (s &SyncState) synced_count() int {
	mut n := 0
	for slot in s.slots {
		if slot.main != ecs.entity_placeholder {
			n++
		}
	}
	return n
}

// push_added records that `e` gained `SyncToSubWorld`.
pub fn (mut s SyncState) push_added(e ecs.Entity) {
	s.pending << EntityRecord{
		kind:   .added
		entity: e
	}
}

// push_removed records that `e` lost `SyncToSubWorld` (or was despawned):
// its mirror is forgotten now and despawned at the next sync.
pub fn (mut s SyncState) push_removed(e ecs.Entity) {
	sub := s.sub_entity(e) or { return }
	s.slots[int(e.index_u32())] = SyncSlot{}
	s.pending << EntityRecord{
		kind:   .removed
		entity: sub
	}
}

// push_component_removed records that a synced component left `e`;
// `remove` drops its extracted data from the mirror at the next sync.
pub fn (mut s SyncState) push_component_removed(e ecs.Entity, remove ComponentRemover) {
	s.pending << EntityRecord{
		kind:   .component_removed
		entity: e
		remove: remove
	}
}

// entity_sync applies the pending records to `sub` (Bevy's
// `entity_sync_system`): new mirrors are spawned with `MainEntity`,
// removed ones despawned, removed components dropped. It panics when an
// entity is synced twice, as Bevy does.
pub fn (mut s SyncState) entity_sync(mut main ecs.World, mut sub ecs.World) {
	records := s.pending.clone()
	s.pending.clear()
	for r in records {
		match r.kind {
			.added {
				if !main.contains(r.entity) {
					continue
				}
				if _ := s.sub_entity(r.entity) {
					panic('Attempting to synchronize an entity that has already been synchronized!')
				}
				id := sub.spawn(MainEntity{r.entity})
				i := int(r.entity.index_u32())
				for s.slots.len <= i {
					s.slots << SyncSlot{}
				}
				s.slots[i] = SyncSlot{r.entity, id}
			}
			.removed {
				if sub.contains(r.entity) {
					sub.despawn(r.entity)
				}
			}
			.component_removed {
				se := s.sub_entity(r.entity) or { continue }
				if f := r.remove {
					if sub.contains(se) {
						f(mut sub, se)
					}
				}
			}
		}
	}
}

// main_world returns the main world while extract runs; it panics outside
// extract.
pub fn (s &SyncState) main_world() &ecs.World {
	if isnil(s.main) {
		panic('The main world is only available during extract.')
	}
	return s.main
}

// OnSyncAdd queues a mirror when `SyncToSubWorld` is added (Bevy's
// observer in `SyncWorldPlugin`).
struct OnSyncAdd {
mut:
	ev    ecs.On[ecs.Add[SyncToSubWorld]]
	state voidptr
}

fn (mut o OnSyncAdd) run() ! {
	mut st := unsafe { &SyncState(o.state) }
	st.push_added(o.ev.entity())
}

// OnSyncRemove queues a mirror's despawn when `SyncToSubWorld` is removed
// or its entity despawned.
struct OnSyncRemove {
mut:
	ev    ecs.On[ecs.Remove[SyncToSubWorld]]
	state voidptr
}

fn (mut o OnSyncRemove) run() ! {
	mut st := unsafe { &SyncState(o.state) }
	st.push_removed(o.ev.entity())
}

// sync_observers returns the two observers that feed `state` from a main
// world (Bevy's `SyncWorldPlugin`).
pub fn sync_observers(state &SyncState) []ecs.ObserverConfig {
	return [ecs.observer(OnSyncAdd{
		state: voidptr(state)
	}), ecs.observer(OnSyncRemove{
		state: voidptr(state)
	})]
}

// DespawnTemporaryEntities despawns every `TemporaryEntity`, highest index
// first, so the next frame's spawns get the same low indices (Bevy's
// `despawn_temporary_entities`).
struct DespawnTemporaryEntities {
mut:
	world ecs.WorldAccess
}

fn (mut s DespawnTemporaryEntities) run() ! {
	mut w := s.world.get_mut()
	id := w.register_component[TemporaryEntity]()
	mut es := w.entities_with_id(id)
	es.sort(a.index_u32() < b.index_u32())
	for i := es.len - 1; i >= 0; i-- {
		w.despawn(es[i])
	}
}
