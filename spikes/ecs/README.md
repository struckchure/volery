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
| `bundle.v` | `@[ecs.Bundle]` flattening, per-type cache, archetype edges, one-move placement, missing-attribute warning |
| `commands.v` | `Commands`, `EntityCommands`, merged chains, deferred apply |
| `iter.v` | `each(fn)` with bulk change marking |
| `chunks.v` | `chunks()` / `chunks_mut()`: per-archetype array views over column memory |
| `ticks.v` | Change ticks, `is_newer` (Bevy's wrapping comparison), `Ref[T]`, `Mut[T]` |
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

**Decided 2026-11-09:** `Opt[T]` replaces `?&T` (change 1); changes 2 and 3 have no alternative.

## T5: change detection (D9)

**Result: the D9 design works as decided.** `change_test.v`:

| Rule | Test |
|---|---|
| Plain `mut:` fields mark every row `iter_mut` yields; `iter` never marks | `test_plain_mut_marks_every_yielded_row`, `test_read_only_iteration_never_marks` |
| `Mut[T]`: `get()` and `bypass()` do not mark; `get_mut()` and `set_changed()` do; `set_if_neq()` marks only when the value differs | `test_mut_marks_only_explicit_writes`, `test_set_if_neq_marks_only_when_different` |
| `Ref[T]` reports `is_added()`, `is_changed()`, `last_changed()` without filtering | `test_ref_reports_ticks_without_filtering` |
| Replacing a component marks it changed, not added | `test_insert_replace_changes_but_does_not_add` |
| `Or` across `Changed` filters is checked per row | `test_or_of_changed_filters` |
| Tick comparison survives u32 wraparound (Bevy's formula) | `test_is_newer_handles_wraparound` |
| `Res` / `ResMut` follow the same split | change-detection port |

**Port of `examples/ecs/change_detection.rs`** (`test_change_detection_example_port`): four systems as in Bevy (two component writers using `set_if_neq`, a resource writer, a detector using `Query[Ref + Changed]` and `Res.is_changed()`), with Bevy's random 10% replaced by fixed rules so the expected output is exact. Over 30 frames the detector reports exactly the rows whose value really changed since its last run, and the resource only when it changed. Frame 1 reports all 40 rows as added, as Bevy does for a system's first run.

**How it is stored:** each column has separate `added` and `changed` u32 arrays in noscan memory, as in Bevy, so `Changed[T]` reads 4 bytes per row and read-only iteration never touches ticks. Each system run advances the world tick; params compare against the system's previous run. `Ref`, `Mut`, `Res` and `ResMut` share one layout (value pointer, two tick pointers, two system ticks), checked by `test_tick_wrapper_layout`.

**Ergonomics:** V will not assign through a call result, so `m.pos.get_mut().x += 1` does not compile ("cannot pass expression as `mut`"). Bind it first: `mut p := m.pos.get_mut()` then `p.x += 1`. Plain `mut:` fields (`m.pos.x += 1`) do not have this cost, which is one more reason they are the default and `Mut[T]` is for conditional writers.

**Iteration change:** with row filters, rows can be skipped, so the cursor now computes each pointer from the row index (`base + row * size`) instead of bumping it. T8 measures whether that costs anything.

## T6: bundles and commands (D10)

**Result: the D10 design works, with one change: a duplicate component is caught at the bundle's first use, not at compile time.** `bundle_test.v`:

| Rule | Test |
|---|---|
| Flat, embedded (`Mover` inside `PlayerBundle`) and named nested bundles flatten; field defaults replace `..default()` | `test_flat_and_embedded_bundles_with_defaults`, `test_named_nested_bundle` |
| One archetype move per spawn; repeat spawns reuse the cached edge from the empty archetype | `test_one_move_per_spawn_and_cached_transition` |
| Inserting a bundle moves once; when every component is present it writes in place | `test_insert_bundle_moves_once_and_replaces_in_place` |
| `commands.spawn(a).insert(b).insert(c)` and `spawn(bundle).insert(x)` each apply as one move | `test_commands_merge_chains_into_one_move` |
| Despawn commands; entity ids are reserved when queued | `test_despawn_command_and_reserved_ids` |
| Queued components holding strings survive GC (scanned command memory, D7) | `test_queued_references_survive_gc` |
| A struct spawned without `@[ecs.Bundle]` whose fields are all components warns once (debug and test builds) | `test_unmarked_bundle_warns_once` |
| A component twice in a bundle (here `Pos` directly and inside `Mover`) is an error naming both | `test_duplicate_component_in_bundle_is_an_error` |

**Duplicate detection moved from compile time to first use.** Comparing two field types at compile time (`$if f.typ is g.typ`) is unsupported; in generic code it silently never matches (pinned in T2). The check runs once per bundle type when its part list is built and cached; `insert` returns the error, `spawn` panics (as Bevy does at bundle registration).

**V bug hit here:** inside `$for a in T.attributes`, inferring a generic from `&param` gives the pointer type, so `bundle_info(&c)` became `bundle_info[&Dup]`. Explicit type arguments (`bundle_info[T](&c)`) avoid it (pinned in T2). Before the fix this produced wrong offsets and a segfault.

**How commands store values:** each command keeps its components' bytes packed in one scanned allocation plus a part list (id, offset, size). Merging copies the parts into a new block, replacing parts for components already queued. The spike applies queues after every system; Bevy applies them at sync points (Phase 2/3).

## T7: iteration tiers

All three tiers give identical results across two archetypes (`iter_test.v`):

```v
for mut m in q.iter_mut() { m.pos.x += m.vel.x }      // cursor: the default style
q.each(fn (mut m PosVel) { m.pos.x += m.vel.x })      // closure
for ch in q.chunks_mut() {                            // per-archetype arrays
	mut pos := ch.column[Pos]()
	vel := ch.column[Vel]()
	for i in 0 .. ch.len { pos[i].x += vel[i].x }
}
```

- **Chunk shape chosen: array views keyed by component type.** `ch.column[Pos]()` returns a `[]Pos` whose data pointer is the column itself (no copy), flagged `nogrow | nofree` so appending panics and the GC never frees the column through it. Plain indexed loops over these arrays are what the C compiler vectorises. The alternative, raw `&T` columns indexed in `unsafe`, is as fast but moves `unsafe` into user code. Views do not enforce read-only access; chunks are the expert fast path, as contiguous iteration is in Bevy.
- **Marking:** `each` marks plain `mut:` fields with one fill per column after the loop; `chunks_mut` fills each chunk's ticks as it is yielded; `chunks` never marks.
- **Chunks reject `Added` / `Changed` filters** (they select single rows); Bevy's contiguous iteration has the same restriction.
- **`each` and closure captures:** captures are copies (T2), so `[mut count]` does not write back; the doc comment says to capture a reference, and `test_each_captures_are_copies_use_a_reference` shows both. The cursor has no such trap, so it stays the documented default.

### How the query fills read-only fields

V enforces field mutability for the engine too: `item.vel = ptr` does not compile when `vel` is read-only. At init, `Query[D]` records each field's byte offset (`&scratch.$(f.name)` minus the scratch address) and kind. Iteration writes pointers straight into those offsets in an item buffer and returns a copy of it. Wrapper types (`Opt`, `Ref`, `Mut`) keep their pointer at offset 0, so they are written the same way. Each row costs one add and one store per pointer field.

### Other observations

- **Comptime field access bypasses mutability for method calls.** `s.$(f.name).fetch_param()` mutates a param declared outside the `mut:` section. User code is still checked (`m.vel.x = …` fails), so the D1 guarantee holds for systems, not for engine code.
- **`T.name` is module-qualified** (`ecs.Pos`), which matches Bevy's type-path names.
- **`int` is 64-bit** on the pinned V; storage uses `u32` for ids, rows and generations.
- **Each `_test.v` file compiles on its own**, so shared test components are declared per file.
