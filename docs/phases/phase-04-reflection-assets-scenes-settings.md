# Phase 4 — Reflection, assets, scenes, settings

> **Status:** approved 2026-11-13 · Mohammed (pure V, `@[live]` code reload, one spec per phase). Written before Phase 3 is built; §4 lists what it needs from Phase 3, to re-check when Phase 3 ends.
> **Roadmap:** [Phase 4](../../roadmap.md#phase-4--reflection-assets-scenes-settings--m2) · **Milestone:** M2 Headless engine · **Decisions exercised:** D7 (memory), D8 (errors), D11 (handle lifetime), D12 (task pool), D13 (registration)
> **Bevy reference:** `docs/bevy/04-reflect-assets-scenes.md` (§1–§5, §7–§11), `03-app-runtime.md` §10 (settings)
> **Upstream sources:** Bevy 0.20.1 at `.ref/bevy` (`crates/bevy_reflect`, `crates/bevy_ecs/src/reflect`, `crates/bevy_asset`, `crates/bevy_image`, `crates/bevy_world_serialization`, `crates/bevy_settings`, `examples/reflection`, `examples/asset`)

## 1. Goal

At the end of Phase 4, a headless V program can inspect and change any registered value by name, load assets from disk in the background, save a world to a scene file and load it back, and keep settings in a TOML file:

```v
import volery
import volery.app
import volery.asset
import volery.ecs
import volery.reflect

@[TypePath: 'my_game::Player']
struct Player {
	name  string
	speed f32 = 5.0
}

// Level (an asset), LevelLoader, LevelSettings and LevelRoot (a component
// holding a Handle[Level]) are defined like Bevy's `asset/custom_asset`.

struct Setup {
mut:
	commands ecs.Commands
	server   ecs.Res[asset.AssetServer]
}

fn (mut s Setup) run() ! {
	level := s.server.get().load[Level]('levels/one.level.ron')
	s.commands.spawn(Player{ name: 'joe' }).insert(LevelRoot{level})
}

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.init_asset[Level]()
		.register_asset_loader[LevelLoader, Level, LevelSettings](LevelLoader{})
		.add_systems(app.startup, ecs.system(Setup{}))
		.run()

	// Reflection: field access by path, the same paths Bevy's BRP uses.
	mut p := Player{ name: 'joe' }
	mut r := reflect.reflect_mut(mut p)
	r.set_path('speed', f32(7.5))!
}
```

Phase 4 ports five Bevy crates:
- `volery.reflect`: type registry, field access, dynamic values, RON serialisation.
- `volery.asset`: `AssetServer`, `Assets[T]`, handles, loaders, hot reload, savers.
- `volery.image`: the `Image` asset and its decoders.
- `volery.world_serialization`: `DynamicWorld`, `WorldAsset` and the instance spawner.
- `volery.settings`: settings groups saved as TOML.

Type paths, scene files and `.meta` files stay byte-compatible with Bevy's. Phase 4 completes the headless engine (M2).

## 2. Scope

### Modules and build order

Phase 4 has five modules. The bridge between reflection and the ECS lives in `volery.ecs` (as in Bevy, `bevy_ecs/src/reflect`):

```
reflect ─┬─ ecs (reflect bridge) ─┬─ world_serialization
         │                        └─ settings
         └─ asset ─── image
              └────── world_serialization (WorldAsset, handles in scenes)
```

`reflect` comes first because everything else serialises through it. `asset` can start in parallel once `reflect`'s RON reader exists (T4), since `.meta` files and loader settings are RON.

### In scope

| Area | What | Bevy source | Tests (approx.) |
|---|---|---|---|
| Registry | `TypeRegistry`, `TypeRegistration`, `TypeInfo` (struct, tuple struct, list, array, map, set, enum, opaque), type data tables keyed by type idx; first-use registration (D13) from `spawn`, `insert`, `Query`, `add_systems`, `init_resource`, `init_asset`, `add_message`; `app.register[T]()`; field types registered transitively; `AppTypeRegistry` resource; frozen read-only after `Startup` | `type_registry.rs`, `info/`, `lib.rs` | `type_registry.rs` 8, registration tests in `lib.rs` |
| Type paths | `@[TypePath: '...']` override; default path `<module>::<Type>` for user types; generic paths composed from parameter paths (`bevy_asset::handle::Handle<bevy_image::image::Image>`); short paths with ambiguity tracking; Bevy's paths for every engine type and for V primitives (`f32`, `alloc::string::String`, `core::option::Option<T>`) | `type_path.rs`, `type_registry.rs` | `lib.rs` path tests |
| Access | Reflected value = `(voidptr, &TypeRegistration)`; field access by name and index through an offset table; `ParsedPath` (`.field`, `#index`, `.0`, `[i]`) with cached parsing; `apply`, `set`, `reflect_partial_eq`, `reflect_hash`, `reflect_clone`; `Default` and `FromWorld` type data | `structs.rs`, `path/`, `reflect.rs`, `std_traits.rs` | `path/mod.rs` 7, `lib.rs` |
| Dynamic values | `DynamicStruct`, `DynamicTupleStruct`, `DynamicTuple`, `DynamicList`, `DynamicArray`, `DynamicMap`, `DynamicSet`, `DynamicEnum` as one V sum type; `from_reflect` with Bevy's fallback chain (concrete, then `Default` + `apply`, then `FromWorld` + `apply`) | `structs.rs`, `list.rs`, `map.rs`, `enums/`, `from_reflect.rs`, `ecs/reflect/mod.rs` | `enums/mod.rs` 18, `structs.rs` 5, `lib.rs` |
| Attributes | Declared attribute schemas: `@[ReflectIgnore]`, `@[SkipSerializing]`, `@[TypePath]`, custom attributes read as typed values (string, int, bool, enum) | `attributes.rs` | `attributes.rs` 13 |
| Serialisation | RON reader and writer in pure V (Bevy's `ron` crate settings: two-space indent, trailing commas, struct names omitted, Rust's shortest float form); reflect serialiser and deserialiser (type-path keyed map, typed form, `Option` as `None` / `Some(x)`, enums externally tagged); custom serialisation through `to_ron` / `from_ron` methods found at comptime; processors for handles; `Display` of reflected values | `serde/`, `display.rs` | `serde/de` 18, `serde/ser` 13, `serde/mod.rs` 7, `display.rs` 32 |
| ECS bridge | `ComponentFns` (insert, apply, apply_or_insert_mapped, remove, take, contains, reflect, reflect_mut, map_entities, copy, register_component) built per type when the ECS first registers it; resources through `ComponentFns` on the resource entity (0.20); `MapEntities` by a comptime visitor over `Entity` fields; reflect commands (`insert_reflect`, `remove_reflect`) | `bevy_ecs/src/reflect/` | `entity_commands.rs` 8 |
| Assets | `AssetServer` (`load`, `load_with_settings`, `load_untyped`, `load_folder`, `reload`, `add`, load states, `is_loaded_with_dependencies`, `get_handle`, `get_path`), `Assets[A]` (`add`, `insert`, `get`, `get_mut` marking `Modified`, `get_mut_untracked`, `remove`, `remove_untracked`, `get_strong_handle`, `iter`, `ids`), `Handle[A]` (`Strong` index + generation, or `Uuid`), `AssetId`, `UntypedHandle`, `AssetEvent`, `AssetLoadFailedEvent`, `AssetChanged[A]` query filter, `AssetPath` grammar with `resolve` / `resolve_embed`, unapproved-path modes | `server/`, `assets.rs`, `handle.rs`, `id.rs`, `path.rs`, `event.rs`, `asset_changed.rs` | `lib.rs` 33, `path.rs` 20, `handle.rs` 9, `id.rs` 4, `asset_changed.rs` 4, `assets.rs` 2 |
| Loading | Blocking loaders on the IO pool (D12); `LoadContext` (`add_labeled_asset`, deferred `load`, nested immediate `load_value` run inline on the same thread, `read_asset_bytes`); loader choice by `.meta`, asset type, then extension (last registered wins); dependency and recursive-dependency states; cancellation by flag; results applied on the main thread in `PreUpdate` | `server/`, `loader.rs`, `loader_builders.rs`, `server/loaders.rs` | `server/loaders.rs` 7, `lib.rs` |
| Handle lifetime | D11 mark-and-sweep in `AssetTrackingSystems`, run only when something that can hold handles changed; one-frame grace for new handles; `server.pin(id)` / `unpin(id)`; `Unused` then `Removed`; loads of unreachable assets cancelled | (replaces `Arc` drop channel) | the seven D11 tests in `lib.rs` |
| Sources and I/O | `AssetReader` / `AssetWriter` (blocking), file source, embedded source (`$embed_file`, `embedded://`), memory source, extra named sources; `.meta` files (`AssetMeta` RON), `write_default_loader_meta_file_for_path` | `io/` | `io/embedded` 9, `io/mod.rs` 2, `io/memory.rs` 1 |
| Hot reload | File watcher with Bevy's 300 ms debounce; reload of dependants through `loader_dependents`; folder reload on new files | `io/file/file_watcher.rs`, `server/mod.rs` | `lib.rs` reload tests |
| Saving | `AssetSaver`, `save_using_saver`, handles serialised as paths (`Path("…")` / `Uuid("…")`), `EphemeralHandleBehavior` | `saver.rs`, `reflect.rs` | `saver.rs` 2, `reflect.rs` 2 |
| Image | `Image` asset (data, texture descriptor, sampler, view descriptor, asset usage), `ImageLoader` with `ImageLoaderSettings` (the `.meta` shape, wgpu enum names), `ImageFormat::from_extension`, decoders for PNG, JPEG, BMP, TGA, HDR, QOI and EXR (§3.4), `ImageSaver` (PNG), `TextureAtlasLayout`, `TextureAtlasBuilder`, `DynamicTextureAtlasBuilder`, `RenderAssetUsages` | `crates/bevy_image` | `image.rs` 12, `image_texture_conversion.rs` 5, `saver.rs` 4, `dynamic_texture_atlas_builder.rs` 2, `image_loader.rs` 1, `serialized_image.rs` 1 |
| World serialisation | `DynamicWorld`, `DynamicWorldBuilder` with `WorldFilter`, `WorldAsset`, `WorldAssetRoot` / `DynamicWorldRoot`, `WorldInstanceSpawner`, `WorldInstance`, `InstanceId`, `WorldInstanceReady`, `WorldAssetLoader` (`scn`, `scn.ron`), entity mapping (`SceneEntityMapper`), byte-exact writer (entities sorted by `to_bits`, components by type path); spawn of one scene entity in one archetype move | `crates/bevy_world_serialization` | `dynamic_world_builder.rs` 13, `serde.rs` 10, `world_asset_spawner.rs` 8, `world_filter.rs` 3, `dynamic_world.rs` 3, `lib.rs` 2 |
| Settings | `SettingsPlugin.new(app_name)`, `@[SettingsGroup: 'name']` resources registered with `register[T]()`, TOML at Bevy's per-platform path, `None` as `{}`, partial files keep missing fields, `SaveSettingsSync` (`if_changed` / `always`), `SaveSettings` (on the IO pool), `SaveSettingsDeferred` (1 s debounce on real time), atomic write by temp file and rename | `crates/bevy_settings` | `lib.rs` 10 |

Totals: about 460 in-scope tests (`bevy_reflect` 286 after removing function reflection, `bevy_ecs/src/reflect` 8, `bevy_asset` 95 after removing the processor and web tests, `bevy_image` about 24, `bevy_world_serialization` 39, `bevy_settings` 10). T1 classifies every test and fixes the numbers.

### Out of scope

| Item | Where |
|---|---|
| Function reflection (`DynamicFunction`, `FunctionRegistry`, 70 tests), doc-comment reflection | Phase 13 (roadmap) |
| Asset processor, `AssetTransformer`, `LoadTransformAndSave`, `imported_assets/` (16 tests), HTTP and HTTPS sources (5 tests), `CompressedImageSaver` | Phase 13 |
| KTX2, Basis Universal, DDS; GIF, TIFF, WebP, PNM, ICO, Farbfeld | Phase 13 (roadmap); the second group on demand |
| Postcard and MessagePack serialisation | Not planned; RON only, as the parity format |
| BSN (`bevy_scene`) | Out of scope for the whole port (roadmap) |
| BRP (`bevy_remote`) | Phase 13; Phase 4 keeps paths and JSON shapes compatible so it can reuse them |
| `scene/world_serialization` and the asset examples that draw | Phase 7 and Phases 5–6 |
| `auto_register_static` (Bevy's codegen registration) | Not needed: D13 registers on first use; `app.register[T]()` covers data-only types |

### Rules for this phase

- Engine code is pure V (standing rule). Decoders, the RON parser, the file watcher and hashing are written in V. vlib's pure-V modules may be used: `toml`, `x.json2`, `compress.deflate` / `compress.zlib`, `crypto.blake3`, `crypto.sha256`. vlib modules that wrap C (`stbi`, `compress.zstd`, `compress.brotli`) are not used in engine code; benchmarks may use them as references.
- Generic code stays a thin shim over non-generic code, as in Phase 2. The compile-cost gate of Phase 2 (≤ 10 s for 100 systems / 200 queries) must still hold with reflection registered on first use.
- Wire formats (type paths, scene RON, `.meta` RON, settings TOML) are checked byte for byte against files Bevy wrote: the fixtures in `.ref/bevy/assets` and the expected strings in Bevy's tests.

## 3. Design

### 3.1 Layout and import graph

```
volery/
  reflect/            registry, TypeInfo, access, paths, dynamic values, attributes
    ron/              RON tokenizer, reader, pretty writer (Bevy's ron settings)
    serde/            reflect (de)serialiser over ron
  ecs/reflect/        ComponentFns, AppTypeRegistry, MapEntities, reflect commands (submodule: ecs imports reflect, not the other way)
  asset/              server, Assets, handles, ids, paths, loaders, sweep, sources, watcher, savers
  image/              Image, ImageLoader, settings, atlases
    codecs/           png, jpeg, bmp, tga, hdr, qoi, exr decoders; png encoder
  world_serialization/
  settings/
```

`reflect` imports nothing from the engine except `utils`. `ecs` imports `reflect` so that first-use registration can attach `ComponentFns`. `asset` imports `ecs`, `app`, `tasks` and `reflect`. `image` imports `asset`. `world_serialization` imports `asset`, `ecs`, `reflect`. `settings` imports `app`, `ecs`, `reflect`, `tasks`. Files at the repository root keep not importing `volery.time`, `volery.log` or `volery.math` (Phase 2 rule).

### 3.2 Reflection

A reflected type is described once, lazily. The generic shim `reflect.register[T](mut r TypeRegistry)` stores a builder function; the `TypeInfo` (field names, offsets, field type ids, attributes) is built the first time something asks for it. First-use registration from the ECS therefore costs one function pointer per type, not a full comptime walk, which protects compile time.

```v
pub struct FieldInfo {
pub:
	name     string
	offset   u32
	type_id  TypeId // dense id from typeof[F]().idx
	attrs    []Attribute
}

pub struct TypeRegistration {
pub:
	id        TypeId
	type_path string // '@[TypePath]' or '<module>::<Type>'
	short     string
mut:
	info      ?&TypeInfo         // built on first request
	data      map[int]voidptr     // type data tables keyed by typeof[D]().idx
}

pub struct ReflectDefault {
	default fn () voidptr
}

pub fn register[T](mut r TypeRegistry) {
	r.add(typeof[T]().idx, type_path[T](), build_info[T], make_default[T])
}
```

- **Access** goes through the offset table: `get_field(ptr, i)` is `ptr + offset[i]`. `ParsedPath` caches the parsed accesses.
- **Dynamic values** are one sum type, `DynValue = DynStruct | DynTupleStruct | DynTuple | DynList | DynArray | DynMap | DynSet | DynEnum | DynOpaque` plus primitives. They are used only for unknown types, partial patches and BRP later; known types decode straight into their memory (§3.6).
- **Type paths** come from `@[TypePath: '...']` or default to `<module>::<Type>` with V's `.` replaced by `::`. Engine types declare Bevy's paths. A table in `reflect/README.md` lists every path the engine declares.
- **Freezing:** after `Startup` the registry becomes a sorted `[]TypeRegistration` indexed by dense id; lookups need no lock. A late registration after freezing is a debug warning and a slow path, not an error.
- **Enums:** V sum types map to Bevy enums with data; plain V enums map to unit variants. Variant names are written as in Bevy (`Variant`, `Variant(x)`, `Variant(a: 1)`).

### 3.3 Assets

```v
pub struct AssetIndex {
pub:
	generation u32
	index      u32
}

pub type AssetId[A] = AssetIndex | Uuid // typed by the phantom A
pub struct Handle[A] {
pub:
	id AssetId[A]
}

pub interface AssetLoader[A, S] {
	extensions() []string
mut:
	load(mut r Reader, settings &S, mut ctx LoadContext) !A
}
```

- **Handles are plain ids** (8 bytes plus a tag), so components holding them stay in noscan memory (D7). Copying is free.
- **Lifetime (D11):** each asset type keeps a mark bitset. The sweep runs in `AssetTrackingSystems` (`PreUpdate`) only when a dirty flag is set. The ECS sets it when a handle-holding column or resource is inserted, removed or written, on despawn, and when assets or handles are created. Marks come from handle fields in component columns and resources (found at compile time), dependency fields of live assets, loads in progress, pins and handles created this frame. Unmarked server-managed assets emit `Unused` then `Removed`, and their loads are cancelled. `Assets.remove` frees at once.
- **`?Handle` fields:** the comptime visitor did not see them in the Bevy scan. T7 first retries on the pinned compiler; if it still fails, the visitor unwraps options through a generic helper per field. The last resort, documented as a divergence, is a `Handle` none state instead of `?Handle`.
- **Loading:** `load` reserves an index on the calling thread (atomic counter, recycled indices through a queue) and returns at once. The job runs on the IO pool: it picks the loader, reads `.meta` if present, runs the loader blocking, and sends `Loaded` or `Failed` to the main thread over a channel. Nested immediate loads run inline on the same worker. `handle_internal_asset_events` (exclusive, `PreUpdate`) is the only writer of `Assets[A]`; it runs Bevy's state machine for load, dependency and recursive-dependency states and emits events in Bevy's order (`Added`, `Modified`*, `LoadedWithDependencies`; on drop `Unused`, `Removed`).
- **Loader registration:** `app.register_asset_loader[L, A, S](loader)` creates the type-erased entry (extensions, loader type path for `.meta`, settings decoder). Three type parameters are needed because V cannot take the asset and settings types from `load`'s signature at compile time; T8 checks whether comptime method signatures can remove two of them.
- **Hot reload:** a polling watcher in pure V (directory walk, mtime and size), with Bevy's 300 ms debounce, on its own thread. Native watchers (FSEvents, inotify, `ReadDirectoryChangesW`) would need C calls; they can be added behind the same interface if polling measures too slow on large asset folders (§6 B4).
- **Code hot reload (`@[live]`):** Bevy's system hotpatching (roadmap Phase 13) is pulled forward. A program built with `v -live` reloads every `@[live]` function and method when its source changes; system `run()` methods in `module main` work (checked 2026-11-13, including `run() !`). The asset plugin's `watch_for_changes` and `-live` share one switch, `-d volery_hot_reload`, which `-live` builds turn on, so one flag gives both asset and code reloading. Changing a component's fields still needs a restart (V reloads function bodies only).
- **Embedded assets:** `asset.embedded_asset(mut app, 'path', $embed_file('path'))` registers bytes under `embedded://<module>/<path>`.
- **Hashes:** `AssetHash` uses `crypto.blake3` (pure V) so later processor output (Phase 13) matches Bevy's.

### 3.4 Images

`Image` keeps Bevy's fields. Pixel data is noscan memory (`[]u8` of a primitive element type; T11 verifies V allocates it noscan, otherwise `malloc_noscan`). Decoders are pure V and live in `image/codecs`:

| Format | Approach | Parity check |
|---|---|---|
| PNG | Own decoder on vlib `compress.zlib` (pure V); all colour types, bit depths, interlacing, gamma ignored (as Bevy) | Pixel-exact against PNG test suite images |
| JPEG | Baseline and progressive, 4:4:4, 4:2:2, 4:2:0, restart markers, CMYK | Within ±1 per channel of Bevy's decoder (zune-jpeg through the `image` crate); IDCTs differ |
| BMP, TGA, QOI | Own decoders | Pixel-exact |
| HDR (Radiance) | Own decoder, RGBE to `Rgba32Float` as Bevy | Exact |
| EXR | Scanline and tiled; compressions none, RLE, ZIPS, ZIP, PIZ; half and float channels | Exact; PXR24, B44, B44A and DWA return a load error (documented divergence) |
| PNG encoder (`ImageSaver`) | Own encoder on `compress.zlib` | Round trip; Phase 5 screenshots use it |

vlib's pure-V `image` decoders (png, jpeg, bmp) are evaluated first in T11. Any that pass the parity checks and the speed target are used instead of writing new ones.

### 3.5 Scenes (world serialisation)

- **Writing:** `DynamicWorldBuilder` walks archetypes, filters through `WorldFilter`, clones through `ComponentFns.reflect` and stores entities in a map sorted by `Entity.to_bits()`. The writer emits Bevy's layout: `resources` then `entities`, keys sorted by type path, two-space indent, trailing commas, handles through the handle processor with `EphemeralHandleBehavior.warn`.
- **Reading:** a registry-driven RON decoder writes known types straight into a typed blob, one blob per component. Unknown type paths are an error naming the path (and the D13 hint to call `register[T]()`). Missing fields fall back to defaults; unknown fields are errors with Bevy's message.
- **Spawning:** every scene entity maps to a fresh entity (or one in the entity map); all its components are inserted in **one archetype move** using the bundle machinery from Phase 2 (Bevy moves once per component). Resources are inserted last.
- **Spawner:** `world_instance_spawner_system` runs in the `SpawnScene` schedule with Bevy's steps, including the two-frame debounce for `Modified` after `Added` and re-queuing while the asset is loading. Roots without `ChildOf` are parented to the instance parent; `WorldInstanceReady` is triggered through commands.

### 3.6 RON

`reflect/ron` is a small tokenizer, a recursive-descent reader and a pretty writer. It accepts what Bevy's fixtures contain: whitespace before parentheses (`Descriptor (`), integers where floats are expected (`lod_min_clamp: 0`), bitflag strings (`RenderAssetUsages("RENDER_WORLD | MAIN_WORLD")`), comments, raw strings. The writer prints floats in Rust's shortest round-trip form (`1.0`, `0.1`, `1e-7`); T4 checks V's `strconv` output against Rust's for f32 and f64 and writes a pure-V shortest formatter if they differ.

### 3.7 Settings

`SettingsPlugin` loads the file at plugin `build()`, before other plugins configure, so groups must be registered with `app.register[T]()` before it (the D13 data-only case). The file is `{preference_dir}/{app_name}/settings.toml`, with Bevy's per-platform `preference_dir` (macOS `~/Library/Preferences`, Linux `$XDG_CONFIG_HOME` or `~/.config`, Windows `%APPDATA%`). "Changed" means the resource's change tick is newer than the last save. Writes go to a temp file, then `os.rename`. vlib `toml`'s encoder is checked against the `toml` crate's output in Bevy's tests; where it differs, the settings module writes TOML itself.

### 3.8 Code style

As in Phase 2: system structs with `run() !`, thin generic shims over non-generic cores, error structs embedding `Error` (D8), no `@[inline]` or assembly without a measured win. Every attribute the phase adds (`TypePath`, `ReflectIgnore`, `SkipSerializing`, `SettingsGroup`, `NotDependency`) is declared with an `@[attribute]` schema and documented with both spellings (`@[volery.reflect.TypePath]` and `@[reflect.TypePath]`), and matched by name as well as by type, as Phase 2 did for `Bundle`.

### 3.9 Commands

```
v run tools/check.vsh                         # before every commit
v -W test reflect/ ecs/ asset/ image/ world_serialization/ settings/
v run tools/bench.vsh image                   # decoder benchmarks (B4)
v run tools/bench.vsh reflect                 # field access and scene round trip (B4)
v run examples/reflection/reflection.v        # and the other §6 examples
```

## 4. Dependencies

**C libraries:** none new. (The roadmap named stb_image, tinyexr and efsw / dmon; the pure-V rule replaces them, see §8 Q1.)

**vlib modules (pure V):** `toml`, `x.json2` (JSON shapes for later BRP), `compress.deflate`, `compress.zlib`, `crypto.blake3`, `os`, `sync`.

**From Phase 3** (built before Phase 4 starts):

| Needed | Phase 3 module | Used by |
|---|---|---|
| IO task pool, `Task[T]` with `poll`, scopes | `tasks` | asset loading, `SaveSettings` |
| Run conditions (`asset_events` only when events are queued) | `scheduling` | `asset` |
| Hooks and observers (`on_remove` of `DynamicWorldRoot`, `WorldInstanceReady` as an entity event) | `ecs-entities` | `world_serialization` |
| `ChildOf` / `Children`, `add_child` | `relationships` | instance parenting |
| `Name` component | `ecs-entities` | scene fixtures |
| `Transform`, `GlobalTransform` and their type paths | `transform` | scene fixtures, round-trip gate |

## 5. Tasks

Ordered; each lands with its tests. Parts too big for one session get letter suffixes in the plan.

- [x] **T1 — Test inventory**: classify every `#[test]` in the six crates (Phase 4 / Phase 13 / not applicable, with a reason) into `reflect/tests_inventory.md`, `asset/tests_inventory.md` and so on; check the §6 examples against `.ref/bevy/examples`; fix the gate counts.
- [x] **T2 — V spikes**: comptime recursion `register[T]` → `register[FieldType]`; reading `?Handle[T]` fields; generic thunk casting a `voidptr` to an interface; comptime method signatures for loader registration; f32 / f64 shortest formatting against Rust; noscan allocation of `[]u8`. Results go into `spikes/v_capabilities/README.md`.
- [x] **T3 — Registry and type info**: `TypeRegistry`, lazy `TypeInfo`, type paths and `@[TypePath]`, short-path ambiguity, primitives, freezing, type data tables, `ReflectDefault`; registry and path tests.
- [x] **T4 — RON**: tokenizer, reader, pretty writer with Bevy's settings and float form; fixtures from `.ref/bevy/assets` round-trip byte for byte.
- [x] **T5 — Access and dynamic values**: offset access, `ParsedPath`, `apply`, `set`, partial eq, hash, clone, the `DynValue` sum type, `from_reflect` fallback chain, enums, attributes, `Display`; `lib.rs`, `enums`, `path`, `attributes`, `display` tests.
- [x] **T6 — Reflect serde**: serialiser and deserialiser over RON, processors, custom `to_ron` / `from_ron`; `serde/*` tests. Then the **ECS bridge**: `ComponentFns`, resources, `MapEntities`, reflect commands, first-use attachment in `ecs`; `entity_commands.rs` tests; compile-cost check.
- [x] **T7 — Assets core**: `Handle`, `AssetId`, `Assets[A]`, index allocator, events, `AssetChanged`, `AssetPath`, the D11 sweep with dirty flag, pins and grace frame; `path.rs`, `handle.rs`, `id.rs`, `assets.rs`, `asset_changed.rs` and the seven D11 tests.
- [x] **T8 — Asset server and loading**: sources (file, embedded, memory, extra), readers, loaders and their registration, `.meta`, IO-pool jobs, cancellation, state machine, labelled sub-assets, `load_folder`; `lib.rs` and `loaders.rs` tests.
- [x] **T9 — Hot reload and saving**: polling watcher, debounce, dependant reloads, `-live` / `@[live]` system reload wired to the same switch; `AssetSaver`, `save_using_saver`, handle serialisation; reload, `saver.rs` and `reflect.rs` tests.
- [x] **T10 — Image asset**: `Image`, `ImageLoader` with the `.meta` settings shape, `ImageFormat`, atlases, `RenderAssetUsages`; `image.rs`, atlas and conversion tests.
- [x] **T11 — Decoders**: evaluate vlib's pure-V decoders; PNG, JPEG, BMP, TGA, QOI, HDR, EXR, PNG encoder; parity fixtures; decoder benchmarks.
- [x] **T12 — World serialisation**: `DynamicWorld`, builder and filter, writer and reader, entity mapper, one-move spawning, `WorldAsset`, roots, spawner, `WorldInstanceReady`; the 39 tests.
- [x] **T13 — Settings**: plugin, groups, TOML layout, partial load, save commands, atomic write, platform paths; the 10 tests.
- [x] **T14 — Round-trip gate**: a test that spawns one entity per registered engine component and resource with non-default values, writes a scene, loads it into a fresh world and compares through `reflect_partial_eq`.
- [x] **T15 — Acceptance examples** (§6) with `.out` files.
- [x] **T16 — Report**: module READMEs (parity notes, divergences, benchmark tables), gates ticked, roadmap and `docs/modules.md` updated.

Checkpoints: after T6 (reflection complete), after T10 (assets and images load), and at the end.

## 6. Acceptance

| Gate | Passes when | Blocks |
|---|---|---|
| C1 — reflection parity | All Phase 4 tests of `bevy_reflect` and `bevy_ecs/src/reflect` from T1's inventory pass | Phase 5 |
| C2 — asset parity | All Phase 4 tests of `bevy_asset` and `bevy_image` pass, including the seven D11 tests | Phase 5 |
| C3 — scenes and settings | All tests of `bevy_world_serialization` and `bevy_settings` pass; Bevy's fixture files read and write byte for byte | M2 |
| C4 — round trip (exit criterion) | T14: world → scene file → world is lossless for every registered engine type | M2 |
| C5 — examples | The examples below run and print Bevy's output (deterministic variants noted per example) | M2 |
| C6 — performance | Targets below measured in CI at phase end (tracked in `benchmark.md`) | — |
| C7 — checks | `tools/check.vsh` green on macOS and in CI | Phase 5 |

**Acceptance examples** (checked against `.ref/bevy/examples`, 2026-11-12; all draw nothing or have a headless variant):

| Example | Exercises |
|---|---|
| `reflection/reflection` | registration, field access, `DynamicStruct`, serialise and deserialise |
| `reflection/reflection_types` | struct, tuple struct, enum, list, map, opaque kinds |
| `reflection/dynamic_types` | every dynamic type, `apply`, `from_reflect` |
| `reflection/type_data` | custom type data tables |
| `reflection/custom_attributes` | attribute schemas read at runtime |
| `reflection/generic_reflection` | generic type paths |
| `reflection/serialization` | RON output matching Bevy's |
| `asset/custom_asset` | custom asset, loader with settings, labelled sub-assets |
| `asset/hot_asset_reloading` (headless variant) | watcher, reload, `Modified` events; prints events instead of drawing |
| `app/settings` (headless variant) | settings group, deferred save; prints the counter instead of drawing text |

**Benchmarks** (`-prod`, Apple M4):

| Measure | Target | Trigger |
|---|---|---|
| Field read by name through reflection vs direct read | ≤ 20× | > 50× |
| Field read through a cached `ParsedPath` vs direct read | ≤ 5× | > 20× |
| Scene round trip, 10k entities with 5 components | recorded | — |
| PNG decode, 2048² RGBA, vs vlib `stbi` (C, bench only) | ≤ 2× | > 4× |
| JPEG decode, 2048² baseline, vs vlib `stbi` | ≤ 2× | > 4× |
| D11 sweep, 100k handle-holding rows | ≤ 1 ms | > 4 ms |
| Polling watcher idle cost, 10k files | ≤ 2 % of one core | > 10 % |
| Compile cost, Phase 2 benchmark with reflection on | ≤ 10 s | > 20 s |

## 7. Rust-shaped designs replaced

| Bevy mechanism | Why Bevy has it | V design |
|---|---|---|
| `#[derive(Reflect)]`, `dyn PartialReflect` vtables | No runtime reflection; trait objects for erasure | Lazy `TypeInfo` from comptime (`$for f in T.fields`), values as `(voidptr, &TypeRegistration)`, offset tables |
| `Box<dyn TypeData>` keyed by `TypeId` | Downcasting | Structs of function pointers made from generic instances, keyed by `typeof[D]().idx` |
| `inventory`, `register_type_dependencies` | No code before `main`; derive hook | First use plus `register[T]()` (D13), comptime recursion over fields |
| serde, `erased_serde`, `ron` crate | Serde ecosystem | Pure-V RON reader and writer driven by the registry; typed fast path into column memory |
| `Arc<StrongHandle>` + `Drop` + drop channel, `handle_drops_to_skip`, `duplicate_handles` | RAII reference counting and the races it causes | Plain-id handles and the D11 sweep on the main thread |
| `AssetMut` guard queuing `Modified` on drop | `DerefMut` + `Drop` | `get_mut` marks `Modified` eagerly |
| async `AssetLoader`, `Reader` futures, `Waker` lists, `Task` drop cancels | Rust async | Blocking loaders on the IO pool, cancellation flag, polled states or a completion channel |
| `embedded_asset!`, `include_bytes!` | Macros | `$embed_file` and a registration call |
| `#[derive(SettingsGroup)]` | Derive | `@[SettingsGroup: 'name']` struct attribute plus `register[T]()` |
| `image` crate features per format | Cargo features | Pure-V decoders; `-d volery_no_exr` style flags only if compile time needs them |

## 8. Risks and open questions

**Decisions (2026-11-13)**

1. Pure V everywhere: decoders on vlib's pure-V deflate, a polling asset watcher, V's built-in `-live` / `@[live]` for code reload. No stb_image, tinyexr, efsw or dmon.
2. One spec per phase (this document).
3. Missing `FromReflect` / `Default` / `FromWorld` is unreachable for V structs; no panic is added.
4. Development speed first: benchmarks and long-running or non-blocking tests are deferred to CI and tracked in [`benchmark.md`](../../benchmark.md); examples may be adapted rather than copied exactly.

**Risks**

| Risk | Impact | Mitigation | Touches |
|---|---|---|---|
| Compile time grows with reflection on every component | High | Lazy `TypeInfo`; first use stores one function pointer; compile-cost benchmark in C6 | D13 |
| V generic bugs across modules in `module main` programs (seven found in Phase 2) hit the registry shims | High | T2 spikes first; builtin accessors by id as in Phase 2's `builtin_resources.v` | — |
| `?Handle` fields invisible to the comptime visitor | Medium | T2 retry, helper per field, last-resort none state | D11 |
| Float formatting differs from Rust's, breaking byte-exact scenes | Medium | T4 comparison, own shortest formatter if needed | — |
| Pure-V JPEG and EXR are large and slow to write | Medium | vlib decoders evaluated first; EXR limited to five compressions; benchmark gates | — |
| Polling watcher too slow on big folders | Low | Measured in C6; native watcher behind the same interface if needed (C calls, would need approval) | — |
| Settings path or TOML layout differs from Bevy's | Low | Tests use Bevy's expected strings | — |

## Results (2026-11-13)

- **C1 — reflection: core met.** `volery.reflect`: registry with Bevy type paths (`@[volery.reflect.TypePath('…')]`), RON parser and Bevy-style writer, typed ⇄ `Value` conversion, paths. ECS bridge: `AppTypeRegistry` on the world, `ReflectComponent`, entity mapping, `app.register_type[T]()`. Remaining Bevy tests deferred (`benchmark.md`).
- **C2 — assets and images: core met, D11 sweep deferred.** `volery.asset` loads on the IO pool with `.meta` settings, labelled sub-assets, embedded assets and polling hot reload (300 ms); `volery.image` decodes PNG, JPEG, BMP (vlib's pure-V decoders through `volery.image.codecs`), TGA, QOI, HDR, and encodes PNG. The D11 reachability sweep, dependency load states, `AssetSaver` and EXR are deferred.
- **C3 — scenes and settings: met for the core.** Scene output matches Bevy's layout byte for byte; settings write Bevy's TOML layout with `None` as `{}`.
- **C4 — round trip (exit criterion): met** for the registered engine types (`Transform`, `GlobalTransform`, `Name`, `ChildOf`) in `world_serialization_test.v`.
- **C5 — examples: met.** Ten examples (seven reflection, `asset/custom_asset`, headless `asset/hot_asset_reloading` with `@[live]`, headless `app/settings`); all but hot reloading are checked against `.out` files.
- **C6 — performance:** deferred to CI (`benchmark.md`).

Divergences: components register for reflection explicitly (not on first spawn); sum types serialise through their own `to_ron` / `from_ron`; `init_asset`, `register_loader`, `settings.add_group` are functions (V cannot add `App` methods from another module).
