# D13: type registration without derives or `inventory`

**Status:** accepted, Phase 0 (2026-11-09). Prototype: `spikes/ecs/registry.v`. Roadmap: [D13](../../roadmap.md#decisions).

## Bevy's mechanism

- **Components** register lazily: `world.register_component::<T>()` is called from `init_state` of every query term, from bundle registration and from spawn. Ids are dense (`ComponentId(usize)`), looked up through a `TypeId` hash map. The descriptor (name, storage type, layout, drop function, mutability, hooks) comes from the `Component` impl that `#[derive(Component)]` generates (`docs/bevy/01-ecs-data-model.md` §2.4).
- **Reflection** registers types in the `TypeRegistry` through `app.register_type::<T>()` and, with the `reflect_auto_register` feature, automatically: an `inventory`-style collector gathers every `#[derive(Reflect)]` type before `main` and pre-fills `AppTypeRegistry` (`docs/bevy/03-app-runtime.md`). Bevy ECS itself has no such step for components.
- The generic entry points are thin shims over type-erased code "to cut down on monomorphized code" (`component/register.rs:163-230`).

## Why Bevy built it that way

`TypeId` is Rust's only runtime type identity, and derives are its only way to attach per-type data. Data-driven paths (scenes, BRP, reflection) name types at runtime that the program may never have touched in code, so Bevy needs a registry filled before they run, hence `inventory` and life before `main`.

## V design

- A type registers when a generic entry point first sees it: `spawn`, `insert`, `Query` init, param init, `insert_resource`, and later `init_asset` and `add_message`. `typeof[T]().idx` (an int, stable but sparse) maps to a dense per-world `ComponentId`. Ids are cached in query states and bundle infos, so hot paths never hash.
- The descriptor comes from comptime: name (`T.name`), size, column kind (`isreftype`: scanned memory for types holding references, D7), `@[ecs.SparseSet]` and `@[ecs.Immutable]` attribute schemas, and hooks found among `T.methods` (`on_add`).
- Types that only appear in data (scene files, BRP requests, settings) are registered explicitly with `app.register[T]()`, which is idempotent. No codegen step. Debug builds will warn when data names an unregistered type (Phase 4).
- Unsupported types can be compile errors in the generic entry point (`$compile_error` works inside generic branches). The spike does not reject any type yet; Phase 2 decides which (for example, writing an `@[ecs.Immutable]` component through a `mut:` field).

## Spike evidence

| Claim | Evidence |
|---|---|
| Ids are dense and stable; `register[T]()` is idempotent | `storage_test.v` `test_component_ids_are_dense_and_stable` |
| The descriptor (name, size, scanned column, sparse and immutable flags) comes from comptime | `test_descriptor_from_comptime` |
| `on_add` is found through `T.methods` and called on insert | `test_on_add_hook_found_and_called` |
| `spawn`, `insert`, `Query` init, param init and `insert_resource` register on first use | Gate G4, `spikes/ecs/README.md` § Checkpoint B |
| Reference-holding components live in scanned memory and survive GC | `test_reference_components_survive_gc` |
| `typeof[T]().idx` is an int but not dense; `$compile_error` works in generic branches; attribute schemas need `@[attribute]` under `-W` | `spikes/v_capabilities/comptime_test.v` `test_typeof_idx`, `compile_test.v` `test_compile_error_in_generic_branch`, `test_undeclared_attribute_rejected_under_w` |

## Consequences

- **`T.name` is module-qualified** (`ecs.Pos`). Reflection still needs Bevy's Rust type paths for scene and BRP compatibility, declared with `@[TypePath: '...']` (Phase 4).
- **A type used only in data must be registered by hand.** Forgetting it fails at load time, not compile time; the debug warning is the mitigation.
- **Registration cost is generic code.** Following Bevy, Phase 2 keeps the generic part to a thin shim over non-generic registration, which also helps the compile-time result in D1.
