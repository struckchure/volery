# Bevy 0.20.1 — reflection, assets, images, world serialisation, remote, settings

> Research note for Volery Phase 4 (and the Phase 13 tooling parts). Source: read-only checkout of Bevy v0.20.1 (`a0577b5 Release 0.20.1`) at `.ref/bevy`. All paths are relative to `.ref/bevy/`. `_release-content/` notes cited here match the 0.20.1 source (e.g. `AssetId::invalid` is `#[deprecated]` in `crates/bevy_asset/src/id.rs:53`), so they describe 0.20 itself, not later work.
> V claims marked **(verified)** were compiled with V 0.5.2 c300164 in `/tmp/volery-vcheck-data/`. Claims marked **(unverified)** were not tested.

## 0. Summary of findings

1. **`bevy_scene` in 0.20 is all BSN.** The pre-BSN `DynamicScene`/`SceneRoot` model was renamed and moved to `bevy_world_serialization` as `DynamicWorld`, `WorldAsset`, `DynamicWorldRoot`, `WorldAssetRoot`, `WorldInstanceSpawner` and `WorldInstanceReady`. That crate is what Volery ports. Skip `bevy_scene` completely (§5).
2. **Wire compatibility depends on Rust type paths.** Scene RON, BRP JSON, `.meta` loader names and `UntypedHandle` all use strings like `"bevy_transform::components::transform::Transform"`. A V type needs a `@[TypePath: '...']` override, and V can read that attribute at compile time **(verified)**.
3. **Most `TypeData` is a table of function pointers.** Examples: `ReflectComponentFns` has 12 `fn` fields (`crates/bevy_ecs/src/reflect/component.rs:104-137`), and `ReflectDefault` is `{ default: fn() }`. V can create the same tables by taking generic functions such as `make_default[T]` as `fn` values **(verified)**. No traits or downcasting are needed.
4. **Bevy only frees assets after a handle-drop event goes through a channel and the next `PreUpdate`.** The render world frees GPU data only on `AssetEvent::Unused` (`crates/bevy_render/src/render_asset.rs:331-339`). So a mark-and-sweep run at the same point in the frame gives the same observable timing (D11).
5. **Bevy already ships a codegen fallback for registration.** `auto_register_static` writes registration function names into `target/bevy_reflect_type_registrations/<crate>` (`crates/bevy_reflect/derive/src/impls/common.rs:187-230`). This is a direct precedent for the `build.vsh` fallback in D13.
6. Several spec statements are out of date for 0.20: weak handles no longer exist, BRP method names changed, settings save explicitly rather than on change, and the example `scene/scene` does not exist (§10).

---

## 1. bevy_reflect

### 1.1 Purpose and public surface
Runtime type information and type-erased access for scenes, BRP, settings, inspectors and animation.
- Traits: `PartialReflect` (`crates/bevy_reflect/src/reflect.rs:106`: `apply`/`try_apply`, `reflect_ref`/`reflect_mut`/`reflect_owned`, `to_dynamic`, `reflect_clone`, `reflect_hash`, `reflect_partial_eq`, `is_dynamic`). `Reflect` (`reflect.rs:429`: `as_any`, `set`). `FromReflect`, `Typed`, `TypePath`, `GetTypeRegistration`.
- Kind traits: `Struct`, `TupleStruct`, `Tuple`, `List`, `Array`, `Map`, `Set`, `Enum`, `Opaque`, and `Function` behind a feature (`crates/bevy_reflect/src/kind.rs:20-44`). Each has a `ReflectRef`/`ReflectMut`/`ReflectOwned` enum (`kind.rs:183`, `kind.rs:315`).
- `TypeInfo` enum: Struct, TupleStruct, Tuple, List, Array, Map, Set, Enum, Opaque (`crates/bevy_reflect/src/info/type_info.rs:34`). `StructInfo` stores `fields`, `field_names`, a `field_indices` map, `custom_attributes` and optional docs (`crates/bevy_reflect/src/structs.rs:108-117`).
- Dynamic types: `DynamicStruct` (`structs.rs:306`: a `Vec<Box<dyn PartialReflect>>` plus a name→index map), and `DynamicTupleStruct`, `DynamicList`, `DynamicMap`, `DynamicEnum`, `DynamicSet`, `DynamicArray`, `DynamicTuple`.
- Registry: `TypeRegistry` (`crates/bevy_reflect/src/type_registry.rs:32`) is four maps: `registrations: TypeIdHashMap<TypeRegistration>`, `short_path_to_id`, `type_path_to_id` and `ambiguous_names`. `TypeRegistryArc` is an `Arc<RwLock<_>>` (`:43`). `TypeRegistration` = `TypeIdHashMap<Box<dyn TypeData>>` plus `&'static TypeInfo` (`:631`).
- Built-in type data: `ReflectSerialize`/`ReflectDeserialize` (`type_registry.rs:841`, `:884`), `ReflectFromPtr` (`:945`), `ReflectDefault` (`crates/bevy_reflect/src/std_traits.rs:12`), `ReflectFromReflect` (`crates/bevy_reflect/src/from_reflect.rs:106`), `SerializationData` for skipped fields (`crates/bevy_reflect/src/serde/type_data.rs:7`), and `CustomAttributes` (`crates/bevy_reflect/src/attributes.rs:41`).
- Path access: `GetPath`, `ReflectPath`, `ParsedPath` (`crates/bevy_reflect/src/path/mod.rs:372`). `Access` is `.field`, `#field_index`, `.tuple_index` or `[list_index]` (`path/access.rs:18-37`).
- Serde: `ReflectSerializer`/`TypedReflectSerializer`, `ReflectDeserializer`/`TypedReflectDeserializer`, and processor hooks (`ReflectSerializerProcessor`, `ReflectDeserializerProcessor`) that let callers intercept values such as handles.
- Function reflection (`crates/bevy_reflect/src/func/`): `DynamicFunction` (`func/dynamic_function.rs:67`), `FunctionRegistry` (`func/registry.rs:21`), `IntoFunction` and `ArgList`.

### 1.2 Internals
- **Registration** (`type_registry.rs:202-209`): `register::<T>()` inserts `T::get_type_registration()` only if it is not already present. It then calls `T::register_type_dependencies(self)`, which the derive emits for every field type. This recursive closure over the field graph is the mechanism to copy. `TypeRegistry::new()` pre-registers `()`, `bool`, `char`, every integer type, `f32`, `f64` and `String` (`:104-125`).
- **Auto-registration** (`crates/bevy_reflect/src/lib.rs:764-861`) has two backends:
  - `inventory` (default): a constructor runs before `main`. On wasm it must call `__wasm_call_ctors` (`lib.rs:799-818`).
  - `auto_register_static`: a global `Mutex<Vec<fn(&mut TypeRegistry)>>` (`lib.rs:831-850`) filled from a generated list. The derive writes `_bevy_reflect_register_<uuid>` names to a file at compile time, but only when `BEVY_REFLECT_AUTO_REGISTER_STATIC` is set (`derive/src/impls/common.rs:187-230`).
  - Neither backend handles generic types: "their desired monomorphized representations must be registered manually" (`lib.rs:528-529`). `App::default()` inserts `AppTypeRegistry::new_with_derived_types()` when `reflect_auto_register` is on (`crates/bevy_app/src/app.rs:113-120`).
- **Short-path ambiguity:** `short_path_to_id` drops a name and records it in `ambiguous_names` when two types share it. The deserializer tries the full path first and falls back to the short path (`serde/de/registrations.rs:44-48`).
- **Serialisation dispatch** in `TypedReflectSerializer::serialize` (`serde/ser/serializer.rs:221-320`) goes in this order:
  1. the processor;
  2. `try_custom_serialize`, which uses the type's `ReflectSerialize` (its serde impl) or `ReflectSerializeWithRegistry`;
  3. structural serialisation by `ReflectRef` kind.

  An `Opaque` value without `ReflectSerialize` is an error. `Option` is special-cased to serde `none`/`some` (`ser/enums.rs:57-99`). `ReflectSerializer` wraps the value in a one-entry map `{ "type::path": value }` (`serializer.rs:104-121`).
- **Struct deserialisation** (`serde/de/struct_utils.rs:91-136`) builds a `DynamicStruct`:
  - an unknown field is an error ("unknown field `x`, expected one of …");
  - a missing field is allowed and gives a partial value;
  - skipped fields are filled from `SerializationData` defaults.

  Concrete values come from `FromReflect`. If that fails, `from_reflect_with_fallback` falls back to `ReflectDefault` + `apply`, then `ReflectFromWorld` + `apply`, and otherwise panics (`crates/bevy_ecs/src/reflect/mod.rs:108-160`). As a result, scene files may omit fields of types that have `Default`.

### 1.3 Hot paths and how Bevy makes them fast
- Lookup by `TypeId` uses `TypeIdHashMap`, a no-op hasher over the 128-bit id. Lookup by path string uses `HashMap<&'static str, TypeId>`.
- Reflected path access re-parses the string each call. Bevy recommends `ParsedPath` to cache the parsed accesses (`path/mod.rs:108`).
- `from_reflect_with_fallback` puts its type-erased core in an `#[inline(never)] fn type_erased` (`ecs/reflect/mod.rs:113`). This limits monomorphisation bloat: the generic shell is tiny and the body exists once.
- Field lists use a `Box<[NamedField]>` plus a name→index `HashMap` (`structs.rs:111-113`), so name lookup is O(1) and index lookup is direct.
- `ReflectFromPtr` (`type_registry.rs:945-1095`) turns a raw component pointer into `&dyn Reflect` without copying. BRP and inspectors use it.

### 1.4 Rust-shaped mechanisms → V replacement
| Bevy mechanism | Why Bevy has it | V replacement |
|---|---|---|
| `#[derive(Reflect)]`, `impl_reflect!`, `impl_reflect_opaque!` | No runtime reflection; Rust can only generate code with macros | `$for f in T.fields` inside generic `register[T]()` generates a `TypeInfo` (name, offset, field type id) **(verified: `field.name/typ/is_mut/is_option/is_array/is_map/attrs` and offsets via `&tmp.$(f.name)`)** |
| `dyn PartialReflect` vtables over every value | Trait objects are Rust's only erased dispatch | A reflected value is `(voidptr, &TypeRegistration)`. Access reads fields through an offset table, so values need no vtable and no boxing. Dynamic values are a V sum type (`DynStruct | DynList | DynMap | DynEnum | DynTuple | DynOpaque` plus primitives) |
| `TypeData` as `Box<dyn TypeData>` keyed by `TypeId`, plus `#[reflect_trait]` | Downcasting trait objects | A struct of `fn` pointers made from generic instantiations (`default: make_default[T]`) **(verified)**, stored in a map keyed by `typeof[D]().idx`. Interface "casting" is a generic thunk `fn [T](p voidptr) Iface { return Iface(unsafe { &T(p) }) }` (unverified) |
| `TypeId`, `Any`, `downcast_ref` | Rust erases types | `typeof[T]().idx` (int) **(verified)**; checked casts compare idx |
| `inventory` / `auto_register_static` | No code runs before `main` | First-use registration in generic entry points, plus `app.register[T]()`, plus an opt-in `build.vsh` that emits `register_all()` (D13) |
| `register_type_dependencies` | The derive needs a hook to recurse | Comptime recursion: `register[T]` calls `register[FieldType]` for each field (unverified; `$for` with a nested generic call on the field type needs a test) |
| `#[reflect(ignore)]`, `skip_serializing`, `default = "fn"` | Derive attributes | Field attributes such as `@[ReflectIgnore]`, `@[SkipSerializing]`, plus V field defaults. **V 0.5.2 warns "Unvalidated attributes are deprecated" unless each attribute is declared with `@[attribute] struct Name {...}` (verified).** Attribute arguments must be strings, integers, bools or enums |
| `CustomAttributes` (arbitrary typed values) | Rust expressions in attributes | Only typed attribute schemas (string/int/bool/enum). Ranges become two ints. Closures are impossible |
| serde + `erased_serde` + `ReflectSerialize` | serde trait plumbing | Comptime `encode_ron[T]`/`decode_ron[T]`/`encode_json[T]` registered as fn pointers. A type overrides them with `to_ron`/`from_ron` methods, found with `$for m in T.methods` + `$if m.name == '...'` **(verified)** |
| `FromReflect` + `Default` + `FromWorld` fallback chain | No universal default construction | Every V struct has `T{}` with field defaults, so `ReflectDefault` is universal **(verified for structs; non-structs need `$if T is $struct`, verified)**. Keep `FromWorld` as optional type data |
| `Send + Sync` bounds, `Arc<RwLock<TypeRegistry>>` | Thread-safety traits | One `shared TypeRegistry` or a registry frozen after startup. A read-mostly registry needs no lock once frozen |
| `IntoFunction` for every arity (macro) | Variadic generics | Defer. If needed, `$for m in T.methods` exposes `m.args` **(verified count)**; free functions need hand-written thunks |

### 1.5 V-way optimisations
- **Offset-based field access.** Compute field offsets once at registration **(verified)** and store `(name, offset, type_idx, attrs)` in a flat array. `get_field(ptr, i)` is then `ptr + offset[i]`. This beats Bevy's virtual `field_at` call per access.
- **Typed fast paths in serde.** For known types, decode straight into the destination memory with a comptime-specialised decoder. Skip the `DynamicStruct` → `FromReflect` round trip (Bevy allocates one `Box` per field). Keep the dynamic tier only for unknown types, BRP `mutate` and partial patches.
- **Freeze the registry after `Startup`.** Store it as a sorted `[]TypeRegistration` indexed by a dense id. Map `typeof idx → dense id` with one hash lookup, cached in a per-generic static (`@[unsafe] fn` + `mut static` gives one counter per instantiation, **verified**).
- **Avoid code bloat.** Write erased cores once, without generics, and keep the generic shell as one line, as `#[inline(never)] type_erased` does in Bevy.

### 1.6 Parity-critical behaviour
- Type paths are wire format. Rust generic syntax applies to generic types, e.g. `core::option::Option<alloc::string::String>` (`type_registry.rs:622`) and `bevy_asset::handle::Handle<bevy_image::image::Image>`. Volery needs `@[TypePath: 'bevy_transform::components::transform::Transform']` **(attribute readable via `T.attributes`, verified)**, and generic paths composed from parameter paths.
- Reflect RON/JSON shapes (serde data model):
  - structs: `(a: 1, b: 2)` / `{"a":1}`;
  - tuple structs: `(1)`; newtype structs: `(x)`;
  - unit structs: `()` / JSON `null` (`crates/bevy_remote/src/lib.rs:284`);
  - enums: externally tagged (`Variant(x)`, `Variant(a: 1)`, `Variant`);
  - `Option`: bare `None`/`Some(x)` in RON and `null`/value in JSON;
  - types with `ReflectSerialize` use their serde impl. glam `Vec3`/`Quat` become tuples `(0.0, 0.0, 0.0)` in RON (`assets/serialized_worlds/load_scene_example.scn.ron`) and arrays `[x, y, z]` in JSON (`crates/bevy_remote/src/lib.rs:269-282`).
- **Stale doc:** `crates/bevy_remote/src/lib.rs:56-60` shows `{"x":..}` objects. That example is out of date; follow the array form.
- Unknown field → error. Missing field → allowed (default fallback). Duplicate type key in a scene map → error ("duplicate reflect type", `crates/bevy_world_serialization/src/serde.rs:525-531`).
- Tests worth porting:
  - `crates/bevy_reflect/src/serde/mod.rs` (`test_serialization_struct` with ignore/skip/default);
  - `crates/bevy_reflect/src/lib.rs:4137+` (`auto_register_reflect`, `should_ignore_auto_reflect_registration`);
  - path parse tests in `path/mod.rs`.

---

## 2. bevy_ecs/src/reflect

### 2.1 Purpose and surface
This module bridges reflection and the ECS: `AppTypeRegistry` (`crates/bevy_ecs/src/reflect/mod.rs:36`), `ReflectComponent` (`component.rs`), `ReflectResource` (`resource.rs:31`), `ReflectBundle`, `ReflectMapEntities` (`map_entities.rs:14`), `ReflectFromWorld`, `ReflectEvent`, `ReflectMessage`, `ReflectCommandExt` (`entity_commands.rs`) and `from_reflect_with_fallback` (`mod.rs:108`).

### 2.2 Internals
- `ReflectComponentFns` (`component.rs:104-137`) holds these function pointers:
  - `insert`, `apply`, `apply_or_insert_mapped(entity, value, registry, mapper, relationship_hook_mode)`;
  - `remove`, `take`, `contains`;
  - `reflect`, `reflect_mut`, `reflect_unchecked_mut`;
  - `map_entities`, `copy(src_world, dst_world, src, dst, registry)`;
  - `register_component(&mut World) -> ComponentId`.
- `register_component` lets scenes register a component that was never touched in code (`crates/bevy_world_serialization/src/dynamic_world.rs:147`).
- **0.20 change:** `ReflectResource` is a unit marker whose `insert_dependencies` registers `ReflectComponent` (`resource.rs:31-41`), because resources are singleton entities. Scene code inserts resources through `ReflectComponent` on the resource entity (`dynamic_world.rs:183-206`).

### 2.3 Rust-shaped → V
| Bevy | Why | V |
|---|---|---|
| `ReflectComponent(ReflectComponentFns)` built by `CreateTypeData<T>` impl | Trait impl per type | `component_fns[T]() ComponentFns` is generic; each field is `insert_impl[T]` etc. taken as a fn value **(pattern verified with `make_default[T]`)** |
| `#[reflect(Component)]` opt-in | Derive attribute | Automatic: when the ECS first registers `T` as a component, it also inserts `ComponentFns` (D13 first use) |
| `Mut<dyn Reflect>` from `reflect_mut` | `DerefMut` change detection | Return a pointer and mark the change tick explicitly (D9) |
| `MapEntities` trait + `ReflectMapEntities` | Trait | A comptime visitor over `Entity` fields (the same visitor pattern as handles, §3.7, **verified for direct, array and nested-struct fields**), plus an optional `map_entities` method found with `$for m in T.methods` **(verified)** |

### 2.4 Parity
- `from_reflect_with_fallback` panics with the exact message at `ecs/reflect/mod.rs:140-144` when there is no FromReflect, Default or FromWorld.
- Components with `ComponentCloneBehavior::Ignore` are skipped when writing a scene (`dynamic_world.rs:145-157`).

---

## 3. bevy_asset

### 3.1 Purpose and public surface
- `AssetServer`: `load`, `load_builder().with_settings().load_untyped()`, `load_folder`, `reload`, `add`, `add_async`, `get_load_state(s)`, `is_loaded_with_dependencies`, `wait_for_asset*`, `get_handle`, `get_path` (`crates/bevy_asset/src/server/mod.rs:364-1790`).
- `Assets<A>`: `add`, `insert`, `get`, `get_mut` (an `AssetMut` guard), `get_mut_untracked`, `remove`, `remove_untracked`, `get_strong_handle`, `iter`, `iter_mut`, `ids` (`assets.rs:288-625`).
- Handles:
  - `Handle<A> = Strong(Arc<StrongHandle>) | Uuid(Uuid, PhantomData)` (`handle.rs:115`). **There is no `Weak` variant**; non-owning references are `AssetId`.
  - `UntypedHandle` (`handle.rs:456`).
  - `uuid_handle!` (`handle.rs:677`).
  - `Handle::default()` is `Uuid(DEFAULT_UUID)` (`handle.rs:211`, `id.rs:49`).
- IDs: `AssetId<A> = Index { index: AssetIndex, marker } | Uuid { uuid }` (`id.rs:23-43`). `AssetIndex { generation: u32, index: u32 }`, with `to_bits = gen<<32 | index` (`assets.rs:23-35`). `UntypedAssetId` is at `id.rs:177`.
- Events: `AssetEvent<A> = Added | Modified | Removed | Unused | LoadedWithDependencies` (`event.rs:50-61`), plus `AssetLoadFailedEvent<A>` and `UntypedAssetLoadFailedEvent`.
- Load states: `LoadState = NotLoaded | Loading | Loaded | Failed(Arc<AssetLoadError>)`, and the same shape for `DependencyLoadState` and `RecursiveDependencyLoadState` (`server/mod.rs:2114-2198`).
- Loading API:
  - `AssetLoader` trait: associated `Asset`, `Settings`, `Error`; async `load(reader, settings, load_context)`; `extensions()` (`loader.rs:32-52`).
  - `LoadContext` (`loader.rs:377`): `add_labeled_asset`, `labeled_asset_scope`, `load` (deferred), `loader().immediate().load_value()` (nested), `read_asset_bytes`, `finish`.
  - `AssetSaver` (`saver.rs:35-56`) and `save_using_saver` (`saver.rs:533`).
  - `AssetTransformer`, `Process`, `LoadTransformAndSave`, `AssetProcessor` (`processor/mod.rs`).
- Paths: `AssetPath { source, path, label }` parsed from `source://path/file.ext#Label` (`path.rs:57-61`, parser `:158-182`). Semantics of `resolve` and `resolve_embed` are at `path.rs:355-412`.
- I/O:
  - `AssetReader`/`AssetWriter` traits (async, `io/mod.rs:217-409`);
  - `AssetSourceEvent` with 13 variants (`io/mod.rs:566-597`);
  - sources: file, embedded (`embedded_asset!`, `load_embedded_asset!`), memory, http/https via `WebAssetPlugin` (`io/web.rs`), Android, wasm, plus processor-gated readers.
- `AssetPlugin` fields (`lib.rs:237-261`): `file_path` (default `assets`), `processed_file_path` (default `imported_assets/Default`, `lib.rs:346-348`), `watch_for_changes_override`, `use_asset_processor_override`, `mode` (Unprocessed/Processed), `meta_check` (default `Always`, `lib.rs:321-329`), `unapproved_path_mode` (default `Forbid`, `lib.rs:277-286`).

### 3.2 Internals: handle lifetime and the drop channel
- One `AssetHandleProvider` per asset type holds an `Arc<AssetIndexAllocator>` and a crossbeam `drop_sender`/`drop_receiver` pair (`handle.rs:22-70`).
- `StrongHandle { index, type_id, asset_server_managed, path: Option<AssetPath>, drop_sender }` (`handle.rs:81-87`). Its `Drop` sends a `DropEvent { index, asset_server_managed }` (`handle.rs:89-96`). Cloning a handle is an `Arc` clone, so Rust's refcount is the asset refcount.
- `AssetIndexAllocator` (`assets.rs:46-90`) works as follows:
  - an atomic `next_index` serves fresh indices;
  - recycled indices come back through a channel, and `reserve` bumps their `generation`;
  - reservation is lock-free from any thread.
- `Assets::track_assets` runs in `PreUpdate`, in `AssetTrackingSystems`, after `handle_internal_asset_events` (`lib.rs:420-431`, `:684-687`). It takes the server `infos` write lock for the whole drain, "transactional" relative to `load` calls (`assets.rs:570-590`). For each drop event:
  1. If the asset is server-managed, `process_handle_drop` runs first (`server/info.rs:432-443`, `:758-800`). It honours `handle_drops_to_skip`: if `load` re-created a strong handle from the `Weak` in `AssetInfo` after the last drop was sent, the stale drop is skipped (`info.rs:286-306`).
  2. It removes the pending load task, which **cancels the in-flight load** (`info.rs:778`). The load task deliberately drops its own handle so this works (`server/mod.rs:592-597`).
  3. It removes the path and label bookkeeping.
  4. It calls `Assets::remove_dropped`, which pushes `Unused` (always) and `Removed` (if the value existed) (`assets.rs:492-508`).
- `Assets::get_strong_handle` keeps a `duplicate_handles: HashMap<AssetIndex, u16>` counter so that extra strong handles created from an id do not free the asset early (`assets.rs:295`, `:412-421`, `:493-500`).
- **Render-world consequence:** `Removed` is ignored. GPU data is freed only on `Unused` (`crates/bevy_render/src/render_asset.rs:331-339`). Assets whose `RenderAssetUsages` is `RENDER_WORLD` only are moved out of the main world after extraction via `get_mut_untracked` + `take_gpu_data` (`render_asset.rs:348-361`).

### 3.3 Internals: load state machine and dependency graph
- `AssetInfos` (`server/info.rs:122-141`) contains:
  - `path_to_index: HashMap<AssetPath, TypeIdHashMap<AssetIndex>>` — one path can hold several asset types;
  - `infos: HashMap<ErasedAssetIndex, AssetInfo>`;
  - `loader_dependents` (for hot reload), `living_labeled_assets`, `handle_providers`, `pending_tasks: HashMap<_, Task<()>>`, and per-type function pointers that emit typed events.
- `AssetInfo` (`info.rs:25-50`) contains:
  - `weak_handle: Weak<StrongHandle>`, `path`, `meta_transform`;
  - three states;
  - sets `loading_dependencies`, `failed_dependencies`, `loading_rec_dependencies`, `failed_rec_dependencies`, `dependents_waiting_on_load`, `dependents_waiting_on_recursive_dep_load`;
  - `loader_dependencies: HashMap<AssetPath, AssetHash>`, `handle_drops_to_skip`, `waiting_tasks: Vec<Waker>`.
- `get_or_create_path_handle_internal` (`info.rs:245-330`):
  - looks up by `(path, type_id)`; if `type_id` is unknown and exactly one type exists at the path, it uses that type;
  - `HandleLoadingMode::Request` starts a load only when the state is `NotLoaded | Failed`, and `Force` always starts one;
  - it then sets all three states to `Loading`.
- Load flow:
  1. `load_with_meta_transform` (`server/mod.rs:375-405`) validates the path against `UnapprovedPathMode`, takes the infos write lock, gets or creates the handle, and if needed calls `spawn_load_task`. That spawns on the `IoTaskPool` and stores the `Task` in `pending_tasks` (`mod.rs:408-447`).
  2. `load_internal` (`mod.rs:540+`) calls `get_meta_loader_and_reader` (`mod.rs:1379-1478`):
     - `.meta` is read when `meta_check` allows;
     - `AssetMetaMinimal` names the loader by type path (`Load { loader }`);
     - `Process` gives `CannotLoadProcessedAsset` in unprocessed mode, and `Ignore` gives `CannotLoadIgnoredAsset`;
     - with no `.meta`, the loader is chosen by `Loaders::find` (`server/loaders.rs:155-215`): the asset `TypeId` if it is unique and the path has no label, otherwise the full extension then shorter suffixes, last registered wins;
     - loaders may be `Pending` (pre-registered) and are awaited (`loaders.rs:274-280`).
  3. The loader runs. `LoadContext` collects `dependencies` (handles created through `load_context.load`), `loader_dependencies` (paths read with `read_asset_bytes`/immediate loads, with hashes) and labelled assets.
  4. The result is sent as `InternalAssetEvent::Loaded { index, loaded_asset }` over a channel (`mod.rs:2097`).
- `handle_internal_asset_events(world: &mut World)` runs in `PreUpdate` and is exclusive (`mod.rs:1890-2060`). It drains the channel:
  - `Loaded` calls `process_asset_load` (`info.rs:445-626`). That recursively processes labelled assets first, then inserts the value into `Assets<A>` on the main thread via the erased `AssetContainer::insert` (`loader.rs:321-335`). Loader threads never touch the `World`.
  - For each dependency, it checks the dependency's `load_state` and `rec_dep_load_state`. If the dependency is still loading, it registers itself in that dependency's `dependents_waiting_on_*`. If the dependency failed, it records the failure.
  - It computes `dep_load_state` from `(loading, failed)` counts: `(0,0)` → Loaded, `(_,0)` → Loading, else Failed. `rec_dep_load_state` is computed the same way; when Loaded it emits `LoadedWithDependencies`.
  - It notifies waiters. Recursive success propagates with `propagate_loaded_state` (`info.rs:628-659`) and failure with `propagate_failed_state` (`:661-683`), both depth-first over the `dependents_waiting_on_recursive_dep_load` sets.
  - `Failed` runs `process_asset_fail` (`info.rs:685-727`): it sets all three states to Failed, wakes waiters, and fails dependents.
- Hot reload is the second half of `handle_internal_asset_events` (`mod.rs:1944+`):
  - each `AssetSourceEvent` maps to a path;
  - `queue_ancestors` walks `loader_dependents` transitively so that assets which embedded the changed file are reloaded too;
  - parent folders loaded with `load_folder` are reloaded on `AddedAsset`;
  - reloads only happen while the path is still alive (`info.rs:419-430`).
- The file watcher is `notify_debouncer_full` with a 300 ms debounce (`io/source.rs:308`, `:317`; `io/file/file_watcher.rs`).

### 3.4 Meta, hashing and processor
- `.meta` is RON (`meta.rs:24-62`): `AssetMeta { meta_format_version: "1.0", processed_info: Option<ProcessedInfo> (skipped if None), asset: Load { loader, settings } | Process { processor, settings } | Ignore }`. Real examples:

```ron
(
    meta_format_version: "1.0",
    asset: Load(
        loader: "bevy_image::image_loader::ImageLoader",
        settings: (
            format: FromExtension,
            is_srgb: true,
            sampler: Descriptor (ImageSamplerDescriptor(
                address_mode_u: ClampToEdge, ... mag_filter: Nearest, ...
                lod_min_clamp: 0, lod_max_clamp: 32.0, compare: None, anisotropy_clamp: 1,
                border_color: None, label: None,
            )),
            asset_usage: RenderAssetUsages("RENDER_WORLD | MAIN_WORLD"),
        ),
    ),
)
```
(`examples/asset/files/bevy_pixel_dark_with_meta.png.meta`; note `lod_min_clamp: 0`, an int where the field is a float, and `Descriptor (`, a space before the paren. The parser must tolerate both.)

```ron
(
    meta_format_version: "1.0",
    asset: Process(
        processor: "LoadTransformAndSave<CoolTextLoader, CoolTextTransformer, CoolTextSaver>",
        settings: ( loader_settings: (), transformer_settings: ( appended: "X" ), saver_settings: () ),
    ),
)
```
(`examples/asset/processing/assets/a.cool.ron.meta`; processor names are **short** generic type paths.)

- Loader and processor settings are plain serde structs, not reflection. Bevy deserialises twice: first as `AssetMetaMinimal` to find the loader, then fully typed (`meta.rs:120-140`, with a PERF note).
- `AssetHash = [u8; 32]`, computed with blake3 over the meta bytes then the asset bytes. `full_hash` is blake3 over the asset hash plus the dependency hashes. Changing either is a `META_FORMAT_VERSION` bump (`meta.rs:282-315`).
- The processor is a build system:
  - it reads `assets/` and writes `imported_assets/Default`, keeping a transaction log at `imported_assets/log` (`processor/log.rs`);
  - `ProcessorState = Initializing | Processing | Finished` (`processor/mod.rs:1809`);
  - `ProcessResult = Processed | SkippedNotChanged | Ignored` (`:1505`);
  - in `AssetMode::Processed`, the server reads through `processor_gated` readers that block until the asset is processed.

### 3.5 Hot paths
- `Assets::get` is a `Vec<Entry>` index plus a generation compare (`assets.rs:106-233`). UUID ids go through a `HashMap<Uuid, A>`.
- `Handle::id()` is a copy of 8 bytes plus a tag. `AssetId::Index` is 8 bytes.
- `Assets::asset_events` runs only `run_if(asset_events_condition)`, i.e. only when there are queued events (`lib.rs:678-683`, `assets.rs:617`). `AssetChanges<A>` stores per-asset change ticks for the `AssetChanged<A>` query filter (`asset_changed.rs`).
- Decoding and I/O happen on the `IoTaskPool`. The main thread only moves finished values into storage and runs the state machine.
- `AssetIndexAllocator::reserve` is lock-free (atomic counter plus a channel), so `load` can return a handle synchronously from any thread.

### 3.6 Rust-shaped → V replacement
| Bevy | Why | V replacement |
|---|---|---|
| `Arc<StrongHandle>` + `Drop` → crossbeam drop channel | RAII refcount | `Handle[A]` is a plain `{ index u32, generation u32 }` (or a uuid). Lifetime comes from a reachability sweep plus explicit `remove` and pins (D11, §3.7) |
| `Weak<StrongHandle>` in `AssetInfo`, `handle_drops_to_skip`, `duplicate_handles` | Patch races between async drops and re-creation | Not needed: no async drop events. The sweep runs on the main thread under the infos lock |
| `AssetMut` guard whose `Drop` queues `Modified` when `DerefMut` was used (`assets.rs:628-687`) | `DerefMut` + `Drop` | `assets.get_mut(id)` marks `Modified` eagerly (Bevy's `into_inner` already does, `assets.rs:635`). `get_mut_untracked` stays for render extraction |
| async `AssetLoader::load`, `Reader` futures, `BoxedFuture`, `ConditionalSendFuture` | Rust async | A blocking `fn (mut l L) load(mut r io.Reader, s &L.Settings, mut ctx LoadContext) !A` runs on an IO worker thread (D12) |
| `MaybeAssetLoader::Pending` with `async_broadcast` (`loaders.rs:274`) | Futures awaiting registration | A blocking wait on a condvar or channel. Simpler: require loaders before `Startup` and make the pending case an error (Bevy keeps it for plugin ordering) |
| `waiting_tasks: Vec<Waker>`, `wait_for_asset` futures | async | A `chan` per waiter, or polled `LoadState` |
| `Task<()>` drop = cancel | Future drop | A cancellation flag (`&sync.AtomicBool` or a generation) checked by the loader between reads. The result is discarded on arrival if the asset is dead |
| `#[derive(Asset)]` + `#[dependency]` → `VisitAssetDependencies` | Derive | Comptime visitor over `Handle` fields **(verified: interface check `$if T is AnyHandle` matches `Handle[X]`; recursion into arrays and nested structs works; `?Handle` fields were NOT visited in my test, needs a workaround)**. Every handle field counts as a dependency unless marked `@[NotDependency]` (Bevy requires an explicit opt-in; flipping the default is a choice, not parity) |
| `AssetLoader::Settings: Serialize + Deserialize` | serde | Comptime RON encode/decode of the settings struct |
| `embedded_asset!` / `include_bytes!` + `EmbeddedAssetRegistry` | Macros | `$embed_file('path')` **(verified)** registered under `embedded://<module>/<path>` |
| `TypeId` keys for loaders, providers and event senders | Erasure | `typeof[A]().idx`; per-type fn pointers stored in tables |

### 3.7 Input for D11 — asset handle lifetime without `Drop`

**Evidence: where Bevy holds strong handles.**
1. **Components.** 123 `pub <field>: (Option<)Handle<..>` declarations across crates (grep), concentrated in pbr (21 files), sprite_render, gltf and post_process. Examples: `Mesh3d(Handle<Mesh>)`, `MeshMaterial3d<M>(Handle<M>)` (`crates/bevy_mesh/src/components.rs:103`, `crates/bevy_pbr/src/mesh_material.rs:41`). The docs name the dominant release path: "When the object holding the handle is dropped (generally because an entity was despawned)" (`crates/bevy_asset/src/lib.rs:81-83`).
2. **Resources.** User "manifests" (warned about at `lib.rs:96-97`) and `LoadedFolder`. In 0.20 resources are entities, so this case is the same as components.
3. **Assets holding assets.** 49 `#[dependency]` fields (e.g. 10 in `crates/bevy_pbr/src/pbr_material.rs`), `LoadedUntypedAsset` (`assets.rs:93-96`), `Gltf` maps of handles, `DynamicWorld` (boxed reflected components that may contain handles) and `WorldAsset` (a whole `World`).
4. **Transient copies** in system locals and closures, and the handle returned by `load()` before it is stored. Dropping all of these **cancels the load** (`server/mod.rs:592-597`, test `dropping_handle_while_loading_cancels_load` in `lib.rs`).
5. **Never held:** the render world uses `AssetId` only (`render_asset.rs:78-203`). `Handle::Uuid` handles are never counted.

**Timing Bevy guarantees.** A drop is noticed at the next `PreUpdate` (`track_assets`) and then becomes `Unused`/`Removed`. Nothing observes the release synchronously, so any scheme that releases at the same point is observably equivalent.

**Options**

| Option | How | Pros | Cons |
|---|---|---|---|
| A. Explicit release (`handle.release()`, retain on clone) | Manual refcount | Deterministic; no scan | V copies structs silently, so every struct copy is an uncounted clone. Unsound by construction; user code would leak or free early. Rejected as the primary model |
| B. Engine-maintained counts at ownership transitions | Comptime visitor retains or releases on component insert, replace, remove and despawn; resource insert and remove; asset insert and remove | Exact for the main case; O(1) per transition | **In-place mutation through a write query (`sprite.image = h2`) bypasses it.** That needs a shadow copy of handle ids per handle-bearing column, diffed on change (depends on D9 marking). Handles in locals or globals are invisible |
| C. Reachability sweep (mark and sweep) | At `track_assets` time, mark from every handle-bearing component column and resource, the dependency fields of live assets, in-flight loads, explicit pins and a 1-frame grace for newly created handles. Unmarked server-managed assets emit `Unused`/`Removed` and loads are cancelled | Robust to copies and in-place mutation; no counters; same timing as Bevy | Cost is proportional to handle-bearing rows (scanning flat u32 indices is cheap, roughly 100k rows ≈ sub-ms, unverified). Handles in places the engine cannot see (globals, closures, `voidptr`) need `pin`. `DynamicWorld`/`WorldAsset` need a reflection-based walk using `ReflectHandle` |
| D. Scoped lifetimes (asset groups tied to a state or scene) | Free a group on scope exit | Matches how real games unload levels | Does not model Bevy semantics alone; useful only on top of C |

**Recommendation: C, gated by a dirty flag, plus explicit escape hatches.**
1. Each asset type keeps a mark bitset.
2. The sweep runs in the `AssetTrackingSystems` slot and only when something that can hold handles changed: inserts or removals of handle-bearing components or resources, despawns, write access to handle-bearing columns, `Assets` add or remove, or new handles.
3. Keep Bevy's explicit `Assets::remove` for immediate freeing, plus `server.pin(id)`/`unpin` for handles held outside ECS state.
4. The 1-frame grace rule reproduces Bevy's behaviour that "a handle not stored by the end of the frame cancels the load".
5. B can come later as an optimisation (the incremental diff) without any API change.

**Edge cases to test**
- Dropping during load cancels it (`dropping_handle_while_loading_cancels_load`, `dropping_subasset_handle_while_loading_cancels_load`).
- `get_strong_handle_prevents_reload_when_asset_still_alive`.
- `keep_gotten_strong_handles`.
- `insert_dropped_handle_returns_error`.
- `manual_asset_management`.
- Labelled sub-assets kept alive independently of the parent (`living_labeled_assets`).

All of these are tests in `crates/bevy_asset/src/lib.rs`.

### 3.8 Input for D12 — loaders without async
- Bevy's loaders `await` in only three ways:
  1. reading bytes (`reader.read_to_end`);
  2. nested immediate loads (`load_context.loader().immediate().load_value`, `loader_builders.rs:145-215`);
  3. waiting for a pending loader registration.

  None needs concurrency *inside* one load. A blocking function on an IO worker thread is semantically identical.
- **V design:**
  - `IoPool` = N threads (`spawn`) reading from a job channel.
  - A job carries the path, the reserved index, and a cancel flag or generation.
  - The loader runs blocking: `os.File` or `net.http` reads, plus a nested `ctx.load_value[T](path)` that runs the nested loader inline on the same thread.
  - The result goes to the main thread over `chan InternalAssetEvent`. `handle_internal_asset_events` stays an exclusive `PreUpdate` system and remains the only writer of `Assets[T]`.
  - `wait_for_asset` from user threads becomes a blocking wait on a per-asset completion channel. `multi_asset_sync` shows the use case.
- **Web risk (unverified):** V's web path (emscripten/C) cannot block the main thread on fetch. Either run loaders in pthreads (needs `SharedArrayBuffer`) or provide a callback-driven `AssetReader` for wasm. Bevy has the same split (`bevy_tasks::cfg::multi_threaded!` in `server/mod.rs:416-445`; `io/wasm.rs`).
- Cancellation: check the flag between reads and before sending. The main thread also ignores results for dead indices (`process_asset_load` returns early if the info is gone, `info.rs:467-469`).

### 3.9 V-way optimisations
- `Assets[T]` dense storage: a `[]T` plus a parallel `[]u32` of generations and a present bitset; UUID assets in a separate map. Handles are 8 bytes and pointer-free, so component columns holding handles stay outside the GC scan (D7).
- Large payloads such as image pixels and mesh buffers should be allocated outside the GC (`malloc` + manual free on `Removed`), or with non-scanned allocations (whether V's array allocation is automatically noscan for primitive element types is **unverified**). This keeps MB-sized buffers out of GC marking.
- The sweep can mark per column with SIMD-friendly loops over u32 index arrays.
- File watching: V's `os.notify` is an fd notifier (kqueue/epoll), not a recursive filesystem watcher. Use efsw or dmon via C, or an mtime-polling watcher at 300 ms as the portable fallback.
- `crypto.blake3` exists in vlib, so processed-asset hashes can match Bevy byte for byte. `compress.zstd` and `compress.zlib` exist for KTX2 supercompression.

### 3.10 Parity-critical behaviour
- `AssetPath` grammar and `resolve`/`resolve_embed` tables (`path.rs:355-412`). Empty paths return a default handle (test `load_empty_path_returns_default`). Unapproved-path modes: `Allow`/`Deny`/`Forbid`, with `override_unapproved`.
- Event order per asset: `Added` → (`Modified`)* → `LoadedWithDependencies`. On drop: `Unused` then `Removed` (`assets.rs:505-511`). `Unused` is emitted even if the value was never inserted.
- Load-state rules in §3.3. Recursive failure propagates up to every ancestor.
- `.meta` format above. Default meta can be written with `write_default_loader_meta_file_for_path` (`server/mod.rs:1659`), and an existing meta is not overwritten (test `write_default_meta_does_not_overwrite`).
- Handles serialise as `Path("models/x.gltf#Scene0")` or `Uuid("…")` (`reflect.rs:497-501`). `UntypedHandle` serialises as `TypedHandleReference { asset_type: <type path>, reference }`. A handle without a path ("ephemeral") serialises as `Uuid(DEFAULT_UUID)`, with a warning, silently, or as an error depending on `EphemeralHandleBehavior` (`reflect.rs:278-337`).
- HTTP source: `http://` and `https://` asset sources. `.meta` is fetched from `<uri>.meta`. A naive never-invalidating `.web-asset-cache/` exists on native only (`io/web.rs:223-238`).

---

## 4. bevy_image

### 4.1 Purpose and surface
- `Image { data: Option<Vec<u8>>, data_order, texture_descriptor, sampler: ImageSampler, texture_view_descriptor, asset_usage, copy_on_resize }` (`crates/bevy_image/src/image.rs:634-667`).
- `ImageFormat` enum (`image.rs:264+`): Basis, Bmp, Dds, Farbfeld, Gif, OpenExr, Hdr, Ico, Jpeg, Ktx2, Png, Pnm, Qoi, Tga, Tiff, WebP. Each sits behind a Cargo feature (`Cargo.toml` features: `png`, `jpeg`, `bmp`, `tga`, `hdr`, `exr`, `qoi`, `tiff`, `webp`, `pnm`, `ico`, `ff`, `gif`, `dds`, `ktx2`, `basis-universal`, `zlib`, `zstd_rust`/`zstd_c`).
- `ImageLoader` with `ImageLoaderSettings { format, texture_format, is_srgb, sampler, asset_usage }` (`image_loader.rs:134-155`). `ImageSaver` writes PNG and similar formats through the `image` crate (`saver.rs:21-60`).
- `CompressedImageSaver` (`compressed_image_saver/mod.rs:60-120`). Settings: `is_normal_map`, `input_alpha_mode`, `output_alpha_mode`, `generate_mipmaps` (defaults false / Straight / Premultiplied / true).
  - New default backend: `ctt`. Output is **KTX2 + zstd** (`ctt.rs:87`, `:113`), BCn on desktop or ASTC when `BEVY_COMPRESSED_IMAGE_SAVER_ASTC=<block>` is set.
  - The Basis Universal backend moved to the `compressed_image_saver_universal` feature (`_release-content/release-notes/compressed_image_saver.md`).
  - An sRGB normal map is an error.
- `TextureAtlasLayout { size, textures: Vec<URect> }` (`texture_atlas.rs:104`), plus `TextureAtlasBuilder` and `DynamicTextureAtlasBuilder`.

### 4.2 Hot paths
- Decoding runs inside the loader on the IO pool.
- `RenderAssetUsages::RENDER_WORLD`-only images hand their CPU bytes to the render world and drop them from the main world (`take_gpu_data`, `render_asset.rs:348-361`).
- Compressed formats skip decoding entirely.

### 4.3 Rust-shaped → V
| Bevy | Why | V |
|---|---|---|
| `image` crate with Cargo features per format | Rust ecosystem | `vlib/stbi` (stb_image: PNG/JPEG/BMP/TGA/HDR/GIF/PSD/PNM) behind `-d volery_png`-style flags; tinyexr for EXR; vlib `image` module also has png/jpeg decoders (unverified quality) |
| `ktx2` + `ruzstd`/`zstd` + `flate2` | crates | Own KTX2 parser (simple container) + `compress.zstd`/`compress.zlib` in vlib (present; API unverified) |
| `ctt` (Rust) compressor | crate | C/C++: bc7enc/rdo, `astc-encoder` (ARM), via a C shim in the asset-processor binary only (Phase 13) |
| `wgpu_types::TextureFormat`/`TextureDescriptor` | wgpu | Keep the enum names (serialised in meta settings) but map to `sg_pixel_format` |

### 4.4 Parity
- The `ImageLoaderSettings` RON shape in `.meta` files must decode, including the wgpu enum names (`ClampToEdge`, `Nearest`) and the bitflags string `RenderAssetUsages("RENDER_WORLD | MAIN_WORLD")`.
- The extension → format table comes from `ImageFormat::from_extension`.
- Default `is_srgb: true`.

---

## 5. bevy_scene (BSN) — skip; bevy_world_serialization — port

### 5.1 What is BSN in 0.20 (out of scope)
The whole `crates/bevy_scene` crate is BSN. Its first doc line is "Composable scene authoring for Bevy, defined using the Bevy Scene Notation (BSN) format" (`crates/bevy_scene/src/lib.rs:2`). Specifically:
- `bsn!`, `bsn_list!` and the `SceneComponent` derive (`crates/bevy_scene/macros`);
- `Scene`, `ScenePatch`, `SceneListPatch`, `ResolvedScene`, `Template`-based patching (`scene.rs`, `scene_patch.rs`, `resolved_scene.rs`, `scene_list.rs`);
- `World::spawn_scene`/`queue_spawn_scene` (`spawn.rs`), noting that ".bsn file format is not yet released" (`spawn.rs:23`);
- `ScenePlugin` (`lib.rs:931-948`);
- the `Ready` entity event (`lib.rs:953`; release note `_release-content/release-notes/ready_event.md`);
- `HandleTemplate` in `crates/bevy_asset/src/handle.rs:238-350`, which uses `bevy_ecs::template`.

Volery skips all of this. The spec's "code-first spawning" is Volery's own and has no direct counterpart crate.

### 5.2 bevy_world_serialization: purpose and surface
- `DynamicWorld { resources: Vec<Box<dyn PartialReflect>>, entities: Vec<DynamicEntity { entity, components }> }` (`crates/bevy_world_serialization/src/dynamic_world.rs:25-41`). This is the old `DynamicScene`.
- `WorldAsset { world: World }` (`world_asset.rs:23`). This is the old `Scene`, a whole `World` copied through `ReflectComponent::copy`.
- `DynamicWorldBuilder` with allow/deny `WorldFilter` (`dynamic_world_builder.rs:66-373`).
- Components `WorldAssetRoot(Handle<WorldAsset>)` and `DynamicWorldRoot(Handle<DynamicWorld>)` (`components.rs:23`, `:41`). These are the old `SceneRoot`/`DynamicSceneRoot`.
- `WorldInstanceSpawner` resource (`world_asset_spawner.rs:83-106`), `InstanceId(Uuid)`, `WorldInstance` component, and the `WorldInstanceReady { entity, instance_id }` entity event (`:33`).
- `WorldAssetLoader` for extensions `scn` and `scn.ron` (`world_asset_loader.rs`).
- `WorldSerializationPlugin` (`lib.rs:55-80`) registers the systems in the `SpawnScene` schedule, set `SceneSpawnerSystems::WorldInstanceSpawn`. BSN's `SceneSpawn` runs after it.

### 5.3 Internals
- **Extraction:** `extract_entities` walks each entity's archetype components:
  - it filters through the `WorldFilter`;
  - it needs a registration with `ReflectComponent`;
  - it clones via `reflect_clone`, falling back to `FromReflect` and then `to_dynamic` (`reflect_utils.rs:11-25`).
  
  Entities are stored in a `BTreeMap<Entity, _>`, so output is **sorted by `Entity::to_bits()`** (`dynamic_world_builder.rs:62`; `Ord` at `crates/bevy_ecs/src/entity/mod.rs:468-475`). Resources are stored in a `BTreeMap<ComponentId, _>`. Resource entities are skipped (`IS_RESOURCE`).
- **Spawning** (`DynamicWorld::write_to_world_with`, `dynamic_world.rs:92-208`):
  1. Map every scene entity to a fresh empty entity (or an existing one in the `entity_map`).
  2. For each component, look up the registration and `ReflectComponent`, register the component id, skip components with `ComponentCloneBehavior::Ignore`, then call `apply_or_insert_mapped` with a `SceneEntityMapper` and `RelationshipHookMode::Skip`.
  3. Insert resources last, after all entities exist, so entity references map correctly.

  `SceneEntityMapper` maps references to entities outside the scene to fresh dead entities with increasing generations (`crates/bevy_ecs/src/entity/map_entities.rs:308-325`).
- **Spawner system** (`world_instance_spawner_system`, `world_asset_spawner.rs:584-679`) does the following each run:
  1. Drops queued spawns whose parent was despawned.
  2. Reads `AssetEvent`s with a **debounce**: `Modified` within `WORLD_ASSET_AGE_THRESHOLD = 2` frames of `Added` is ignored, as a workaround for issue 12756 (`:88-96`, `:644-678`).
  3. Despawns queued instances.
  4. Spawns queued instances. Spawns are re-queued while the asset is not loaded (`NonExistent*` errors, `:440-497`).
  5. Respawns modified instances in place (hot reload).
  6. Parents the root entities with `add_child`; the root is any entity without `ChildOf` (`:501-520`).
  7. Triggers `WorldInstanceReady` through commands, on the parent or on `Entity::PLACEHOLDER` when there is no parent. The source comments that "this scene system is on its way out" (`:522-542`).
- **`world_instance_spawner`** (`:681-716`): `Changed<WorldAssetRoot>`/`Changed<DynamicWorldRoot>` triggers `spawn_as_child`, and the old instance is despawned when the handle changes. An on-remove hook on `DynamicWorldRoot` despawns the instance (`lib.rs:67-80`).

### 5.4 Serialisation format (parity-critical, byte-exact in Bevy's own test)
- Top level: struct `World` with fields `resources` and `entities` (`serde.rs:24-33`).
- Each entity is a struct with a `components` map.
- Map keys are type paths. Within each map, **entries are sorted by type path** (`serde.rs:155-205`).
- Entity keys are `Entity::to_bits()` as a u64. In a fresh world they look like `4294967293`, because `EntityIndex` is `NonMaxU32` stored as `!index` (`crates/bevy_ecs/src/entity/mod.rs:151`, `:180-183`, `:566-568`). A key whose low 32 bits are zero is **invalid** (`try_from_bits` fails, `:600-612`).
- Writer settings: `ron::ser::PrettyConfig::default().indentor("  ").new_line("\n")` (`dynamic_world.rs:236-244`).
- Handles go through `HandleSerializeProcessor` with `EphemeralHandleBehavior::Warn` (`serde.rs:193-200`).
- On load, values go through `HandleDeserializeProcessor { load_from_path: LoadContext }`, so paths become dependencies of the scene asset.
- The deserialiser also accepts a sequence form (`visit_seq`, `serde.rs:494-504`).

Real file (`assets/serialized_worlds/load_scene_example.scn.ron`):
```ron
(
  resources: {
    "world_serialization::ResourceA": (
      score: 1,
    ),
  },
  entities: {
    4294967297: (
      components: {
        "bevy_ecs::name::Name": "joe",
        "bevy_transform::components::global_transform::GlobalTransform": ((1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0)),
        "bevy_transform::components::transform::Transform": (
          translation: (0.0, 0.0, 0.0),
          rotation: (0.0, 0.0, 0.0, 1.0),
          scale: (1.0, 1.0, 1.0),
        ),
        "world_serialization::ComponentA": (
          x: 1.0,
          y: 2.0,
        ),
        "bevy_world_serialization::components::WorldAssetRoot": (Path("models/FlightHelmet/FlightHelmet.gltf#Scene0")),
      },
    ),
  },
)
```
This hand-edited file is not sorted. Bevy's own writer output is sorted (`serde.rs:690-725`, e.g. `"…::FakeMesh3d": (Uuid("00000000-0000-0000-0000-000000000001"))`, `"…::Bar": (345)`).

Byte-exact details for the RON writer:
- trailing commas everywhere;
- struct names omitted;
- tuples and tuple structs printed inline, `(a, b)`;
- newtype wrappers nest, `((…))`;
- floats in Rust shortest round-trip form (`1.0`, not `1`); V float formatting must be checked against this (unverified).

The deserialiser must also accept other whitespace (the `.meta` sample has `Descriptor (`).

### 5.5 Rust-shaped → V
| Bevy | Why | V |
|---|---|---|
| `Vec<Box<dyn PartialReflect>>` component lists | Trait objects | A `[]ReflectValue` sum type, or for known types a typed blob `(type_idx, []u8)` decoded straight into column memory |
| serde `Visitor`/`DeserializeSeed` stack (`serde.rs:220-560`) | serde plumbing | A hand-written RON tokenizer and recursive descent driven by `TypeRegistration`. RON is small; vlib has no RON parser |
| `ron`, postcard and messagepack via serde (tests `should_roundtrip_postcard/messagepack`) | serde ecosystem | RON only for parity; binary later |
| `SceneEntityMapper::world_scope` closures | Borrow checker | A plain mapper struct passed by `mut` |

### 5.6 V-way optimisations
- Spawn each scene entity with **one archetype move**. Bevy applies components one at a time, with one archetype move each (`dynamic_world.rs:116-161`). V can collect a scene entity's components, compute the target archetype once, and write all columns (the same machinery as D10 bundles).
- Decode RON directly into destination column memory for registered types. Skip the DynamicStruct → FromReflect step.

### 5.7 Parity and tests
Port these tests from `dynamic_world.rs`/`serde.rs`:
- `should_serialize`, `should_deserialize`;
- `should_roundtrip_with_later_generations_and_obsolete_references`;
- `should_roundtrip_with_custom_serialization`;
- `should_roundtrip_with_handles`;
- `resource_entity_map_maps_entities`;
- `components_not_defined_in_dynamic_world_should_not_be_affected_by_scene_entity_map`;
- `should_panic_when_missing_component`.

Also port the spawner tests in `world_asset_spawner.rs` (despawn instance, ready event, parent despawned before load).

---

## 6. bevy_remote (BRP)

### 6.1 Surface and wire format
- JSON-RPC 2.0. Requests are `{ "method", "id", "params"? }` and responses are `{ "jsonrpc": "2.0", "id", "result" | "error": { code, message, data? } }` (`crates/bevy_remote/src/lib.rs:1-95`).
- Transport: `RemoteHttpPlugin`, default `127.0.0.1:15702`; the render world uses `15703` (`http.rs:52-60`).
  - Batches are JSON arrays; streaming is rejected inside a batch (`http.rs:304-340`).
  - Methods containing `+watch` stream **Server-Sent Events** (`Content-Type: text/event-stream`, frames `data: {json}\n\n`, `http.rs:369-375`, `:407-451`) over a bounded(8) channel.
- Methods (`builtin_methods.rs:45-111`):
  - `world.get_components`, `world.query`, `world.spawn_entity`, `world.insert_components`, `world.remove_components`, `world.despawn_entity`, `world.reparent_entities`, `world.list_components`, `world.mutate_components`;
  - `world.get_components+watch`, `world.list_components+watch`;
  - `world.get_resources`, `world.insert_resources`, `world.remove_resources`, `world.mutate_resources`, `world.list_resources`;
  - `world.trigger_event`, `world.write_message`, `world.observe+watch`;
  - `registry.schema`, `schedule.list`, `schedule.graph`, `rpc.discover` (OpenRPC).
- Error codes (`lib.rs:1392-1424`): JSON-RPC −32700/−32600/−32601/−32602/−32603, plus BRP codes −23401 entity not found, −23402 component error, −23403 component not present, −23404 self reparent, −23501 resource error, −23502 resource not present.
- `world.query` params: `data { components, option ("all" allowed), has }`, `filter { with, without }` and `strict`. The result is `[{ entity, components, has? }]` (`lib.rs:125-160`). `world.mutate_components` takes a reflect **path string** (`builtin_methods.rs:1175`), so §1.6 path syntax is wire format.
- `registry.schema` emits a JSON-Schema-like object with camelCase fields: `shortPath`, `typePath`, `modulePath`, `crateName`, `reflectTypes`, `kind`, `keyType`, `valueType`, `type`, `additionalProperties`, … (`schemas/json_schema.rs:223-290`).
- Component values use `TypedReflectSerializer` via `serde_json::to_value`. **f32 values are widened to f64 before printing** (`-0.03006339818239212` in `lib.rs:270`). Resources use `ReflectSerializer` (single-entry map, `builtin_methods.rs:640-650`).

### 6.2 Internals and threading
- The HTTP server (hyper on an async executor) sends `BrpMessage { method, params, sender }` over a channel.
- `process_remote_requests(world: &mut World)` runs in a dedicated `RemoteLast` schedule inserted after `Last` (`lib.rs:832-853`). It drains with `try_recv` and calls each handler with `world.run_system_with(id, params)` (`lib.rs:1482-1525`).
- Handlers are registered systems: `Instant` or `Watching` (`lib.rs:925-931`). Watching requests are re-run every frame in `process_ongoing_watching_requests`, and closed ones are cleaned up afterwards.

### 6.3 Rust-shaped → V
| Bevy | Why | V |
|---|---|---|
| hyper + async executor + `async_channel` | Rust async | `net.http` server (or `picoev`/`veb`) on its own `spawn`ed thread; `chan BrpMessage` to the main world; SSE by writing chunks to the connection (unverified for `net.http` streaming; `picoev` gives raw sockets) |
| `serde_json::Value` params + `serde(Deserialize)` param structs | serde | `json2` decode into param structs (V stdlib `json2` present) |
| `IntoSystem` handlers | Function systems | Handler = system struct (D1 encoding) with `In` param |

### 6.4 Parity
- Byte-compatible method names, error codes, SSE framing, default port, entity ids as u64 `to_bits`, type paths as keys, f32→f64 widening, and unit structs as `null`.
- Port `examples/remote/client.rs` behaviour.
- `integration_test` and `app_under_test` need `bevy_feathers`, so they belong to Phase 13 at the earliest.

---

## 7. bevy_settings

- **Surface:**
  - `SettingsPlugin::new(app_name)` (`crates/bevy_settings/src/lib.rs:131-172`);
  - trait `SettingsGroup: Resource + Reflect + Default` with `settings_group_name`, `settings_key_name` (enums only) and `settings_source` (file name) (`:195-207`);
  - `ReflectSettingsGroup` type data (`:212-250`);
  - commands `SaveSettingsSync::{IfChanged, Always}`, `SaveSettings` (async) and `SaveSettingsDeferred(Duration)` (default 1 s, debounced, `:278-330`).
- **Format:** TOML. Each group is a top-level table, e.g. `[counter] count = 5`. The file is `{preferences_dir}/{app_name}/{file}.toml`, default `settings.toml`. Platform paths are at `:80-87`; on wasm the file goes to `localStorage` under key `{app_name}-{filename}`.
  - An `Option::None` field is written as an empty table `{}` (`SettingsSerializerProcessor`, `:382-412`) because TOML has no null.
  - On load, missing fields keep their current values (test `test_partial_toml_preserves_missing_fields`).
- **Internals:**
  - Settings load at plugin `build()`, before other plugins configure.
  - "Changed" means the resource change tick is newer than `last_save` (`:369-380`).
  - Writes are atomic: write a temp file, then `fs::rename` (`store_fs.rs:35-90`).
  - The delayed save is ticked by `handle_delayed_save` in `PostUpdate` using real time, so it also runs while the game is paused (`:724`, test at `:1201`).
- **Rust-shaped → V:**
  - `#[derive(SettingsGroup)]` + `#[reflect(SettingsGroup, Default)]` becomes a struct attribute `@[SettingsGroup: 'name']` (verified attribute args) on a resource.
  - TOML via `vlib/toml` (present). Its encoder's fidelity to the `toml` crate output is unverified.
- **Parity:** TOML layout, the None-as-`{}` rule, file paths, and the requirement that groups are registered *before* load. The last one interacts with D13 first-use registration (§9).

---

## 8. Hot-path summary for Volery

| Path | Bevy cost | Volery plan |
|---|---|---|
| Field access by name or path | Hash lookup + vtable per level | Offset table + cached parsed path |
| Scene load | serde → DynamicStruct (Box per field) → FromReflect → per-component archetype move | Registry-driven RON decode into typed blobs, then one archetype move per entity |
| Asset lookup | Vec index + generation check | Same; ids are 8-byte POD |
| Handle release | Arc drop → channel → `PreUpdate` drain | Dirty-gated mark-and-sweep in the same slot |
| Image decode | `image` crate on IO pool | stb_image on IO threads, buffer ownership moved without copying |
| BRP | hyper thread → channel → exclusive `RemoteLast` | `net.http` thread → `chan` → exclusive `RemoteLast` |

---

## 9. Input for D13 — registration without derives or `inventory`

- **What Bevy registers and when:**
  - explicitly via `app.register_type::<T>()` (`crates/bevy_app/src/app.rs:664`);
  - automatically at `App::default()` via inventory (`app.rs:113-120`);
  - transitively for field types (`type_registry.rs:202-209`);
  - for type data during the `register` call (e.g. `ReflectResource` pulls in `ReflectComponent`);
  - in `init_asset`, which registers `Handle<A>` with `ReflectHandle` and `A` with `ReflectAsset` (`crates/bevy_asset/src/lib.rs:596-660`; `reflect.rs:28-41`, `:232-236`).
- **Where first use is enough:**
  - `spawn`/`insert[T]` (component);
  - `Query[D,F]` (each field type);
  - `add_systems[S]` (param field types);
  - `init_resource[T]`, `init_asset[A]`, `add_message[M]`, observers.
  
  Generic types are covered too, which is better than Bevy, where generics are never auto-registered.
- **Where first use is not enough:** types that appear only in data before code touches them:
  - a component present only in a `.scn.ron` file (`register_component` exists precisely for this, `dynamic_world.rs:147`);
  - BRP `world.insert_components`/`spawn_entity` with a type path the app never used;
  - `registry.schema` listings;
  - settings groups (loaded at plugin build).
- **Recommendation:**
  1. First-use registration as the default, with comptime recursion over fields.
  2. `app.register[T]()` for data-only types.
  3. `@[Reflect]` declared as `@[attribute] pub struct Reflect {}` so V 0.5.2 accepts it (verified requirement).
  4. An opt-in `build.vsh` that greps for `@[Reflect` and writes `fn register_all(mut r TypeRegistry)`.

  Bevy's `auto_register_static` is exactly this pattern: it writes function names to a file at compile time and gathers them with a macro (`derive/src/impls/common.rs:187-230`, `lib.rs:831-850`). Debug builds should warn when a scene or BRP request names an unregistered type path; Bevy errors with "is not registered in the type registry" (`ser/custom_serialization.rs`).

---

## 10. Spec and roadmap divergences

1. **Spec "strong and weak `Handle[T]`"** (`spec.md:252`). In 0.20, `Handle = Strong | Uuid` (`handle.rs:115`). Weak references are `AssetId`, and `weak_handle!` is now `uuid_handle!` (`handle.rs:677`). The roadmap's D11 wording is unaffected.
2. **Spec and roadmap scene names.** `DynamicScene`, `SceneRoot` and "scene-ready event" (`spec.md:169`, roadmap Phase 4) are `DynamicWorld`/`WorldAsset`, `WorldAssetRoot`/`DynamicWorldRoot` and `WorldInstanceReady` in `bevy_world_serialization`. `bevy_scene` (0.20) is entirely BSN, including `Ready`, so the spec row "bevy_scene, bevy_world_serialization → engine.scene" should port only the latter.
3. **Roadmap acceptance example `scene/scene` does not exist.** It is `scene/world_serialization`, and it renders (`Camera3d`, `Text`), so it is not a headless example. The reflection examples that need no window are `reflection/dynamic_types`, `reflection/type_data`, `reflection/custom_attributes` and `reflection/function_reflection`. `reflection/reflection`, `serialization`, `reflection_types` and `generic_reflection` use `DefaultPlugins` but draw nothing, so they can be ported headless.
4. **Spec BRP method list** "(get, query, insert, remove, spawn, despawn, list, watch)" (`spec.md:278`) uses pre-0.17 names. 0.20 has 23 namespaced methods (§6.1), plus `rpc.discover`, `registry.schema` and `schedule.*`, and a render-world port 15703.
5. **Spec settings "saved on change"** (`spec.md:171`). 0.20 saves explicitly through `SaveSettingsDeferred` (1 s debounce) or `SaveSettingsSync`, in TOML, and requires `Reflect + Default` (`_release-content/migration-guides/bevy_settings_checks.md`).
6. **Spec reflection "needs a build step that scans for `@[reflect]`"** (`spec.md:164`) conflicts with roadmap D13 (first use). The roadmap overrides it. Bevy's own `auto_register_static` supports keeping codegen as the fallback.
7. **V attribute schemas.** V 0.5.2 deprecates undeclared attributes. Every attribute the spec proposes (`@[reflect]`, `@[uniform: 0]`, `@[texture: 1]`, the `@[mut]` idea in D1, `@[TypePath]`) needs an `@[attribute] struct` declaration, and arguments are limited to string, int, bool or enum (`vlib/v/types/checker.v:18667-18690`). This affects Phase 0's "Struct attribute check".
8. **Roadmap hot reload "(efsw or dmon)".** Fine, but note Bevy's 300 ms debounce. vlib `os.notify` cannot replace them (fd notifier only).
9. **Spec CompressedImageSaver "BCn/ASTC".** Correct, but the backend is the Rust `ctt` crate writing KTX2 + zstd. Volery needs C encoders. Basis moved to a separate feature.
10. **`_release-content` items used here** (all present in 0.20.1 source): `compressed_image_saver.md`, `ready_event.md` (BSN), `bevy_settings_checks.md`, `deprecate_asset_id_invalid.md`.

---

## 11. Examples (from `Cargo.toml` `[[example]]`)

| Area | Example names | Notes |
|---|---|---|
| reflection | `reflection`, `serialization`, `custom_attributes`, `dynamic_types`, `function_reflection` (needs `reflect_functions`), `generic_reflection`, `reflection_types`, `type_data`, `mutation_by_reflection`, `auto_register_static` | All except `mutation_by_reflection` (Sprite/Text) are headless-portable; `function_reflection` → Phase 13 |
| asset | `asset_loading`, `asset_saving`, `asset_saving_with_subassets`, `asset_settings`, `asset_decompression`, `compressed_image_saver`, `custom_asset`, `custom_asset_reader`, `embedded_asset`, `extra_source`, `generated_assets`, `web_asset`, `hot_asset_reloading` (needs `file_watcher`), `asset_processing` (needs `file_watcher`, `asset_processor`), `multi_asset_sync`, `alter_mesh`, `alter_sprite`, `repeated_texture` | Only `custom_asset` and `asset_processing` draw nothing; the rest need Phase 5/6 rendering (2D sprites or 3D meshes) |
| scene | `world_serialization`, `bsn` | `bsn` out of scope; `world_serialization` renders text + 3D camera |
| remote | `server`, `client` (both need `bevy_remote`), `app_under_test`, `integration_test` (need `bevy_remote` + `bevy_feathers`) | `client` is headless; the others render |
| settings | `settings` (in `examples/app/`, needs `bevy_settings`) | Renders Text |
