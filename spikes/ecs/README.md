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
| `filters.v` | Query terms: `With`, `Without`, `Added`, `Changed`, `Or`, `Has`, `Ref`, `Mut` (optional components are plain `?&T` fields) |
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
	hp          ?&Health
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

1. **`Res[T]` needs `get()`.** V has no deref, so `s.time.delta_secs()` cannot reach `Time`. Same for `ResMut` (`get()` / `get_mut()`), `Ref`, `Mut`, `Single`, `WorldAccess`.
2. **`ecs.WorldAccess` replaces a `&World` field.** V requires reference fields to be initialised, so `&T{}` fails for a system with a `world &World` field, even in `unsafe`. `WorldAccess` in the `mut:` section makes the system exclusive (Bevy's `&mut World`); in the default section it is read access to everything (Bevy's `&World`). An exclusive system cannot have other params.

Also from T2: attribute schemas are module-qualified in user code (`@[ecs.Bundle]`, `@[ecs.SparseSet]`).

**Optional components stay `?&T`, as in the spec.** Checkpoint B first replaced them with an `Opt[T]` wrapper, because a query seemed unable to fill a read-only `?&T` field: V cannot take an option field's address, and user code cannot assign a read-only field. T8a then showed that comptime field access (`item.$(f.name) = …`) may assign read-only fields, option fields included. At Checkpoint C (2026-11-09) Mohammed chose to switch back to `?&T`. Read it with `if h := m.hp {}`; in the `mut:` section, write with `if mut h := m.hp { h.hp -= 1 }`. A `?&T` field is 16 bytes (state and pointer). Changes 1 and 2 have no alternative.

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

**How it is stored:** each column has separate `added` and `changed` u32 arrays in noscan memory, as in Bevy, so `Changed[T]` reads 4 bytes per row and read-only iteration never touches ticks. Each system run advances the world tick; params compare against the system's previous run. `Ref`, `Mut`, `Res` and `ResMut` hold the same fields (value pointer, two tick pointers, two system ticks); query wrappers fill theirs from a `ColumnView` in `reset`.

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

## T8a: benchmarks

`v run tools/bench.vsh ecs` (`-prod`: clang `-O3 -flto`), Apple M4, 16 GB, 2026-11-09. Ports of Bevy's `benches/bevy_ecs` cases with the same data (Transform `Mat4`, Position, Rotation, Velocity; `pos += vel`). Median of 11 samples, each at least 20 ms.

| Benchmark | Entities | Median | Fastest – slowest |
|---|---|---|---|
| iter_simple/hand_loop | 10000 | 2.65 µs | 2.52 µs – 3.06 µs |
| iter_simple/cursor | 10000 | 20.79 µs | 20.53 µs – 21.87 µs |
| iter_simple/foreach | 10000 | 20.78 µs | 20.54 µs – 25.36 µs |
| iter_simple/no_detection | 10000 | 37.45 µs | 35.72 µs – 47.50 µs |
| iter_simple/contiguous | 10000 | 3.42 µs | 3.14 µs – 5.14 µs |
| iter_simple/system | 10000 | 21.41 µs | 21.01 µs – 22.88 µs |
| iter_simple/hand_loop | 1000000 | 536.37 µs | 445.75 µs – 830.03 µs |
| iter_simple/cursor | 1000000 | 2.72 ms | 2.11 ms – 3.16 ms |
| iter_simple/foreach | 1000000 | 2.46 ms | 2.20 ms – 3.18 ms |
| iter_simple/no_detection | 1000000 | 3.97 ms | 3.79 ms – 5.14 ms |
| iter_simple/contiguous | 1000000 | 1.10 ms | 755.06 µs – 1.60 ms |
| iter_simple/system | 1000000 | 2.20 ms | 2.12 ms – 2.45 ms |
| iter_frag/cursor | 520 | 991 ns | 933 ns – 1.18 µs |
| spawn_many/static | 2000 | 1.15 ms | 1.00 ms – 1.57 ms |
| add_remove/table | 10000 | 2.10 ms | 1.80 ms – 3.09 ms |
| all_added_detection | 5000 | 35.39 µs | 29.31 µs – 43.67 µs |
| all_changed_detection | 5000 | 30.72 µs | 29.42 µs – 39.99 µs |
| all_added_detection | 50000 | 282.83 µs | 275.90 µs – 432.71 µs |
| all_changed_detection | 50000 | 296.31 µs | 282.41 µs – 478.13 µs |

**Against the spec's targets (§6):**

| Measure | Target | Trigger | Result |
|---|---|---|---|
| Chunk tier vs hand loop | ≤ 1.1× | > 1.5× | **1.3× at 10k; 2.0× at 1M** (noisy: the 1M samples overlap from 1.4× to 3×). Same loop code as the hand loop; the difference is memory placement |
| Cursor / `each` vs hand loop | ≤ 1.5× | > 2× | **Missed: 7.8× at 10k, 4.6–5× at 1M.** Trigger hit |
| Per-row change marking vs no marking | ≤ 1.3× | > 2× | **Met: 1.06×** (cursor with marking 22.0 µs, without 20.8 µs) |
| Best tier vs Bevy, `spawn_many` vs Bevy | ≤ 1.5×, ≤ 2× | > 2×, > 4× | **Not measured: deferred.** At Checkpoint C (2026-11-09) Mohammed decided not to benchmark Bevy in Phase 0; the cursor decision rests on the V-only floors below |

**Why the cursor misses, and what was tried.** The hand loop is auto-vectorised (0.26 ns per row at 10k); any design that hands the user one row at a time cannot vectorise. Measured floors on this machine for 10k rows of `pos += vel`:

| Loop | Time | vs hand |
|---|---|---|
| Hand loop over two arrays (vectorised) | 2.5–2.65 µs | 1× |
| Bare V iterator: `for mut m in it` with `next() ?Item` over two arrays, nothing else | 4.7 µs | 1.8× |
| Volery cursor, in a plain function | 14.9–16.5 µs | ~6× |
| Volery cursor, as benchmarked (inside a closure) | 20.8 µs | ~8× |

Steps taken: generic slot loop with `match` per row (100 µs) → unrolled comptime field stepping (61 µs) → small inlined hot path plus out-of-line slow path, no bounds-checked marks (25 µs) → item stored by value in the iterator, typed `enter` (20.8 µs). Yielding a pointer instead of a copy did not help and lets users alias items, so it was reverted. The remaining 3× over V's own iterator floor comes from the iterator living in memory: it is passed by pointer to the per-archetype `enter`, so the item cannot stay in registers. Inlining `enter` as well bought ~10%.

**What this means:** iteration speed in V follows the tier. The chunk tier is the fast path (Bevy's contiguous iteration) and is near the hand loop; the cursor is the convenient path at about 2 ns per row; `each` costs the same as the cursor (one indirect call per row). 

**Decided at Checkpoint C (2026-11-09): the trigger is resolved by accepting the tiers.** Chunks are the documented fast path for hot loops, and the cursor and `each` are the convenient path at about 2 ns per row. No redesign in Phase 0. The planned fix is a two-level loop (outer loop over archetypes, inner loop over rows held in locals), aiming at V's own iterator floor (about 1.8×). It is tracked for Phase 1, when the ECS crate is built for real, along with moving code that does not depend on `D` out of the generics to cut compile time. The ECS ADRs (T16a) record this.

## T8b: compile cost

`v run spikes/ecs/bench/compile_cost.vsh` writes a program with 100 systems, 200 query structs (two per system, one writing) and 20 components (2,970 lines) to `.cache/compile_cost/`, then times builds after changing the source, so V's build cache cannot serve them.

| Build | Time | Binary |
|---|---|---|
| debug (`v`) | 15.8 s | 2.9 MiB |
| `-prod` | 22.2 s | 967 KiB |

- **Target ≤ 10 s missed; trigger (> 30 s) not hit.**
- **Where the time goes:** generating C takes 9.7 s; compiling the 3.5 MB of C takes 1.5 s (no optimisation) in debug. The cost is V instantiating generics.
- **What gets instantiated:** only methods a program uses, 10 per query type (`cursor`, `iter_mut`, `enter`, `next`, `next_slow`, `finish_row`, `advance_item`, `row_passes`, `init_param`, `fetch_param`), so 2,000 functions here, about 5 ms of V time each.
- **Mitigation if needed:** Bevy's own answer: keep generic code to thin shims and move everything that does not depend on `D` (`row_passes`, the archetype walk in `enter`, filter resolution) into non-generic functions.

**Bevy's numbers are deferred.** At Checkpoint C it was decided not to benchmark Bevy in Phase 0. When it is done later, the command is `(cd .ref/bevy/benches && cargo bench --bench ecs -- iter_simple)` with Rust 1.97.1 (Bevy 0.20.1's MSRV).

### How the query fills read-only fields

V checks field mutability in user code: `m.vel = ptr` does not compile when `vel` is read-only. Comptime field access skips that check, so `Query[D]` fills every field with typed assignments unrolled for `D`: `item.$(f.name) = component_ptr(…)` for `&T`, `optional_ptr(…)` for `?&T` (none when the archetype lacks the component), and `reset(view)` for wrappers (`Has`, `Ref`, `Mut`). The cursor (`enter`) and `get` share this code (`fill_item`). No byte offsets or knowledge of V's struct and option layouts are involved. Each row then costs one add per pointer field (`advance_item`).

**Read-only is shallow, for `&T` and `?&T` alike.** `m.vel.x = 1` fails to compile, but copying the pointer into a `mut` variable (`mut v := m.vel`, `if mut h := m.hp`) allows writes. That is V's pointer semantics, not something the query can prevent; the access set (and so the scheduler) follows the field's declared section.

### Other observations

- **Comptime field access bypasses mutability, for assignments and method calls.** `s.$(f.name).fetch_param()` mutates a param declared outside the `mut:` section, and `item.$(f.name) = p` assigns a read-only field. User code is still checked (`m.vel.x = …` fails), so the D1 guarantee holds for systems, not for engine code. The query relies on this to fill items (above).
- **`T.name` is module-qualified** (`ecs.Pos`), which matches Bevy's type-path names.
- **`int` is 64-bit** on the pinned V; storage uses `u32` for ids, rows and generations.
- **Each `_test.v` file compiles on its own**, so shared test components are declared per file.
