# D9: change detection without `DerefMut`

**Status:** accepted, Phase 0 (2026-11-09). Prototype: `spikes/ecs/ticks.v`, `query.v`, `iter.v`. Roadmap: [D9](../../roadmap.md#decisions).

## Bevy's mechanism

- Each component instance has an `added` and a `changed` tick in arrays parallel to the column. The world tick (`u32`) advances once per system run; each system keeps `last_run`. `is_newer_than` uses wrapping subtraction, so it survives `u32` wraparound, and a periodic scan clamps very old ticks (`docs/bevy/01-ecs-data-model.md` §2.9).
- A `&mut T` query term yields `Mut<T>`. Reading through it never marks; **`DerefMut` marks** the row changed. `set_if_neq` marks only when the value differs; `bypass_change_detection` writes without marking. `Ref<T>` reads the ticks without filtering.
- `Added<T>` and `Changed<T>` filter rows by tick; read-only `&T` never touches ticks. Contiguous iteration's `ContiguousMut` marks every row of the slice.

## Why Bevy built it that way

Marking on `DerefMut` makes change detection exact and invisible: a system that only reads through `&mut` does not mark. Rust can do this because dereferencing is an overloadable operation.

## V design

V has no deref overloading, so marking cannot hook into writes. The design combines two forms:

- **Plain `mut:` fields** (`pos &Position` in the `mut:` section) mark every row `iter_mut` yields. This suits systems that write every row they visit (movement, physics) and costs one store per row.
- **`ecs.Mut[T]`** marks only on `get_mut()`, `set_changed()` and `set_if_neq()` when the value differs; `get()` and `bypass()` do not mark. This is for systems that write conditionally.
- `ecs.Ref[T]` reads ticks (`is_added()`, `is_changed()`, `last_changed()`); `Res[T]` and `ResMut[T]` follow the same split.
- Ticks are stored as in Bevy: separate `added` and `changed` `u32` arrays per column in noscan memory, Bevy's wrapping `is_newer` comparison, and a tick increment per system run. `iter()` never marks. `each` marks with one fill per column after the loop; `chunks_mut` fills each chunk's ticks as it is yielded.

Coarse marking alone (mark every row of every writable query) was rejected: it breaks `examples/ecs/change_detection.rs`.

## Spike evidence

| Claim | Evidence |
|---|---|
| Plain `mut:` fields mark every yielded row; `iter` never marks | `change_test.v` `test_plain_mut_marks_every_yielded_row`, `test_read_only_iteration_never_marks` |
| `Mut[T]` marks only on explicit writes; `set_if_neq` only when different | `test_mut_marks_only_explicit_writes`, `test_set_if_neq_marks_only_when_different` |
| `Ref[T]` reports ticks without filtering; replacing a component marks changed, not added | `test_ref_reports_ticks_without_filtering`, `test_insert_replace_changes_but_does_not_add` |
| `Or` across `Changed` filters is checked per row; wraparound is handled | `test_or_of_changed_filters`, `test_is_newer_handles_wraparound` |
| **Port of `examples/ecs/change_detection.rs`:** over 30 frames the detector reports exactly the rows that really changed since its last run, and the resource only when it changed | `test_change_detection_example_port` |
| `each` and `chunks_mut` mark every row | `iter_test.v` `test_each_and_chunks_mut_mark_every_row` |
| **Per-row marking costs 1.06×** against no marking (target 1.3×) | `spikes/ecs/README.md` § T8a (cursor 22.0 µs with marking, 20.8 µs without, 10k rows) |

## Consequences

- **Choosing between the two forms is the user's job.** A system that writes rows conditionally through a plain `mut:` field marks rows it did not change. Docs and examples default to plain fields and show `Mut[T]` for conditional writers.
- **`m.pos.get_mut().x += 1` does not compile.** V will not assign through a call result; bind first: `mut p := m.pos.get_mut()`.
- **Not yet built:** the periodic tick-clamping scan, summary ticks (Bevy 0.20, opt-in) and `changed_by` locations (`-d volery_track_location`) belong to Phases 2 and 3.
