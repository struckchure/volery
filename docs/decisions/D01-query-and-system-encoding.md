# D1: queries, system params and component options as struct fields

**Status:** accepted, Phase 0 (2026-11-09). Prototype: `spikes/ecs/`. Roadmap: [D1](../../roadmap.md#decisions).

## Bevy's mechanism

- **Queries** are type-level tuples: `Query<(&mut Position, &Velocity, Option<&Health>), (With<Player>, Changed<Velocity>)>`. The traits `WorldQuery`, `QueryData` and `QueryFilter` are implemented for every term type and, by `all_tuples!`, for tuples of up to 16 terms. `&mut T` versus `&T` decides write access; `ReadOnly` associated types prove read-only iteration (`docs/bevy/01-ecs-data-model.md` §2.10).
- **Systems** are functions whose arguments implement `SystemParam`. `FunctionSystem` builds each param's state at init, records its access, and fetches it before each run. `Local<T>` holds per-system state; `#[derive(SystemParam)]` groups params; `&mut World` makes a system exclusive (`docs/bevy/02-ecs-systems-scheduling.md` §2.1).
- **Component options** come from `#[derive(Component)]` with `#[component(storage = "SparseSet", immutable, on_add = …)]`.
- **Conflicts** inside one system (two queries writing the same component without disjoint filters) panic with B0001 at init.

## Why Bevy built it that way

Rust has no field reflection and no variadic generics, so a heterogeneous list of terms has to be a tuple with trait impls generated per arity. Lifetimes on `Fetch<'w>` and `Item<'w>` make aliasing safe at compile time, and `&mut` is the only way Rust can express "this system writes". Derive macros are Rust's only way to attach per-type data.

## V design

One struct per query. Data and filter fields live together; the field's section says whether it is written:

```v
struct Moving {
	id          ecs.Entity
	vel         &Velocity             // read
	hp          ?&Health              // optional: none when the entity lacks it
	with_player ecs.With[Player]      // filter: zero-size marker
	moved       ecs.Changed[Velocity]
mut:
	pos &Position                     // write
}

struct Movement {
mut:
	q     ecs.Query[Moving]
	time  ecs.Res[Time]
	count int                         // not a param: local state
}

fn (mut s Movement) run() ! {
	for mut m in s.q.iter_mut() {
		m.pos.x += m.vel.x * s.time.get().delta_secs()
	}
	s.count++
}
```

- `$for f in D.fields` classifies each field once at init: `Entity`; `?&T` (`f.is_option`); a term type, recognised through the `QueryTerm` interface (`With`, `Without`, `Added`, `Changed`, `Or`, `Has`, `Ref`, `Mut`), whose only method is the never-called marker `query_term()` (2026-12-02: real interface methods made the pinned compiler scan every used function per generic specialization; `term`, `reset` and `advance_by` are called on the concrete type); otherwise `&T`. `f.is_mut` gives write access. The component type comes from inference on the field value (`fn component_ref[T](_ &T)`), because `f[f.typ]()` does not compile.
- Iteration fills the item with typed comptime assignments (`item.$(f.name) = …`), unrolled for `D`. Comptime field access may assign read-only fields, which is what lets the engine fill them while user code cannot.
- A system is a struct whose fields implement `SystemParam`: the marker `system_param()` plus `init_param` and `fetch_param`, which are called on the concrete type. A type without the marker is not a param, even with both methods: it is taken as a param group or local state. A field that is not a param is local state; a struct of params is a param group; `@[optional]` marks an optional param; `ecs.WorldAccess` in `mut:` makes the system exclusive, and in the default section gives read access to everything.
- Access sets (`reads`, `writes`, `with`, `without`) are built at init from the same declarations. Conflicts are rejected at init, naming both fields (Bevy's B0001 rule).
- Component options are attribute schemas (`@[ecs.SparseSet]`, `@[ecs.Immutable]`) read with `$for a in T.attributes`; hooks are methods found through `T.methods`.

## Spike evidence

| Claim | Evidence |
|---|---|
| The spec §3.6 example compiles and runs; local state persists between frames | `system_test.v` `test_spec_example_runs_and_keeps_local_state` |
| Writing a read-only field is a compile error ("field `vel` of struct `Moving` is immutable") | `system_test.v` `test_writing_read_only_query_field_does_not_compile`, fixture `testdata/readonly_system.v` |
| Conflicting queries are rejected; `Without` makes them disjoint | `test_conflicting_queries_rejected_disjoint_allowed` |
| Param groups, field defaults, `@[optional]`, `Single` skipping, exclusive and read-all world access | `test_param_group_and_field_defaults`, `test_optional_and_missing_resources`, `test_single_skips_when_not_exactly_one`, `test_world_access_*`, `test_exclusive_system_with_other_params_is_rejected` |
| Data, filters, `Entity`, `?&T`, `Has`, `Or`, `get`, `single`, archetypes created later | `query_test.v` (all tests), including `test_mutable_optional_field_writes_and_marks` and `test_get_fills_optional_fields` |
| Comptime facts relied on: `f.is_mut`, `f.is_option`, interface matching on generic structs, inference from field values, comptime assignment to read-only `?&T` | `spikes/v_capabilities/comptime_test.v` |
| Performance: three iteration tiers; chunks 1.3× a hand loop at 10k, cursor 7.8× | `spikes/ecs/README.md` § T8a |

## Changes found in Phase 0

1. **`Res[T]` and other wrappers need `get()`.** V has no deref, so `s.time.delta_secs()` cannot reach `Time`: write `s.time.get().delta_secs()`. Same for `ResMut` (`get_mut()`), `Ref`, `Mut`, `Single`.
2. **`ecs.WorldAccess` replaces a `&World` field.** V requires reference fields to be initialised, so a system struct with `world &World` cannot be built generically.
3. **`?&T` stays.** An `Opt[T]` wrapper was used for a while, because an option field's address cannot be taken; comptime assignment turned out to fill read-only option fields directly, so the spec's `?&T` was restored at Checkpoint C. A `?&T` field is 16 bytes.
4. **Read-only is shallow.** `m.vel.x = 1` fails, but `mut v := m.vel` (or `if mut h := m.hp`) copies the pointer into a writable variable. This is V's pointer semantics for `&T` and `?&T` alike; the scheduler follows the declared section.
5. **Iteration tiers, accepted at Checkpoint C.** The cursor (`for mut m in q.iter_mut()`) is the default and costs about 2 ns per row; `q.chunks_mut()` gives per-archetype arrays near hand-loop speed for hot loops. The cursor missed its 1.5× target (7.8× at 10k): a per-row cursor cannot be vectorised, and the iterator lives in memory between archetypes. Phase 2 tries a two-level loop (archetypes, then rows in locals), aiming at V's own iterator floor of about 1.8×.
6. **Compile cost.** A 100-system, 200-query program builds in 15.8 s debug (target 10 s, trigger 30 s), almost all of it V instantiating about 2,000 generic functions. Phase 2 follows Bevy's answer: thin generic shims over non-generic code (`register.rs:172, :215`).
