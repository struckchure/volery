# D10: named bundle structs and merged commands

**Status:** accepted, Phase 0 (2026-11-09), with one change (duplicates are caught at first use). Prototype: `spikes/ecs/bundle.v`, `commands.v`. Roadmap: [D10 notes](../../roadmap.md#d10-named-bundle-structs).

## Bevy's mechanism

- A bundle is any tuple of components (or a `#[derive(Bundle)]` struct), nested freely: `commands.spawn((Player, Health(100), Sprite::default()))`. The `Bundle` trait, implemented for tuples by `all_tuples!`, lists component ids and moves values out of the tuple without copies (`MovingPtr`, `DynamicBundle`).
- `BundleInfo` is built once per bundle type: `new` panics on duplicate components and appends required components. The archetype transition is cached as an edge per bundle id, so a repeated insert into the same archetype is a lookup (`docs/bevy/01-ecs-data-model.md` §2.8).
- Commands are queued as type-erased closures in a byte buffer and applied at sync points.

## Why Bevy built it that way

Tuples give one-off combinations with no declaration, and `all_tuples!` is how Rust gets variadic behaviour. Moving out of tuples through raw pointers avoids copies because Rust has no placement new.

## V design

```v
@[ecs.Bundle]
struct PlayerBundle {
	Mover                       // embedded bundle, flattened
	hp     Health = Health{100} // field defaults replace ..default()
	sprite Sprite
}

world.spawn(PlayerBundle{ sprite: Sprite{ image: img } })
commands.spawn(Player{}).insert(Health{}) // deferred chain, applied as one move
```

- A struct marked `@[ecs.Bundle]` is a bundle. Its fields are components or nested bundles (named or embedded), flattened by comptime recursion into a list of (component id, byte offset, size). The list is built once per bundle type and cached with the archetype edge it leads to, so a repeated spawn is a cache lookup plus one copy per component.
- Without the attribute, a struct is one component. A debug-build check warns once when such a struct's fields are all registered components.
- `Commands` queues spawns, inserts and despawns. Consecutive commands on one entity merge into one, so a chain is one archetype move. Queued bytes live in scanned memory (D7), so components holding strings or references stay alive while queued. Entity ids are reserved when the command is queued.

## Spike evidence

| Claim | Evidence |
|---|---|
| Flat, embedded and named nested bundles flatten; field defaults work | `bundle_test.v` `test_flat_and_embedded_bundles_with_defaults`, `test_named_nested_bundle` |
| One archetype move per spawn; repeat spawns reuse the cached edge | `test_one_move_per_spawn_and_cached_transition` |
| Inserting a bundle moves once, or writes in place when all components are present | `test_insert_bundle_moves_once_and_replaces_in_place` |
| Command chains apply as one move; despawn commands; reserved ids | `test_commands_merge_chains_into_one_move`, `test_despawn_command_and_reserved_ids` |
| Queued references survive GC | `test_queued_references_survive_gc` |
| Missing `@[ecs.Bundle]` warns once; a duplicate component is an error naming both | `test_unmarked_bundle_warns_once`, `test_duplicate_component_in_bundle_is_an_error` |
| `spawn_many` (2,000 entities × 15 components, then clear): 1.15 ms | `spikes/ecs/README.md` § T8a |

## Changes found in Phase 0

1. **A duplicate component is an error at the bundle type's first use, not at compile time.** V cannot compare two field types at compile time: `$if f.typ is g.typ` is an error in plain code and silently false in generic code (`spikes/v_capabilities/comptime_test.v` `test_comparing_two_field_types_is_silently_false_in_generics`). The check runs once per bundle type; `insert` returns the error and `spawn` panics, as Bevy panics at bundle registration.
2. **Users write `@[ecs.Bundle]`**, not `@[Bundle]`: attribute schemas are module-qualified like types.
3. **V bug worked around:** inside `$for a in T.attributes`, inferring a generic from `&param` gives the pointer type (`bundle_info[&Dup]`), which produced wrong offsets and a segfault. Calls there pass explicit type arguments (`bundle_info[T](&c)`); pinned in `comptime_test.v` `test_inference_inside_attribute_loop_adds_a_pointer`.

## Costs carried forward

- One-off combinations need a declared struct; required components and merged command chains keep this rare.
- Immediate `world.spawn(..).insert(..)` chains move once per call; only deferred commands merge.
- Scenes, BRP and reflection need a separate dynamic path (component id plus pointer pairs), as in Bevy.
- The spike applies commands after every system; Bevy applies them at sync points (Phases 2 and 3).
