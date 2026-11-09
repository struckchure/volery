# ECS prototype (T3–T8)

Proves the D1, D9, D10 and D13 designs on V 0.5.2 `fe88363`. This is spike code: table storage only, one world, and a `Runner` frame loop instead of `App`. Phase 2 rewrites the ECS from these results; it does not move these files.

```sh
V_MACOS_V3_NO_FALLBACK=1 v -W test spikes/ecs
```

Code outside the spike imports it as `volery.spikes.ecs` (alias `ecs`).

## Files

| File | What |
|---|---|
| `storage.v` | `Entity`, entity table, columns (D7 memory kinds), archetypes |
| `registry.v` | First-use registration, dense `ComponentId`, descriptor from comptime, attribute schemas |
| `world.v` | `World`: spawn, insert, get, despawn, archetype lookup |
| `filters.v` | Query terms: `With`, `Without`, `Added`, `Changed`, `Or`, `Opt`, `Has`, `Ref`, `Mut` |
| `query.v` | `Query[D]`: field classification, access sets, archetype matching, cursor |
| `system.v` | `SystemParam`, param classification and recursion, conflict checks, `Skipped`, `EcsError` |
| `params.v` | `Single`, `Res`, `ResMut`, `WorldAccess`; resources as singleton entities |
| `frame.v` | `Runner`: `add_systems[T](.update)`, `Startup` then `Update` |

## Checkpoint B (T3a, T3b, T4)

| Gate | Result |
|---|---|
| G4 — registration | **Pass.** Ids are dense and stable; `spawn`, `insert`, `Query` init, param init and `insert_resource` register on first use; `register[T]()` is idempotent; the descriptor (name, size, scanned column, sparse and immutable flags, `on_add` hook) comes from comptime |
| G1 — query and systems | **Pass with three API changes** (below). Writing a read-only query field is a compile error (`field `vel` of struct `Moving` is immutable`); conflicting queries are rejected at init with both field names; `Without` filters make queries disjoint; local state, param groups, `@[optional]`, `Single` skipping and exclusive / read-all world access work |

### API changes to D1 found by the spike

The spec §3.6 example compiles and runs with these changes (see `system_test.v`):

```v
struct Moving {
	id          ecs.Entity
	vel         &Velocity
	hp          ecs.Opt[Health]       // was ?&Health
	with_player ecs.With[Player]
	moved       ecs.Changed[Velocity]
mut:
	pos &Position
}

fn (mut s Movement) run() ! {
	for mut m in s.q.iter_mut() {
		m.pos.x += m.vel.x * s.time.get().delta_secs()   // was s.time.delta_secs()
	}
	s.count++
}
```

1. **`ecs.Opt[T]` replaces `?&T`.** The engine has to fill each query field per row. V cannot take the address of an option field ("cannot take the address of an Option field"), `__offsetof` does not accept a comptime field name, and read-only fields cannot be assigned, so a read-only `?&T` field cannot be filled without relying on V's internal option layout. `Opt[T]` is a one-pointer struct; `if h := m.hp.get() {}` reads it. In the `mut:` section it gives write access.
2. **`Res[T]` needs `get()`.** V has no deref, so `s.time.delta_secs()` cannot reach `Time`. Same for `ResMut` (`get()` / `get_mut()`), `Ref`, `Mut`, `Single`, `WorldAccess`.
3. **`ecs.WorldAccess` replaces a `&World` field.** V requires reference fields to be initialised, so `&T{}` fails for a system with a `world &World` field, even in `unsafe`. `WorldAccess` in the `mut:` section makes the system exclusive (Bevy's `&mut World`); in the default section it is read access to everything (Bevy's `&World`). An exclusive system cannot have other params.

Also from T2: attribute schemas are module-qualified in user code (`@[ecs.Bundle]`, `@[ecs.SparseSet]`).

### How the query fills read-only fields

V enforces field mutability for the engine too: `item.vel = ptr` does not compile when `vel` is read-only. At init, `Query[D]` records each field's byte offset (`&scratch.$(f.name)` minus the scratch address) and kind. Iteration writes pointers straight into those offsets in an item buffer and returns a copy of it. Wrapper types (`Opt`, `Ref`, `Mut`) keep their pointer at offset 0, so they are written the same way. Each row costs one add and one store per pointer field.

### Other observations

- **Comptime field access bypasses mutability for method calls.** `s.$(f.name).fetch_param()` mutates a param declared outside the `mut:` section. User code is still checked (`m.vel.x = …` fails), so the D1 guarantee holds for systems, not for engine code.
- **`T.name` is module-qualified** (`ecs.Pos`), which matches Bevy's type-path names.
- **`int` is 64-bit** on the pinned V; storage uses `u32` for ids, rows and generations.
- **Each `_test.v` file compiles on its own**, so shared test components are declared per file.
