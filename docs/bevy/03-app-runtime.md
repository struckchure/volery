# Bevy 0.20.1 reference: app and runtime crates

> **Status:** research notes · 2026-11-08 · source: `.ref/bevy` (workspace `version = "0.20.1"`).
> **Crates covered:** `bevy_app`, `bevy_internal` + root `Cargo.toml`, `bevy_tasks`, `bevy_time`, `bevy_state`, `bevy_transform`, `bevy_extract`, `bevy_diagnostic`, `bevy_log`, `bevy_settings`, `bevy_platform`, `bevy_utils`, and `bevy_derive`/`bevy_macro_utils` (catalogue only).
> **Citations:** `crates/<crate>/src/<file>:<line>`. Root files are cited as `Cargo.toml:<line>` and `examples/...`.
> **V claims:** "(verified)" means checked with V 0.5.2 by a throwaway program in `/tmp/volery-vcheck-{app,tasks,time,runtime}/`. "(unverified)" means not checked.
> **`_release-content/`:** these are draft notes for the current cycle. Several mention "Bevy 0.xx", but the code they describe (for example `bevy_extract` and panic catching) is already in the 0.20.1 tree. They are cited only where the code agrees.

## 0. Headline findings

1. **`bevy_extract` is a real 0.20 crate and the spec does not list it.** Main→sub-world sync and extraction are now generic over `AppLabel` (`SubEntity<L>`, `SyncToSubWorld<L>`, `ExtractPlugin<L>`). One component can be extracted into several sub-apps. `bevy_render` keeps the old names only as aliases with `L = RenderApp` (`crates/bevy_render/src/lib.rs:45-111`). Volery needs a `volery.pkg.extract` module that sits below `render`.
2. **The spec's schedule list is incomplete.**
   - `StateTransition` also runs **once before `PreStartup`** (`crates/bevy_state/src/app.rs:335-336`).
   - `message_update_system` runs in `First` (`crates/bevy_app/src/sub_app.rs:93-100`).
   - `TimePlugin` changes the update policy so message buffers swap only after a `FixedUpdate` has run (`crates/bevy_time/src/lib.rs:66-105`).
   - `Main`, `FixedMain` and `RunFixedMainLoop` are ordinary single-threaded schedules that iterate a mutable `MainScheduleOrder` resource (`crates/bevy_app/src/main_schedule.rs:214-345`).
3. **The task layer is async only because of Rust.**
   - The ECS executor calls `scope_with_executor(false, main_thread_executor)` (`crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:274`). The main thread therefore runs only main-thread work, never compute tasks.
   - Every other use (par_iter, transform propagation, sysinfo, settings save) is either "fork-join with the caller helping" or "a long job polled per frame".
   - Both shapes map onto a persistent V worker pool with an atomic batch claim and a worker index. No futures are needed (D12).
4. **Panics.** Bevy 0.20 catches panics in systems, conditions and observers and turns them into errors (`multi_threaded.rs:803-867`, `single_threaded.rs:282,304`). The fallback handler `panic` resumes unwinding (`crates/bevy_ecs/src/error/handler.rs:155`). `App` also `catch_unwind`s plugin builds, but only to restore `plugin_build_depth` (`crates/bevy_app/src/app.rs:524-565`). V cannot catch panics, so the roadmap's D8 ("panics fatal") is the only workable choice. The spec's ECS section still promises panic-to-error and must be corrected.
5. **Several "features" are Rust plumbing that V removes outright:**
   - `Plugins<Marker>` tuple impls (0..15)
   - `StateSet` tuple impls (1..15)
   - `PluginGroupBuilder` keyed by `TypeId`
   - the `HokeyPokey` swap in `finish`/`cleanup`
   - `MainWorld` + `ScratchMainWorld` `mem::replace`
   - ~230 lines of `unsafe impl WorldQuery` for `MainEntity`
   - `SystemHandle` despawn-on-`Drop`

   V's ordered `map` also fixes two nondeterminisms: sub-app update order (`HashMap`) and LogDiagnostics output order.
6. **The roadmap's assumptions about settings are wrong.**
   - `bevy_settings` is opt-in. It is not part of `DefaultPlugins`.
   - It never autosaves. Saves are explicit or debounced commands.
   - It loads at **plugin build** time, from TOML, by scanning the type registry. "Register on first use" (D13) is too late for it.

---

## 1. bevy_app

### 1.1 Purpose and public surface
- **`App`** (`crates/bevy_app/src/app.rs:85-89`) holds `sub_apps: SubApps`, `runner: Box<dyn FnOnce(App)->AppExit>` and `fallback_error_handler: Option<ErrorHandler>`.
  - `App::new()` = `Default` (`:108-134`). It sets `main.update_schedule = Main` and inits `AppTypeRegistry` (pre-filled with derived types under `reflect_auto_register`). It also adds `MainSchedulePlugin`, adds `despawn_unused_registered_systems` in `Last`, and calls `add_message::<AppExit>()`.
  - `App::empty()` (`:146`) has no schedules.
  - Builder methods forward to the main `SubApp`:
    - `add_systems`, `configure_sets`, `add_message`
    - `insert_resource` / `init_resource` / `insert_non_send` / `init_non_send`
    - `register_type*`, `register_required_components*`, `register_disabling_component`
    - `add_schedule` / `init_schedule` / `edit_schedule` / `configure_schedules`
    - `allow_ambiguous_*`, `ignore_ambiguity`, `add_observer`
    - `set_error_handler` (`:1493`). It asserts it is called at most once and inserts `FallbackErrorHandler` into **every** sub-app world.
  - Sub-app access: `sub_app(_mut)` (panics if absent, `:1205,1217`), `get_sub_app(_mut)`, `insert_sub_app` (`:1235`), `remove_sub_app`, `update_sub_app_by_label`.
- **`AppExit`** (`:1550`) = `Success | Error(NonZero<u8>)`. The niche keeps it at 1 byte (test `app_exit_size` `:2009`). It also has `error()`, `from_code(0)=Success`, and `Termination` → process exit code (`:1598`). The `OnAppExitSystems` set is at `:1532`.
- **`SubApp`** (`crates/bevy_app/src/sub_app.rs:66`) holds:
  - `world`
  - `plugin_registry: Vec<Box<dyn Plugin>>`, `plugin_names: HashSet<String>`, `plugin_build_depth`, `plugins_state`
  - `update_schedule: Option<label>`
  - `extract: Option<Box<dyn FnMut(&mut World,&mut World)+Send>>`
- **`SubApps`** (`:565`) = `{ main: SubApp, sub_apps: HashMap<InternedAppLabel, SubApp> }`.
- **`Plugin`** (`crates/bevy_app/src/plugin.rs:57-93`) has `build` (required), plus `ready → true`, `finish`, `cleanup`, `name → type_name`, `is_unique → true`. There is a blanket impl for `Fn(&mut App)` (`:96`). `PluginsState` is `Adding < Ready < Finished < Cleaned` and is `Ord` (`:104`). `Plugins<Marker>` covers a plugin, a group, or tuples of 0..15 (`:126-195`).
- **`PluginGroup`** (`crates/bevy_app/src/plugin_group.rs:253`) has `build() -> PluginGroupBuilder`, `name()` and `set()`. The `plugin_group!` macro (`:120-250`) generates the struct and its `build`. Each entry is checked for `Default` at compile time, can be `#[cfg]`-gated, and can be a nested `#[plugin_group]`, an `@fn` function plugin, or `#[doc(hidden)]`.
- **Main schedules** (`crates/bevy_app/src/main_schedule.rs`):
  - Labels: `Main`, `PreStartup`, `Startup`, `PostStartup`, `First`, `PreUpdate`, `RunFixedMainLoop`, `FixedMain`, `FixedFirst`, `FixedPreUpdate`, `FixedUpdate`, `FixedPostUpdate`, `FixedLast`, `Update`, `SpawnScene`, `PostUpdate`, `Last` (`:57-196`).
  - Sets: `RunFixedMainLoopSystems::{BeforeFixedMainLoop, FixedMainLoop, AfterFixedMainLoop}` (`:414`), `AnimationSystems` (`:200`), `SceneSpawnerSystems` (`:204`), `TransformGizmoRenderStep` (`:500`).
  - Resources: `MainScheduleOrder` (`:214`) and `FixedMainScheduleOrder` (`:350`).
- **Built-in plugins:**
  - `ScheduleRunnerPlugin` (`schedule_runner.rs`), `PanicHandlerPlugin` (`panic_handler.rs`), `TerminalCtrlCHandlerPlugin` (`terminal_ctrl_c_handler.rs`), `TaskPoolPlugin` (`task_pool_plugin.rs`)
  - `ValidateParentHasComponentPlugin<C>` (`hierarchy.rs:24`), `HierarchyPropagatePlugin<C,F,R>` (`propagate.rs:44`), `HotPatchPlugin` (`hotpatch.rs`, feature `hotpatching`)

### 1.2 Internals
- **Frame** (`SubApps::update`, `sub_app.rs:575-602`):
  1. `main.run_default_schedule()` runs `Main`.
  2. For each sub-app, in `HashMap` order: `sub.extract(&mut main.world)`, then `sub.update()`. `sub.update()` runs its schedule and then calls `clear_trackers`.
  3. Finally `main.world.clear_trackers()`.

  Main's trackers are cleared **after** extraction, so extract functions still see this frame's change ticks and removals. Test: `test_extract_sees_changes` (`app.rs:1934`).
- **`Main::run_main`** (`main_schedule.rs:290-305`) is an exclusive system with a `Local<bool>`. On its first run it runs `startup_labels` in order. On every run it runs `labels` in order. It uses `try_run_schedule`, so missing schedules are skipped silently. It holds the order resource through `resource_scope`, so a schedule cannot edit `MainScheduleOrder` while it runs.
  - Default `labels`: `[First, PreUpdate, RunFixedMainLoop, Update, SpawnScene, PostUpdate, Last]` (`:221-235`).
  - Default `startup_labels`: `[PreStartup, Startup, PostStartup]`.
  - `insert_after`/`insert_before`/`insert_startup_*` panic if the anchor is missing (`:240-285`).
  - `FixedMain::run_fixed_main` iterates `FixedMainScheduleOrder` the same way (`:393`).
- **`MainSchedulePlugin`** (`:309-345`) gives `Main`, `FixedMain` and `RunFixedMainLoop` a `SingleThreadedExecutor`. It chains the three `RunFixedMainLoopSystems` sets and configures `TransformGizmoRenderStep` in `PostUpdate`. That set is a gizmo concern defined in `bevy_app` only so other crates can order against it. With `bevy_debug_stepping` it also adds `Stepping::begin_frame` before `run_main`.
- **Plugin lifecycle** (`app.rs:233-300`, `524-565`, `642-655`):
  1. `add_plugins` panics once the app state is `Finished` or `Cleaned`.
  2. `add_boxed_plugin`:
     - Rejects a duplicate when `is_unique()` and the name was already seen.
     - Pushes a `PlaceholderPlugin` to reserve the slot. Plugins added during `build` therefore land **after** it, in insertion order.
     - Increments `plugin_build_depth`, runs `build` under `catch_unwind`, records the name, decrements the depth, then calls `resume_unwind` if the build panicked.
     - The name is recorded **after** build, so `is_plugin_added::<Self>()` is false inside your own `build` (test `plugin_should_not_be_added_during_build_time`, `:2046`).
     - Finally the placeholder is replaced with the real plugin.
  3. `update()`/`run()` panic while any plugin is building (`:158,185`).
  4. `plugins_state()` polls `ready(&App)` on every main plugin while the state is `Adding`. Main-app plugins see the whole `App`, sub-app plugins see a temporary `App` built by `run_as_app` (`sub_app.rs:122`, which `mem::swap`s self into an `App::empty()`). The overall state is the minimum across sub-apps.
  5. `finish()` and `cleanup()` loop over the registry by index. Each plugin is swapped out for a boxed ZST `HokeyPokey` so the plugin can take `&mut App` (`:261-298`). Plugins may add plugins in `finish` (test `test_adding_plugin_works_during_finish`, `:1770`).
- **`App::run`** (`:185-196`) panics while building. It `mem::replace`s the runner with `run_once` and `self` with `App::empty()`, then calls `runner(app)`. Ownership moves into the runner because winit-style runners may never return.
- **`run_once`** (`:1516-1527`) spins on `plugins_state()==Adding`, ticking main-thread task pools. It then calls `finish`, `cleanup`, one `update`, and returns `should_exit().unwrap_or(Success)`.
- **`should_exit`** (`:1406-1420`) reads every `AppExit` message with a fresh cursor. The first `Error` wins, otherwise `Success`; with no messages it returns `None`. Test: `runner_returns_correct_exit_code` (`:1960`) writes Success, 4 and 73, and expects 4.
- **`ScheduleRunnerPlugin`** (`schedule_runner.rs:74-170`):
  - The runner waits for `ready`, then calls `finish` and `cleanup` unless already `Cleaned`.
  - `RunMode::Once` runs one update.
  - `RunMode::Loop{wait}` times each `update`. If `wait` is set it sleeps `wait − exe_time`; otherwise it spins.
  - **The default is `Loop{wait: None}`, a busy loop.**
  - On web it reschedules itself with `setTimeout` (1 ms "asap") and returns `AppExit::Success` immediately (`:118-158`).
- **`SubApp::default`** (`sub_app.rs:93-110`) adds `message_update_system` to `First`, in `MessageUpdateSystems`, gated by `message_update_condition`. Every sub-app world therefore double-buffers its messages.
- **`PanicHandlerPlugin`** (`panic_handler.rs:41-64`) installs a hook once per process (`static Once`):
  - Web: `console_error_panic_hook`.
  - With feature `error_panic_hook`: it wraps the existing hook with `bevy_error_panic_hook` (`crates/bevy_ecs/src/error/bevy_error.rs:604`), which skips the second backtrace when a `BevyError` already printed one.
  - `bevy_internal` turns off `bevy_app`'s default features, but crates such as `bevy_winit` and `bevy_text` depend on `bevy_app` with defaults. Cargo feature unification therefore enables the hook in normal builds.
- **`TerminalCtrlCHandlerPlugin`** (`terminal_ctrl_c_handler.rs:13-104`) uses process statics `SHOULD_EXIT: AtomicU8` and `ON_EXIT_HANDLERS: Mutex<Vec<Box<dyn Fn>>>`.
  - The first Ctrl+C runs the registered handlers and sets the flag. The `exit_on_flag` system in `Update` then writes `AppExit::from_code(130)`.
  - A second Ctrl+C calls `process::exit(130)`.
  - If a handler is already installed it logs at info level and does not panic.
- **`TaskPoolPlugin`** (`task_pool_plugin.rs`) is covered in §3.2.
- **`ValidateParentHasComponentPlugin<C>`** (`hierarchy.rs:24-137`) has an observer on `Insert<C>`: if the parent lacks `C`, it writes a message. A system in `Last` then re-checks and logs `warning[B0004]`. `TransformPlugin` uses it with `C = GlobalTransform`.
- **`HierarchyPropagatePlugin<C, F=(), R=ChildOf>`** (`propagate.rs:44-375`) copies a value down a relationship tree. It uses:
  - `Propagate<C>` (source), `Inherited<C>` (cache), `PropagateOver<C>` (skip this node but keep going), `PropagateStop<C>` (do not descend).
  - Four chained systems: `update_source → update_removed_limit → propagate_inherited → propagate_output`.
  - Two observers: `On<Insert<R>>` and `On<Remove<R>>`.
  - `propagate_inherited` does a DFS using `Local<Vec>`. It skips nodes whose `Inherited` already equals the new value.
  - All writes go through `Commands::try_insert`, so the values become visible after the next sync point.
- **`HotPatchPlugin`** (`hotpatch.rs:25-60`): subsecond (dioxus devtools) notifies a bounded(1) crossbeam channel. A system in `Last` turns that into a `HotPatched` message and marks `HotPatchChanges` changed. With `reflect_auto_register`, a `First` system re-registers derived types.

### 1.3 Hot paths
`App` does almost nothing per frame:
- one `Main` run that dispatches about 7 schedules by label lookup
- one `Messages` swap per message type
- one `clear_trackers` per world
- `should_exit` per runner tick, which is a cursor read

The cost that matters is schedule lookup by interned label (`Schedules` is a `HashMap<InternedScheduleLabel, Schedule>`).

### 1.4 Rust-shaped mechanisms → V
| Mechanism | Why Rust needs it | V design | Confidence |
|---|---|---|---|
| `Plugin` trait with default methods + `Downcast` | Default trait methods; `dyn Any` downcasting for `get_added_plugins` | `interface Plugin { build(mut app App) }`. `app.add_plugins[T](p T)` reads `$for m in T.methods` at compile time and stores closures only for the `ready`/`finish`/`cleanup` methods `T` actually has (verified: a plugin with `finish` got a stored closure, one without did not). Name = `typeof[T]().name`, which is module-qualified for non-`main` types (verified: `os.File`, `Gen[int]`). Use `is_unique` via the same method check. `get_added_plugins[T]` filters the registry with `p is T` | High |
| `impl Plugin for Fn(&mut App)` | Blanket impl | `app.add_plugin_fn(name string, f fn (mut App))` | High |
| `Plugins<Marker>` tuples 0..15, `PluginsTupleMarker` | No variadics | `add_plugins` takes a single plugin. Use repeated calls or `add_plugins_many([]Plugin{...})` for build-only plugins | High |
| `PluginGroupBuilder` keyed by `TypeId`, `try_*` returning `Err((Self, T))` | No reflection on values; ownership return on failure | `PluginGroupBuilder { order []string, entries map[string]PluginEntry }` keyed by type name. Generic `set[T]`, `disable[T]`, `add_before[Target, T]`. `try_*` return `!PluginGroupBuilder` | High |
| `plugin_group!` macro + `const fn check_default` | No struct-literal codegen, cfg per entry | A plain `fn (g DefaultPlugins) build() PluginGroupBuilder` with `$if volery_x ? {}` around entries. V struct defaults make `check_default` unnecessary | High |
| `HokeyPokey` swap, `run_as_app` `mem::swap`, `resource_scope` | Cannot hold `&mut plugin` and `&mut App` at once | Loop directly: `for p in app.plugins { p.finish(mut app) }`. Sub-app plugins receive `mut SubApp`, or an `App` view holding a pointer to it | High |
| `App::run` `mem::replace(self, App::empty())` + `FnOnce` runner | Move semantics for runners that never return | `fn (mut app App) run() AppExit { return app.runner(mut app) }`, with runner `fn (mut app App) AppExit`. The GC keeps `app` alive | High |
| `catch_unwind` around `build` | Restore `plugin_build_depth` before re-panicking | Not possible and not needed: V panics are fatal (D8) | High |
| `AppExit(NonZero<u8>)` + `Termination` | Niche optimisation; `main` return trait | `enum`-like struct `AppExit { code u8 }` with `is_success()`. `exit(int(code))` (verified that `exit(3)` gives status 3 and that `at_exit` handlers run) | High |
| `AppLabel` derive + `Interned<dyn AppLabel>` | Hashable trait objects as keys | Label = `string`, or an `int` id from `typeof[T]().idx` mapped densely. Sub-apps in an ordered `map[string]SubApp` (V maps keep insertion order, verified), so update order is deterministic | High |
| `ExtractFn = Box<dyn FnMut + Send>` | Boxed closure | `extract ?fn (mut main World, mut sub World)` field | High |
| `static` `SHOULD_EXIT`/`Mutex<Vec<Box<dyn Fn>>>` for Ctrl+C | No safe mutable globals | `os.signal_opt(.int, handler)` (the call succeeded in the check; the handler did not fire because no signal was sent). The handler only sets a `stdatomic` flag in a module-level `__global` (needs `-enable-globals`) or a `shared` struct. A system writes `AppExit{130}` | Medium |
| `std::panic::set_hook` + `Once` | Panic hook API | Not needed. V prints a backtrace on panic. Offer `-d volery_panic_abort_quiet` only if wanted | High |
| `#[track_caller]` | Caller location in panics | V `@FILE`/`@LINE` at call sites. Usually not worth it | Medium |
| subsecond `HotPatchPlugin` | Rust has no live reload | V `-live` + `@[live]` system bodies. `HotPatched` message from a file-watch callback (unverified hook API) | Medium |

### 1.5 V-way optimisation opportunities
- Resolve schedule labels once. `MainScheduleOrder.labels` becomes `[]int` schedule indices, rebuilt when the order is edited. `run_main` then indexes a flat `[]Schedule` with no hashing.
- `Main`, `FixedMain` and `RunFixedMainLoop` need no executor. They are plain loops in `run_main`. Keep the schedule objects anyway so users can add systems to them (parity).
- `ScheduleRunnerPlugin` in `Loop{wait:None}` busy-spins in Bevy. Keep that for parity, but document `run_loop(16ms)` for headless tests.

### 1.6 Parity-critical behaviour and tests to port
- **Order and timing:**
  - Startup labels run inside the **first** `Main` run, before `First`.
  - Sub-app extract runs after the main schedule and before main's `clear_trackers`.
  - Plugins added inside `build` come after the parent in the registry.
  - `finish` and `cleanup` run in registry order: main first, then sub-apps.
- **Panics (programmer errors):**
  - duplicate unique plugin (message includes the group name when added through a group, `plugin_group.rs:576`)
  - `add_plugins` after `finish`
  - `update`/`run` while building
  - missing sub-app in `sub_app()`
  - missing anchor in `insert_after`
  - `set_error_handler` called twice
  - `PluginGroupBuilder::set`/`add_before`/`enable`/`disable` on an absent plugin
- **Group semantics:**
  - Re-`add` of a plugin already in a group moves it to the new position and warns if the replaced entry was enabled (`plugin_group.rs:332-360`).
  - `add_group` upserts in the subgroup's order.
  - `finish` skips disabled entries.
- **Tests worth porting:**
  - `app.rs`: `can_add_two_plugins` :1693, `cant_add_twice_the_same_plugin` :1699, `can_add_twice_the_same_plugin_with_different_type_param` :1704, `can_add_twice_the_same_plugin_not_unique` :1709, `cant_call_app_run_from_plugin_build` :1715, `add_systems_should_create_schedule_if_it_does_not_exist` :1744, `test_is_plugin_added_works_during_finish` :1754, `test_get_added_plugins_works_during_finish_and_cleanup` :1762, `test_adding_plugin_works_during_finish` :1770, `test_update_clears_trackers_once` :1905, `test_extract_sees_changes` :1934, `runner_returns_correct_exit_code` :1960, `regression_test_10385` :1979 (a custom runner inserts a resource before `update`), `plugin_should_not_be_added_during_build_time` :2046, `events_should_be_updated_once_per_update` :2058.
  - `sub_app.rs`: `sub_app_add_message_schedules_update_system` :615.
  - `plugin_group.rs`: tests at :649-1000 (`basic_ordering`, `add_before`/`add_after` and their `_nonexistent` variants, `add_overwrite`, `readd*`, `add_conflicting_subgroup`, `construct_nested_plugin_groups*`).
  - `propagate.rs`: 18 tests at :383-960 (`test_reparent_respects_stop`, `test_intermediate_override`, `test_filter`, …).
- **Do not port:** `auto_despawn_unused_registered_systems` (`app.rs:2095`) depends on `SystemHandle`'s `Drop`. V needs an explicit `handle.release()`, or a sweep of handles nobody references, in the same way as D11.

---

## 2. bevy_internal, `src/`, root `Cargo.toml`: DefaultPlugins and features

### 2.1 Composition
- **`DefaultPlugins`** (`crates/bevy_internal/src/default_plugins.rs:3-106`), in this order:
  `PanicHandlerPlugin`, `LogPlugin`*, `TaskPoolPlugin`, `FrameCountPlugin`, `TimePlugin`, `TransformPlugin`, `DiagnosticsPlugin`, `InputPlugin`, `InputFocusPlugin`* + `InputDispatchPlugin`*, **`ScheduleRunnerPlugin` only when `bevy_window` is off**, `WindowPlugin`* + `AccessibilityPlugin`*, `TerminalCtrlCHandlerPlugin` (std, unix/windows), `WebAssetPlugin` (http/https; must precede `AssetPlugin`), `AssetPlugin`*, `WorldSerializationPlugin`*, `ScenePlugin`*, `WinitPlugin`* (after `AssetPlugin` because of custom cursors), `DlssInitPlugin`, `RenderPlugin`*, `ImagePlugin`* (after the renderer, so it knows the compressed formats), `MeshPlugin`*, `CameraPlugin`*, `LightPlugin`*, `PipelinedRenderingPlugin` (render + `multi_threaded` + not wasm), `CorePipelinePlugin`*, `PostProcessPlugin`*, `AntiAliasPlugin`*, `SpritePlugin`*, `SpriteRenderPlugin`*, `ClipboardPlugin`*, `TextPlugin`*, `UiPlugin`*, `UiRenderPlugin`*, `GltfPlugin`*, `PbrPlugin`*, `AudioPlugin`*, `GilrsPlugin`*, `AnimationPlugin`*, `GizmoPlugin`*, `GizmoRenderPlugin`*, `StatesPlugin`*, `CiTestingPlugin`, `RenderDebugOverlayPlugin`, `HotPatchPlugin`, group `UiWidgetsPlugins`*, group `DefaultPickingPlugins`*, and the hidden `IgnoreAmbiguitiesPlugin` (`:116-159`, which ignores two known ambiguities).
  - `*` = gated on the crate feature of the same name.
  - `StatesPlugin` is **near the end**. It still works because it only edits `MainScheduleOrder`.
- **`MinimalPlugins`** (`:161-190`): `TaskPoolPlugin`, `FrameCountPlugin`, `TimePlugin`, `ScheduleRunnerPlugin`, `CiTestingPlugin`*. It has no log, no transform, no states and no diagnostics store.
- **Always-on dependencies of `bevy_internal`:** `app, derive, diagnostic, ecs, input, math, shape, platform, ptr, reflect, tasks, time, transform, utils`. `bevy_log`, `bevy_state`, `bevy_extract` and `bevy_settings` are optional (`crates/bevy_internal/Cargo.toml:510-600`). `bevy_shape` and `bevy_curve` are 0.20 splits from `bevy_math` (`_release-content/migration-guides/bevy_shape.md`, `bevy_curve.md`) and are missing from the spec's crate map.
- **`bevy::prelude`** (`crates/bevy_internal/src/prelude.rs`) re-exports each crate's prelude behind its feature.

### 2.2 Default feature set (root `Cargo.toml:135-240`)
`default = ["2d", "3d", "ui", "audio"]` expands to:
- `default_app`: `async_executor`, `bevy_asset`, `bevy_log`, `bevy_state`, `reflect_auto_register`
- `default_platform`: `std`, `bevy_gilrs`, `bevy_winit`, `bevy_clipboard`, `default_font`, `multi_threaded`, `webgl2`, `x11`, `wayland`, `custom_cursor`, `sysinfo_plugin`
- `common_api`: animation, camera, color, curve, gizmos, image, mesh, shader, material, text, window, `hdr`, `png`
- `2d_bevy_render` / `3d_bevy_render`: render, core_pipeline, post_process, sprite(_render), gizmos_render, anti_alias, gltf, pbr, light, mikktspace, `ktx2`, `zstd_rust`, `tonemapping_luts`, `smaa_luts`, morph, `gltf_animation`
- `ui`: `ui_api`, `ui_bevy_render`, `bevy_ui_widgets`, `bevy_input_focus`
- `scene`: `bevy_world_serialization`, `bevy_scene`
- `picking`: mesh, sprite, ui
- `audio`: `bevy_audio`, `vorbis`

**Not default:** `trace`, `trace_chrome`, `trace_tracy`, `detailed_trace`, `bevy_debug_stepping`, `debug`, `dev`, `track_location`, `hotpatching`, `bevy_settings`, `bevy_remote`, `bevy_dev_tools`, `bevy_ci_testing`, `file_watcher`, `asset_processor`, `webgpu`, `system_font_discovery`.

`multi_threaded` (`crates/bevy_internal/Cargo.toml:141-148`) forwards to asset, ecs, render, tasks and transform.

### 2.3 Cargo features in this area → V `-d` flags
`$if x ?` only tests whether a flag is present (verified). Valued flags work through `$d('name', default)` (verified: `-d volery_max_fixed_steps=16`). Features that are on by default therefore need **negative** flags.

| Bevy feature | Default? | V flag | Notes |
|---|---|---|---|
| `multi_threaded` (tasks, ecs, transform, render, asset) | on | `-d volery_single_threaded` | Selects the inline task pool, serial transform propagation and the single-threaded executor. Forced on for web |
| `async_executor`, `async-io`, `futures-lite`, `std`, `libm`, `critical-section`, `alloc` | on/off | dropped | Rust executor and `no_std` plumbing. `-freestanding` only in Phase 14 |
| `web` | off | `$if emscripten ?` / `wasm32` (exact comptime name unverified) | Runner uses `emscripten_set_main_loop`-style callbacks, single-threaded pool |
| `trace` | off | `-d volery_trace` | Spans around plugin build, schedules, systems, extract |
| `trace_chrome` / `trace_tracy` / `trace_tracy_memory` | off | `-d volery_trace_chrome`, `-d volery_trace_tracy` | Phase 13 |
| `detailed_trace` | off | `-d volery_trace_detailed` | |
| `bevy_debug_stepping` | off | `-d volery_stepping` | Adds `Stepping::begin_frame` before `run_main` |
| `debug` (type names in `DebugName`) | off | always on | V type names are static strings |
| `track_location` | off | `-d volery_track_location` | `@FILE`/`@LINE` capture |
| `error_panic_hook` | on (via unification) | dropped | No panic hooks in V |
| `sysinfo_plugin` | on | `-d volery_no_sysinfo` | |
| `bevy_state`, `bevy_log` | on | always compiled into `volery.defaults` | V compiles only imported modules, so a user who skips `DefaultPlugins` pays nothing |
| `bevy_settings` | off | none (opt-in by importing `volery.pkg.settings`) | |
| `bevy_window` (switches ScheduleRunner on/off in DefaultPlugins) | on | `-d volery_headless` | Lets `app/headless` use DefaultPlugins with the schedule runner |
| `hotpatching` | off | V `-live` | |
| `reflect_auto_register` | on | D13 | |

---

## 3. bevy_tasks (+ `bevy_app::TaskPoolPlugin`)

### 3.1 Purpose and public surface
- `TaskPool`, `TaskPoolBuilder`, `Scope`, `ThreadExecutor` (multi-threaded only), and `Task<T>` re-exported from `async_task` (`crates/bevy_tasks/src/lib.rs:72-120`).
- Global pools `ComputeTaskPool`, `AsyncComputeTaskPool`, `IoTaskPool`, held in `OnceLock` statics with `get_or_init`/`try_get`/`get` (`usages.rs:5-76`). `get` panics if the pool was never initialised.
- `ParallelSlice(Mut)::par_chunk_map`/`par_splat_map` (`slice.rs:37,84,140,190`), `ParallelIterator` (`iter/mod.rs:15`), `block_on`, `available_parallelism()` (minimum 1, `lib.rs:128`), `tick_global_task_pools_on_main_thread` (`usages.rs:86-107`), `futures::check_ready`/`now_or_never`.
- Crate features: `default = [async_executor, futures-lite]`, plus `multi_threaded`, `async-io`. On wasm it depends on `web-task`. The `multi_threaded` cfg alias is `all(not(wasm32), feature)` (`lib.rs:21`), so **web is always single-threaded**.

### 3.2 Internals
- **Executor:** `async_executor::Executor` (smol: a global queue plus per-thread local queues with stealing) or, for `no_std`, a vendored `edge_executor` with a fixed queue of 64 (`executor.rs:17-25`, `edge_executor.rs:444`).
- **Pool:** `new_internal` (`task_pool.rs:160-215`) spawns N named threads (`"<name> (i)"`). Each runs `block_on(ex.run(tick_forever.or(shutdown_rx.recv())))` inside a `catch_unwind` restart loop, so a panicking task does not kill its worker. The thread-locals `LOCAL_EXECUTOR` (for `spawn_local`) and `THREAD_EXECUTOR` are at `:145-150`. `Drop` closes the shutdown channel and joins the threads (`:616`).
- **`spawn`** (`:566`) returns `Task<T>`. Dropping the task cancels it. `detach()` lets it finish unobserved. It runs whether or not anyone polls it.
- **`scope_with_executor_inner`** (`:368-470`):
  1. Lifetimes are `transmute`d to `'env`.
  2. Spawned tasks go into a `ConcurrentQueue`.
  3. `f(&scope)` runs synchronously. If it spawned nothing, the function returns `vec![]` without blocking (`:417`).
  4. Otherwise it calls `block_on(get_results.or(execute_forever))`. `get_results` awaits tasks in **spawn order**, and a task's panic is re-raised with `resume_unwind` (`:427`). While waiting, the caller ticks the scope executor, the external executor (if different, `:442`), and the global executor when `tick_task_pool_executor || threads == 0` (`:436`).
  - Spawn targets: `Scope::spawn` (pool, `:653`), `spawn_on_scope` (the thread that called `scope`, `:669`), `spawn_on_external` (main thread, `:686`).
  - Nested scopes work only because a blocked worker keeps executing other work (`test_nested_scopes`, `:958`).
- **`ThreadExecutor`** (`thread_executor.rs:44-90`): any thread can spawn onto it, but only the creating thread can tick it. It is used as the `MainThreadExecutor` for systems that must run on the main thread (`NonSend`).
- **Single-threaded pool** (`single_threaded_task_pool.rs`):
  - Builder setters do nothing and `thread_num()` returns 1.
  - `scope` runs a fresh `LocalExecutor` until a pending counter reaches zero. Results go into index slots, so they keep spawn order (`:111-180`, `:315`).
  - `spawn` on web goes to `web_task::spawn_local`, which is cancellable. Elsewhere it runs eagerly with `while try_tick()` (`:188`).
- **`TaskPoolPlugin`** (`crates/bevy_app/src/task_pool_plugin.rs`) splits threads with `TaskPoolOptions` (`:114-142`):
  - total = `available_parallelism` clamped to `[min_total=1, max_total=∞]`
  - IO: 25%, min 1, max 4
  - AsyncCompute: 25%, min 1, max 4
  - Compute: gets the rest (`percent 1.0`, min 1)

  Each pool gets `round(total·pct)`, capped by what remains, then clamped to its min/max (`get_number_of_threads`, `:73`). That gives 8 cores → 2/2/4, 4 → 1/1/2, and **2 → 1/1/1 (oversubscribed, intended)**. The main thread is not counted. Pools are created with `get_or_init`, so a pool the user made earlier wins. On non-web targets the plugin adds `tick_global_task_pools` in `Last` with a `NonSendMarker` (`:18,38`), which runs up to 100 `try_tick`s per pool per frame. `with_num_threads(n)` is at `:152`.
- **ECS `par_iter` batching** (`crates/bevy_ecs/src/batching.rs`, `query/par_iter.rs:106-156`, `query/state.rs:1638-1714`):
  - `batch = div_ceil(largest_matched_storage, threads × batches_per_thread)`, clamped to the limits.
  - Storages at least one batch long are split into batch-sized tasks. Smaller ones are merged into an `ArrayVec<_,128>` that is flushed as one task once it reaches `batch` items.
  - With `threads <= 1` it iterates sequentially.

### 3.3 Hot paths and how Bevy makes them fast
- Scope spawn and join run every frame in the executor and in every `par_iter`.
- The waiting thread helps instead of sleeping. A scope with nothing spawned returns at once.
- Small storages are merged to amortise per-task overhead. Batches are sized so each thread gets about one.
- `bevy_utils::Parallel<T>` (thread-local scratch) and `BufferedChannel` (1024-item chunks, recycled `Vec`s) avoid locks in the transform and visibility passes.

### 3.4 Rust-shaped mechanisms → V
| Mechanism | Why Rust needs it | V design | Confidence |
|---|---|---|---|
| `Future`/`async`/`Waker`/`block_on`, async-executor, edge-executor | Rust's cooperative task model; the executor is a library | Jobs are `fn (ctx voidptr, worker int)` and run to completion on persistent workers. Long work runs as a pool job or on a dedicated `spawn` thread | High |
| `'scope`/`'env` lifetimes + `transmute` | Prove borrowed data outlives tasks | Dropped. `scope()` joins before it returns by construction, which is documented, not checked | High |
| `Task<T>` cancel-on-drop / `detach` | RAII | `&Task[T] { done atomic, result T, cancel_requested atomic }`, detached by default. `poll() ?T` replaces `check_ready`/`now_or_never`. `cancel()` is cooperative | Medium |
| `catch_unwind` worker restart, `resume_unwind` in scope | Unwinding panics | Panics are fatal (D8). Fallible jobs store an `IError` in their result slot. `scope` reports the first error in spawn order to the fallback handler | High |
| `thread_local!` executors, `Parallel<T>` via the `thread_local` crate | Per-thread state without `Sync` | Each job receives `worker int`. Per-thread data is `[]T` sized `threads + 1` (the last slot is the caller or main thread). `@[thread_local]` on `__global` is **silently ignored** in V 0.5.2 (verified from the generated C). `sync.new_tls[T]` works, but each access is a call | High |
| `OnceLock` static pools + newtype `Deref` | No mutable globals | `TaskPools` struct owned by `App`, reachable from `World` (or a `__global` with `-enable-globals`) | Medium |
| `ConditionalSend`/`MaybeSend`/`Send+Sync+'static` | Thread-safety traits | Dropped. The scheduler's access sets enforce safety | High |
| `ParallelIterator` trait + adapters | Trait-based lazy iteration | Generic `par_for_each[T](mut pool, items []T, batch int, f)`, `par_map[T,R]`, `par_chunks` | High |
| `CallOnDrop` for `on_thread_destroy`, `Drop for TaskPool` | RAII | Explicit `pool.shutdown()`, called from the App's exit path, joins the workers and runs the hook at the end of the worker fn | High |

### 3.5 V-way optimisation opportunities
- **The pool must be persistent.** V `spawn` creates an OS thread per call. `vlib/sync/pool.PoolProcessor` spawns threads on every `work_on_*` call, so it is unsuitable for per-frame work. Its atomic fetch-add item loop is still the right pattern.
- **`par_iter`:** publish one descriptor `{f, ctx, n_batches, next atomic u32, remaining atomic u32}`. Workers and the caller claim batch indices with `stdatomic` fetch-add (verified `add_i64`/`load_i64`). That is one wake-up per scope instead of one allocation per task.
  - Results go into a preallocated `[]R` indexed by batch. This keeps spawn order without a queue and allows `@[direct_array_access]` writes.
  - Waking: `sync.Semaphore` (verified), `sync.Cond`, or spin-then-park.
  - `chan` is lock-based (exact implementation unverified). It is fine for IO, not for the compute inner loop.
- Keep Bevy's `calc_batch_size` and the merge rule for small storages (≤128 storages per task). Observable batch counts then match in tests, even though a simpler static split could be faster.
- Build with `-race` (ThreadSanitizer is listed in `v help build-c`) for the Phase 3 exit criterion "no data races", plus `-prod`.

### 3.6 Parity-critical behaviour and tests
- Scope results come back in spawn order (unspecified for nested spawns). An empty scope does not block. A scope waits for all tasks, including nested ones.
- `spawn_on_scope` runs on the caller and `spawn_on_external` on the main thread.
- In the ECS executor the main thread runs **only** main-thread systems, not compute tasks.
- `spawn_local` work on the main thread advances at most 100 ticks per pool per frame, in `Last`.
- Single-threaded mode: `spawn` is eager and `par_iter` is sequential.
- **Tests:**
  - `task_pool.rs`: `test_spawn` :717, `test_thread_callbacks` :748, `test_mixed_spawn_on_scope_and_spawn` :799, `test_thread_locality` :844, `test_nested_spawn` :881, `test_nested_locality` :919, `test_nested_scopes` :958.
  - `slice.rs`: :221, :237, :258.
  - `single_threaded_task_pool.rs`: `scoped_spawn` :356.
  - `bevy_app/src/task_pool_plugin.rs`: `runs_spawn_local_tasks` :266.
  - The `ThreadExecutor` doc test (`thread_executor.rs:12-42`).

---

## 4. bevy_time

### 4.1 Purpose and public surface
- **`Time<T = ()>`** (`crates/bevy_time/src/time.rs:192`) holds `context`, `wrap_period` (default 3600 s, `:207`), `delta` and cached `delta_secs` f32/f64, `elapsed` (+f32/f64), and `elapsed_wrapped` (+f32/f64). `elapsed_wrapped` exists for shader float precision.
  - `advance_by` is at `:223`. `advance_to` panics if time would go backwards (`:244`). `as_generic()` is at `:349`.
- **Contexts:**
  - `Real{startup, first_update, last_update}` (`real.rs:45`)
  - `Virtual{max_delta=250ms (:86), paused, relative_speed, effective_speed}` (`virt.rs:75`)
  - `Fixed{timestep=15625µs=64Hz (:76), overstep}` (`fixed.rs:69`)
- **Update control:** `TimeUpdateStrategy{Automatic, ManualInstant, ManualDuration, FixedTimesteps(n)}` (`lib.rs:113`), and `TimeSender`/`TimeReceiver` (bounded(2), `:134-148`) for pipelined rendering.
- **Timers:** `Timer` and `TimerMode{Once, Repeating}` (`timer.rs:34,497`), `Stopwatch` (`stopwatch.rs:34`).
- **Run conditions:** `on_timer`, `on_real_timer`, `once_after_delay`, `repeating_after_delay`, `paused` (`common_conditions.rs`).
- **Delayed commands:** `commands.delayed().secs(x)…` (`delayed_commands.rs`). This lives in the time crate, not the ECS crate.

### 4.2 Internals
- **`TimePlugin::build`** (`lib.rs:66-105`):
  - inits the four `Time` resources and the strategy
  - adds `time_system` in `First` (`TimeSystems`, ambiguous with message update), `check_delayed_command_queues` in `PreUpdate`, `run_fixed_main_schedule` in `RunFixedMainLoop` (`FixedMainLoop` set), and the delayed-queue silencer in `Last` on `AppExit`
  - adds `signal_message_update_system` in `FixedPostUpdate` and sets `MessageRegistry.should_update = Waiting`. Message buffers then swap only on frames after at least one FixedUpdate ran, so FixedUpdate readers never miss messages (`crates/bevy_ecs/src/message/update.rs:20-41`; test `events_get_dropped_regression_test_11528`, `lib.rs:310`).
- **`time_system`** (`lib.rs:152-193`) first takes a render-thread instant from `TimeReceiver`, if any. It then updates `Real` per the strategy, then `Virtual` from `real.delta`, then sets `Time<()> = virtual.as_generic()`.
- **`Real`**: its first update records instants only, so **frame 1 has delta 0** (`real.rs:99`).
- **`Virtual.advance_with_raw_delta`** (`virt.rs:242-267`): `scaled = raw × (paused ? 0 : relative_speed)`, clamped to `max_delta`. `effective_speed` records the real ratio.
- **Fixed loop** (`fixed.rs:243-258`): `overstep += virtual.delta`. Then `while expend() { Time<()> = fixed.as_generic(); run FixedMain }`, and afterwards `Time<()> = virtual`.
  - There is no iteration cap. Catch-up is bounded only by `max_delta`: 250 ms gives at most 16 steps at 64 Hz.
  - `overstep_fraction` gives the interpolation alpha.
- **`Timer.tick`** (`timer.rs:280-319`):
  - Repeating: `times_finished_this_tick = elapsed/duration` (u32::MAX for zero duration), and `elapsed %= duration`, so overflow carries.
  - Once: clamps and finishes once.
  - Paused: 0.
  - `on_timer` stores its `Timer` in closure state, so it ticks **only when the condition is evaluated**.
- **`DelayedCommands`** builds a `HashMap<Duration, CommandQueue>`. On `Drop` it spawns `DelayedCommandQueue` entities at `Time<()>.elapsed + d`. Inside FixedUpdate that means fixed time. Test `delayed_queues_should_run_with_time_plugin_enabled` (:184).

### 4.3 Rust-shaped mechanisms → V
| Mechanism | Why Rust needs it | V design | Confidence |
|---|---|---|---|
| `Time<T>` with per-context `impl Time<Fixed>` blocks | Specialised methods per context type | `Time[T]` generic struct with `$if T is Fixed {}` inside generic methods (verified V 0.5.2). Or three structs embedding `TimeData` | High |
| Default type parameter `Time = Time<()>` | Ergonomics | Distinct name `Time` for the generic clock, plus `Time[Real]`/`Time[Virtual]`/`Time[Fixed]` (generic alias support unverified) | Medium |
| `Duration`/`Instant` | std types | `time.Duration` (i64 ns, verified) and `time.sys_mono_now()` u64 ns (verified) | High |
| `DelayedCommands` flushes on `Drop` | RAII | Explicit `.submit()`, or the delayed queue is owned by `Commands` and flushed at apply time | High |
| Closure run conditions holding a `Timer` | `FnMut` state | Condition struct `OnTimer{timer}` with `check(time &Time) bool` (D1 system-struct pattern) | High |
| crossbeam `TimeSender` | Channel crate | `chan i64{cap: 2}` with `try_pop` (verified: returns `.success`) | High |

### 4.4 V-way optimisation and parity
- **Optimisation:** make `Timer` a pointer-free POD so timers can live in GC-free columns. Add `tick_many(mut []Timer, dt)` with `@[direct_array_access]`. Keep the cached f32/f64 fields.
- **Parity:**
  - First-frame delta is 0. `max_delta` is 250 ms. Fixed runs at 64 Hz, zero or more times per frame. The wrap period is 1 h.
  - `Time<()>` swaps between fixed and virtual time.
  - Repeating timers carry overflow and report a multiple-finish count.
  - Message-update gating as above.
- **Tests:**
  - `time.rs`: :481, :490, :520.
  - `real.rs`: :155, :191, :225.
  - `virt.rs`: :295, :306, :331, :368, :414, :459, :472.
  - `fixed.rs`: :265, :281, :345.
  - `timer.rs`: :510-:682 (9 tests).
  - `lib.rs`: `fixed_main_schedule_should_run_with_time_plugin_enabled` :254, :310.
- **Features:** `default = std, bevy_reflect, bevy_app/default`; also `serialize`, `critical-section`.

---

## 5. bevy_state

### 5.1 Purpose and public surface
- **Traits:**
  - `States` (`crates/bevy_state/src/state/states.rs:68`, with a `DEPENDENCY_DEPTH` const that **nothing uses**)
  - `FreelyMutableState` (`freely_mutable_state.rs:15`)
  - `SubStates` (`sub_states.rs`; `SourceStates` + `should_exist`)
  - `ComputedStates` (`computed_states.rs:68`; `compute`, `ALLOW_SAME_STATE_TRANSITIONS = true`)
- **Resources:** `State<S>` (read-only), `PreviousState<S>`, `NextState<S>{Unchanged, Pending, PendingIfDifferent}` (`resources.rs:58,134,181`). `set_if_neq` was renamed to `set_if_different` (`_release-content/migration-guides/next_state_set_if_neq_rename.md`; the rename is present in the code).
- **Schedules:** `OnEnter(S)`, `OnExit(S)`, `OnTransition{exited, entered}`, and `StateTransition` (`transitions.rs:19-61`).
- **Messages and sets:** `StateTransitionEvent<S>{exited, entered, allow_same_state_transitions}` (`:68`). The sets `StateTransitionSystems::{DependentTransitions, ExitSchedules, TransitionSchedules, EnterSchedules}` are chained (`:81,217-234`).
- **Run conditions:** `in_state` (false if the state resource is missing), `state_exists`, `state_changed` (`condition.rs:47,103,165`).
- **Commands:** `set_state`, `set_state_if_different`.
- **App extension:** `init_state`, `insert_state`, `add_sub_state`, `add_computed_state` (`app.rs`).
- **Plugin:** `StatesPlugin` (`app.rs:330`).
- **Scoped entities:** `DespawnOnExit`/`DespawnOnEnter`/`DespawnWhen`, plus `Disable*`/`Enable*` twins (`state_scoped.rs:65-710`).
- **Scoped messages:** `clear_messages_on_exit`/`clear_messages_on_enter` (`state_scoped_events.rs`).

### 5.2 Internals
- **Where `StateTransition` runs.** `StatesPlugin` inserts it into `MainScheduleOrder` after `PreUpdate`, **and** into the startup list before `PreStartup` (`app.rs:335-336`). `init_state`/`insert_state` write a `{None → Some(initial)}` event directly (`app.rs:106-137`), so `OnEnter(initial)` runs before `PreStartup` (test `lib.rs:117`).
- **Applying a transition** (`transitions.rs:138-210`):
  - `NextState` is taken and reset.
  - An identity transition does **not** write `State` (`state_changed` stays false), but still emits the event and updates `PreviousState`.
  - `run_exit`/`run_enter` skip identity transitions unless `allow_same_state_transitions` is set. `run_transition` never skips.
  - `set()` allows identity transitions, so `set(A)` while in A runs `OnExit(A)`, `OnTransition(A,A)` and `OnEnter(A)` (test `state/mod.rs:503`).
  - Only the **last** event of the frame is read (`:237`).
- **Derived states** (`state_set.rs`) are sealed `StateSet` impls for `S`, `Option<S>` and tuples 1..15 (`:384`).
  - Ordering edges (`:126-137`): `ApplyStateTransition<child>` runs after its parent's. Exits run **leaf→root** and enters **root→leaf** (test `check_transition_orders`, `state/mod.rs:896`).
  - Sub-state truth table (`:160-202`): when the parent changes, call `should_exist`. If the sub-state should exist, use `NextState`, else the current value, else `Default`. If it should not exist, remove it.
  - Quirk: computed states with several sources pass `allow_same=false` (`:~290`), while single-source ones pass `T::ALLOW_SAME_STATE_TRANSITIONS` (`:122`).
- **Scoped despawn** (`state_scoped.rs:160`) is one system per state type in the transition sets, using `despawn_all_where` with `Allow<Disabled>`. Computed states are scoped by default.
- **Derives** (`crates/bevy_state/macros/src/states.rs`): `States` emits empty `States` and `FreelyMutableState` impls. `SubStates` with `#[source(X = pattern)]` emits `should_exist = matches!(…).then_some(default)`.

### 5.3 Rust-shaped mechanisms → V
| Mechanism | Why Rust needs it | V design | Confidence |
|---|---|---|---|
| `#[derive(States)]`, marker traits | Trait bounds | Any enum or `==`-comparable struct. `app.init_state[S]()` is the only marker; comptime check `$if S is $enum` | High |
| `#[derive(SubStates)] #[source(X = pat)]` | Pattern needs a macro | Method `fn (s S) should_exist(src X) ?S`, or `app.add_sub_state[S, X](fn (x X) bool)` | High |
| `StateSet` tuple impls 1..15 | No variadics | A sources struct whose fields are the parent states (`?A` = optional), walked with `$for f in Src.fields` (same pattern as D1; `?T` fields unverified) | Medium |
| `ExitSchedules<S>` PhantomData sets, `OnEnter(S)` labels hashed by value | ZST per type gives a unique id; dyn-hash interning | Set id = `(phase, type idx)`. For enum states use `[]Schedule` indexed by variant | High |
| `pipe(last_transition → run_*)` | `In<T>` system composition | One exclusive function per phase | High |
| `mem::take(bypass_change_detection)` + `set_changed` | `DerefMut` auto-marks changes | Explicit writes and marks (D9) | High |
| `DEPENDENCY_DEPTH` | Intended for ordering, now dead | Drop it | High |

### 5.4 V-way optimisation and parity
- **Optimisation:** store enum states as ints, so `in_state` is an int compare. Generate one recompute function per state graph at comptime, in topological order, instead of N systems with ordering edges.
- **Tests** (all in `state/mod.rs`): `computed_state_with_a_single_source_is_correctly_derived` :51, `sub_state_exists_only_when_allowed_but_can_be_modified_freely` :107, `substate_of_computed_states_works_appropriately` :165, `complex_computed_state_gets_derived_correctly` :256, `computed_state_transitions_are_produced_correctly` :355, `same_state_transition_*` :503/:553/:604/:635, `*_should_react_to_any_source_change` :723/:828, `check_transition_orders` :896. Also `app.rs` :362/:382, `state_scoped.rs` :748/:808, `state_scoped_events.rs` :205/:241.
- **Features:** `default = std, bevy_reflect, bevy_app`.

---

## 6. bevy_transform

### 6.1 Purpose and public surface
- **`Transform{translation, rotation: Quat, scale}`** has `#[require(GlobalTransform, TransformTreeChanged)]` (`crates/bevy_transform/src/components/transform.rs:72-86`).
- **`GlobalTransform(Affine3A)`** is 64 bytes and SIMD-aligned (`global_transform.rs:60`). Notable methods: `reparented_to` :185 and `radius_vec3a` :252.
- **`TransformTreeChanged`** is a ZST used only for its change tick (`transform.rs:705`).
- **System set and config:** `TransformSystems::Propagate`; `StaticTransformOptimizations{Enabled (default), Disabled}` (`systems.rs:91`).
- **`TransformHelper`** param (`helper.rs`) computes the up-to-date global of one entity. Error type: `ComputeGlobalTransformError`.
- **Commands:** `set_parent_in_place`/`remove_parent_in_place` (`commands.rs`).
- **`TransformPlugin`** (`plugins.rs`) adds `ValidateParentHasComponentPlugin::<GlobalTransform>` and the chain `mark_dirty_trees → propagate_parent_transforms → sync_simple_transforms`, in **both `PostStartup` and `PostUpdate`**. About 24 crates order against `TransformSystems::Propagate`.

### 6.2 Internals (`crates/bevy_transform/src/systems.rs`)
1. **`mark_dirty_trees`** (:111) is the static-scene optimisation. For each `Changed<Transform> | Changed<ChildOf> | Added<GlobalTransform>` entity, and each `RemovedComponents<ChildOf>`, it walks up `ChildOf` setting `TransformTreeChanged`, stopping early at a node already marked this frame (:136-151).
   - The parallel variant (:153-307) runs a producer, (threads−1) climbers and one consumer in one scope. Climbers dedupe with a shared `Vec<AtomicU64>` bitset indexed by entity index, using `fetch_or`, with per-thread overflow bitsets.
2. **`propagate_parent_transforms`**:
   - **Parallel** (:485-813):
     - `par_iter_mut` over roots. A root whose tree is not dirty is skipped.
     - Children use `global.set_if_neq(parent * local)`, skipped when the tree and the parent are both unchanged.
     - Depth-first chain following goes into the last child. Other children go to an outbox flushed in 512-entity batches to an `mpsc` work queue (`Arc<Mutex<Receiver>>` + `AtomicI32 busy`).
     - Workers spin on `try_lock`.
     - All writes are `get_unchecked`. Soundness rests on subtrees being disjoint, and the assert `child_of.parent == parent` panics on cycles (`panic_when_hierarchy_cycle`, :1100).
   - **Serial** (:323-482) recurses through `unsafe propagate_recursive` (:406). It does not consult the dirty bits, and it writes whenever an ancestor changed. That differs from the parallel path, which only writes changed values.
3. **`sync_simple_transforms`** (:42) handles entities with neither parent nor children (`ParamSet`, `par_iter_mut`), plus newly orphaned entities.

### 6.3 Hot paths and how Bevy makes them fast
- Static scenes cost about O(changed × depth).
- `set_if_neq` keeps `Changed<GlobalTransform>` sparse for extraction and culling.
- Chain following avoids queue traffic. The atomic bitset dedupes the climbs.
- `Affine3A` gives SIMD 3×4 multiplies.
- Benchmarks: `benches/benches/bevy_transform/propagate.rs`.

### 6.4 Rust-shaped mechanisms → V
| Mechanism | Why Rust needs it | V design | Confidence |
|---|---|---|---|
| `unsafe get_unchecked`, `iter_many_unique_unsafe`, `UniqueEntitySlice` | Aliased `&mut` across threads | Indexed writes into the GlobalTransform column. Keep the parent assert as the cycle guard | High |
| `ParamSet` in `sync_simple_transforms` | Two queries over `&mut GlobalTransform` | Two queries in one system struct (roadmap: ParamSet dropped) | High |
| `TransformTreeChanged` ZST + change ticks | Change detection only through `DerefMut` | A transform-module-owned `[]u64` dirty bitset or a `dirty_tick` column. The visited bitset doubles as the dirty set, so no consumer task is needed | High |
| Producer/consumer async tasks, `Parallel<Vec>` outboxes, `Mutex<Receiver>` | Send/Sync plumbing | Per-worker outboxes `[][]u32` indexed by worker id; an atomic cursor into a preallocated batch ring | Medium |
| `#[cfg(feature="multi_threaded")]` modules | Cargo features | `$if volery_single_threaded ? {serial} $else {parallel}` | High |

### 6.5 V-way optimisation and parity
- **V-native win:** keep a world-owned dense hierarchy, either `parent_idx []u32` + `first_child/next_sibling`, or entities sorted by depth (BFS order). Propagation then becomes a linear pass per depth level with no recursion, no hash lookups and no unsafe aliasing. Each level is parallel by contiguous chunk. Use `@[direct_array_access]` + `-prod`, and an optional C-intrinsic `Affine3A` multiply behind `-d volery_simd`.
- **Parity:**
  - Propagation runs in PostStartup and PostUpdate.
  - A child is correct in the same frame its parent moves. Reparenting forces a recompute. Orphans get `global = local`.
  - Cycles panic.
  - Pick the parallel path's `set_if_neq` semantics.
- **Tests** (`systems.rs`): `correct_parent_removed` :826, `did_propagate` :888, `did_propagate_command_buffer` :927, `correct_children` :966, `correct_transforms_when_no_children` :1047, `panic_when_hierarchy_cycle` :1100, `global_transform_should_not_be_overwritten_after_reparenting` :1166, `did_propagate_after_entity_index_reuse` :1224. Also `helper.rs` :98 and `global_transform.rs` :376/:399/:422.
- **Features:** `default = std, bevy-support, bevy_reflect, async_executor`. `multi_threaded` selects the parallel module.

---

## 7. bevy_extract (not in the spec)

### 7.1 Purpose and public surface
- Generic main→sub-world sync and extraction (`crates/bevy_extract/src/lib.rs:45-56`), moved out of `bevy_render` (`_release-content/migration-guides/extract-extract.md`; shipped in 0.20.1).
- **Types:** `SyncToSubWorld<L>` (sparse-set marker), `SubEntity<L>`, `MainEntity`, `TemporaryEntity<L>`, `MainEntityHashMap`/`Set` (`sync_world.rs:116-197`).
- **Plugins and params:** `SyncWorldPlugin<L>`, `SyncComponentPlugin<C,L,F>`, `ExtractPlugin<L>`, `Extract<P>`, `ExtractSchedule`, `MainWorld`, `ExtractComponentPlugin`, `ExtractResourcePlugin`, `ExtractInstancesPlugin`.
- **Macros:** `#[derive(ExtractComponent/ExtractResource)] #[extract_app(L1, L2)]` emits one impl per label.
- **Wiring:** enabled by `bevy_render` through the `bevy_extract` feature, re-exported as `bevy::extract`. It depends on `bevy_camera` only for `ViewVisibility` in `extract_visible_*`, which is a layering smell.

### 7.2 Internals
- **Sync queue.** Observers on `Add`/`Remove<SyncToSubWorld<L>>` push `EntityRecord::{Added, Removed, ComponentRemoved(e, fn)}` into `PendingSyncEntity<L>` (`sync_world.rs:89-219`).
  - `entity_sync_system` (`:221-259`) drains the queue. `Added` spawns `MainEntity(e)` in the sub world and inserts `SubEntity<L>` on the main entity (an archetype move). It **panics if `SubEntity` already exists** (`:233`).
  - `despawn_temporary_entities` (`:261-275`) sorts by index and despawns in **reverse**, so the free list hands back the same low indices next frame.
- **`ExtractPlugin<L>::build`** (`extract_plugin.rs:18-98`):
  - builds a new `SubApp`
  - `ExtractSchedule` has `auto_insert_apply_deferred=false` and `apply_final_deferred=false`, so commands are not applied during extract
  - `apply_extract_commands` runs in the sub-app's `extract_set`, and `despawn_temporary_entities` in its `despawn_set`
  - `set_extract(|main, sub| { pre_extract; entity_sync; extract })`
  - `pre_extract` is render's device-error and `RenderStartup` hook (`crates/bevy_render/src/error_handler.rs:189`)
- **Scratch-world swap** (`extract_plugin.rs:136-147`): `mem::replace(main, ScratchMainWorld)`, insert `MainWorld(world)` into the sub world, run `ExtractSchedule`, then swap back. It avoids allocating a `World` per frame.
- **`Extract<P: ReadOnlySystemParam>`** (`extract_param.rs:51-114`) caches a `SystemState<P>` against the main world. The sub-world scheduler only sees `Res<MainWorld>`.
- **`ExtractComponentPlugin`** (`extract_component.rs:58-136`):
  - per frame: query `(SubEntity<L>, C::QueryData)` → `try_insert_batch`
  - a `None` result removes `C::Target`
  - the `visible` variant skips invisible entities without removing anything
  - it does nothing if the sub-app is missing, so plugin order matters
- **`ExtractResourcePlugin`** copies only when the source changed and warns if the target was removed.
- **`ExtractInstancesPlugin`** clears and rebuilds a `MainEntityHashMap<EI>` every frame. It does no sync and spawns nothing.
- **Pipelined rendering** adds a `RenderExtractApp` sub-app whose extract function hands the render app to a thread (`crates/bevy_render/src/pipelined_rendering.rs:144-231`).

### 7.3 Rust-shaped mechanisms → V
| Mechanism | Why Rust needs it | V design | Confidence |
|---|---|---|---|
| `MainWorld(World)` + `ScratchMainWorld` + `mem::replace` | A resource cannot borrow `&mut World` | Store `main &World` in an extract context or resource for the duration of `ExtractSchedule`, then clear it | High |
| `Extract<P>` + `Deref` | Read-only trait bound | `Extract[P]` param whose state is built against `main`. Read-only means no `mut:` fields, checked at comptime (D1) | Medium |
| `PhantomData<L>`, orphan marker `F` | Phantom generics; coherence | `struct SubEntity[L] { id Entity }` compiles and is distinct per `L` (verified). Drop `F` | High |
| ~230 lines of `unsafe impl WorldQuery` for `MainEntity`/`SubEntity` | Make a bare newtype yield `Entity` | Not needed; the newtype is one word, expose `.id()` | High |
| `#[derive(ExtractComponent)] #[extract_app(..)]` | Proc macros | `app.extract_component[C, RenderApp]()`, with an optional `fn extract(item) ?Out` method found by comptime method check | High |
| `SyncComponent::Target: Bundle` | Associated bundle type | Removal fn per `C` generated at comptime, or a component-id list computed at build | High |

### 7.4 V-way optimisation and parity
- **Side table:** store main index → sub entity in a dense `[]u32` inside `PendingSync[L]`. That avoids the main-world archetype move. Keep `SubEntity` queryable for parity, or expose it as an accessor; measure first.
- **Batching:** batch `Added` records (closes Bevy's TODO at `sync_world.rs:226`). Make `ExtractedInstances` a flat dense/sparse pair.
- **Ordering:** `pre_extract` → entity sync → ExtractSchedule (commands deferred) → sub schedule (`ExtractCommands` first) … → `PostCleanup` despawns temporary entities.
- **Tests:** `sync_world` (`sync_world.rs:587`), `extraction_works` (`extract_plugin.rs:218`), `dual_extraction_works` (:393), `remove_synced_component_without_render_world` (`sync_component.rs:104`).
- **Features:** `trace` only.

---

## 8. bevy_diagnostic

- **Surface:**
  - `DiagnosticsPlugin` (`DiagnosticsStore`; `SystemInfo` under `sysinfo_plugin`) and `DEFAULT_MAX_HISTORY_LENGTH = 120` (`lib.rs:38-51`)
  - `DiagnosticPath`, `Diagnostic`, `DiagnosticMeasurement`, the `Diagnostics` param, and `RegisterDiagnostic` for `App` and `SubApp`
  - Plugins: `FrameCountPlugin`/`FrameCount`, `FrameTimeDiagnosticsPlugin`, `EntityCountDiagnosticsPlugin`, `LogDiagnosticsPlugin`, `SystemInformationDiagnosticsPlugin`
- **`DiagnosticPath`** (`diagnostic.rs:22-111`) is a `Cow<'static,str>` plus a precomputed FNV-1a hash and is `const`-constructible. Paths must not have leading or trailing `/` or contain `//` (debug assert). The store is `HashMap<_,_,PassHash>`.
- **`Diagnostic::add_measurement`** (`:140-172`):
  - The EMA is **time-based**: `α = clamp(Δt / smoothing_factor, 0, 1)`. NaN skips the EMA.
  - It keeps a running `sum` for an O(1) `average`. Infinite values are not added to the sum but **are subtracted** on eviction, which is a bug to keep or record.
  - History ≤ 1 keeps only the latest value.
- **`Diagnostics` param** (`:347-401`) is `Res<Store>` + `Deferred<Buffer>`. `add_measurement(path, || v)` checks that the path is registered and enabled **before** calling the closure. **The last write per path per system run wins.** The buffer is applied at the sync point.
- **`FrameCount(u32)`** wraps and increments in `Last`. It is 1 after the first update (`frame_count.rs:80`).
- **`FrameTimeDiagnosticsPlugin`** (`frame_time_diagnostics_plugin.rs`) runs in `Update` on `Time<Real>`. It skips fps and frame_time when delta is 0. Its default smoothing is `2/(120+1)` s, so any frame slower than ~60 fps gets α=1 and the "smoothed" value is raw.
- **`LogDiagnosticsPlugin`** runs in `PostUpdate` on a real-time `Timer` (1 s) with an optional filter set. It aligns the path column and prints `"{path:<w}: {smoothed:>11.6}{suffix:2} (avg {average:>.6}{suffix})"`. Order follows the hash map, so it is unordered.
- **`SystemInformationDiagnosticsPlugin`** (`system_information_diagnostics_plugin.rs:207-299`) spawns a never-ending future on `AsyncComputeTaskPool`. `First` wakes it through an `AtomicWaker`, it sends samples over `mpsc`, and `Update` drains them. Supported on linux, windows, android and macos.

| Mechanism | Why Rust needs it | V design | Confidence |
|---|---|---|---|
| `Deferred<DiagnosticsBuffer>` + `SystemBuffer` | Parallel writers with only `Res` access | Per-system buffer field flushed at the sync point (keeps last-write-wins), or `ResMut` (writers are rare) | Medium |
| `FnOnce() -> f64` lazy value | Zero-cost laziness | `if d.enabled(id) { d.add(id, v) }`. V closures allocate (cost unverified) | High |
| `Cow` + const FNV + `PassHash` | Const eval, hasher plumbing | Paths interned to `u32` ids at registration, `[]Diagnostic` flat, ring buffers `[]f64`+`[]i64` | High |
| Never-ending `Future` + `AtomicWaker` + `mpsc` | Async-pool model | Dedicated `spawn` thread: sample, `ch <- s`, sleep. Main uses `try_pop`. A stop flag is set on exit | High |
| `sysinfo` crate | Ecosystem | Small per-OS shim (`/proc`, `host_statistics64`, `GetSystemTimes`); `runtime.nr_cpus()` exists | Medium |

- **Divergence to record:** print LogDiagnostics in registration order (V ordered map).
- **Tests:** `test_clear_history` (`diagnostic.rs:445`), `frame_counter_update` (`frame_count.rs:80`), `test_serde_frame_count` (:97).
- **Features:** `default = std`, plus `sysinfo_plugin`, `serialize`, `dynamic_linking`.

## 9. bevy_log

- **`LogPlugin{filter, level=INFO, custom_layer, fmt_layer}`** (`crates/bevy_log/src/lib.rs:218`). `DEFAULT_FILTER = "wgpu=error,naga=warn,symphonia_*=warn,calloop…"` (`:278`).
- **Filter** (`:422`): `"{level},{filter}"` first, then each `RUST_LOG` directive appended after it, so the environment wins per target. A bad env value prints to stderr and falls back to the defaults.
- **Layer stack** (`:305-417`): custom layer, `EnvFilter`, (trace) `ErrorLayer` + span-trace panic hook, fmt to stderr (honours `NO_COLOR`; hides Tracy frame-mark events), Chrome (`TRACE_CHROME` env; a `FlushGuard` resource), Tracy, the Android logger, `tracing_wasm`, iOS oslog.
- **Install:** `LogTracer` then `set_global_default`. If either is already set it logs an error and **does not panic**. **Logging is process-global**, so a second App's `LogPlugin` does nothing. `examples/app/headless.rs` runs two Apps and disables `LogPlugin` on the second.
- **`*_once!`** is a per-call-site `static AtomicBool` (`once.rs`; `bevy_utils/src/once.rs:28`).

| Mechanism | Why Rust needs it | V design | Confidence |
|---|---|---|---|
| tracing `Subscriber`/`Layer` generic stacking | Type-level composition | A `Logger` with `[]LogSink` (interface `write(rec &LogRecord)`) and one compiled filter `[](prefix, level)`. `custom_layer` becomes `?fn (mut App) ?LogSink` | High |
| `info!` macros with static callsites | Zero-cost disabled levels | `log.info(msg)` wrappers plus an inlined level check against a module-global. `-d volery_log_max_info` strips debug/trace with `$if`. V has no lazy formatting, so guard expensive messages with `log.enabled(.debug)` | Medium |
| `*_once!` per-site static | Macro-generated statics | `mut static` in an `@[unsafe]` fn works (verified) but gives one flag per function, not per call site. Use `warn_once(@FILE+@LINE.str(), msg)` with a mutexed `map[string]bool`, or caller-held flags | Medium |
| `LogTracer` bridge, `FlushGuard` Drop | Two log ecosystems; RAII flush | Dropped; explicit `flush()` in the exit path | High |

- **Parity:** INFO default, `RUST_LOG` overrides (also accept `VOLERY_LOG`), `NO_COLOR`, initialising twice is an error log, not a panic. Give tests a logger reset.
- **Tests:** the crate has no unit tests.
- **Features:** `trace`, `trace_tracy_memory`, `tracing-chrome`, `tracing-tracy`.

## 10. bevy_settings (package `bevy-settings`, 0.19+)

- **Opt-in:** `SettingsPlugin::new("com.example.app")` (`crates/bevy_settings/src/lib.rs:131-143`). It is not in `DefaultPlugins` or in any default feature.
- **Declaring a group:** `#[derive(Resource, SettingsGroup, Reflect, Default)] #[reflect(Resource, SettingsGroup, Default)] #[settings_group(group, key, file)]`. The derive lives in `bevy_ecs_macros` (`crates/bevy_ecs/macros/src/lib.rs:671`). Defaults:
  - group = snake_case type name
  - `key` only for enum and tuple types
  - file = `settings.toml`
  - groups with the same name merge into one section (`:467-482`)
- **`build`** (`:145-174`): if there is no `AppTypeRegistry` it returns silently. Otherwise it scans the **whole registry** for `ReflectSettingsGroup` and panics listing every type that lacks `ReflectDefault` (`:493-543`). It then loads each file and applies it field by field through reflection. The apply is lenient: unknown keys are ignored, missing keys keep their value, and bad values leave the field unchanged (`:546-722`). `None` round-trips as `{}`. A missing file logs a warning.
- **Saving:**
  - Never automatic.
  - `SaveSettingsDeferred(d)` (default 1 s) is **debounced**. It ticks on `Time<Real>` in `PostUpdate`, so it works while paused (test :1201).
  - `IfChanged` compares resource change ticks with the file's `last_save`.
- **Store:**
  - fs (`store_fs.rs`): `preferences_dir()/{app}/{file}.toml`, written to a `.new` temp file and then renamed. `save_async` uses `IoTaskPool.scope`, which **blocks**.
  - Directories: `preferences_dir` is Linux `$XDG_CONFIG_HOME` (if absolute) or `~/.config`, macOS `~/Library/Preferences`, Windows LocalAppData (`crates/bevy_platform/src/dirs/*.rs`).
  - wasm: `localStorage["{app}-{file}"]`.

| Mechanism | Why Rust needs it | V design | Confidence |
|---|---|---|---|
| `#[derive(SettingsGroup)]` + registry scan | No struct metadata without macros | `app.add_settings[T]()` before or after the plugin. Comptime reads attributes declared with an `@[attribute] struct SettingsGroup {..}` schema; V 0.5.2 warns on undeclared attributes (verified). There is no Default panic, because every V struct has defaults | High |
| Reflection-based lenient apply | Dynamic reflection | `$for f in T.fields` over a parsed `toml.Doc`. `toml.decode[T]` replaces the whole struct (verified), so apply field by field | High |
| `IoTaskPool.scope` "async" save | Async pool | A detached `spawn` save with a per-file mutex; keep temp + rename | High |

- **Tests** (`lib.rs`): :783, :798, :813, :830, :850, :895, :1118, :1153, :1201, :1233.

## 11. bevy_platform and bevy_utils

- **`bevy_platform`** is a `no_std` shim.
  - `hash.rs`: `FixedHasher` (foldhash with a fixed seed, `:18-23`), `Hashed<V>` (cached hash, `:44`), `PassHash` (u64 only; anything else panics, `:130-160`), `NoOpHash` (`:165-197`).
  - `HashMap`/`HashSet` are hashbrown newtypes defaulting to `FixedHasher` (`collections/hash_map.rs:49`).
  - `AlignedVec` (runtime alignment, used for GPU buffers; `collections/aligned_vec.rs:26`).
  - `Instant` fallback through an `AtomicPtr` getter (`time/fallback.rs:16-179`).
  - `sync` shims, `cfg` macros (`cfg.rs:128-264`), `dirs::preferences_dir`.
  - Features: `std` (default), `alloc`, `web`, `serialize`, `critical-section`, …
- **`bevy_utils`**:
  - `default()`, `once!`, `OnDrop`, `define_atomic_id!` (NonZero u32 from a static counter; render ids use it)
  - `DebugName` (placeholder unless `debug`)
  - `PreHashMap`, `TypeIdMap` (`map.rs:24-63`)
  - `BloomFilter<N,K>` (used once, in the ECS access check)
  - `Parallel<T>` (thread_local `RefCell<T>`; `parallel_queue.rs`)
  - `BufferedChannel<T>` (1024-item chunks, a pool of 8 recycled Vecs, `buffered_channel.rs`; used by transforms)
  - Features: `default = parallel, buffered_channel`; `debug`.

| Mechanism | Why Rust needs it | V design | Confidence |
|---|---|---|---|
| `BuildHasher` generics, newtype + `Deref` HashMap | Hasher is a type param | V `map` for cold paths: insertion-ordered (verified), so iteration is deterministic without a seed. Hot paths get a flat open-addressing table | High |
| `TypeId` maps (`TypeIdMap`, `NoOpHash`) | No dense type ids | `typeof[T]().idx` is large and not dense (verified: 1409293109), so map it once to a dense `u32` at registration and index `[]V` | High |
| `SyncCell`, `SyncUnsafeCell`, poison, `Arc`/`Weak` | Send/Sync, unwinding, ownership | Dropped (GC references) | High |
| `once!`, `OnDrop`, `define_atomic_id!`, `default()` | Macros, RAII, `Default` trait | Caller flag or keyed map; `defer {}`; `AtomicId[T]` with a `stdatomic` counter; struct field defaults | High |
| `Parallel<T>`, `BufferedChannel` | No per-thread mutable data without TLS crates | `[]T` indexed by worker id (needs D12 jobs to carry `worker int`); per-worker chunk buffers | High |
| `BloomFilter<const N, const K>` | Const generics | Fixed `[8]u64` with k = 2 (V const generics unverified) | Medium |
| `AlignedVec` | Allocator `Layout` API | `C.posix_memalign`/`aligned_alloc` wrapper kept out of the GC scan (D7) | Medium |

- **Parity:**
  - `PassHasher.write` panics on non-u64 input.
  - Match the Linux XDG rule that relative paths are ignored (test `empty_is_not_absolute`).
  - Windows uses LocalAppData.

## 12. bevy_derive and bevy_macro_utils (catalogue)

| Macro | Generates | V replacement |
|---|---|---|
| `#[derive(Deref, DerefMut)]` + `#[deref]` (`crates/bevy_derive/src/lib.rs:99,187`) | `Deref`/`DerefMut` to the single or marked field | Embedded structs (field promotion) or an explicit `.0` field. No deref in V |
| `#[bevy_main]` (`bevy_main.rs`) | An Android `android_main` that stores `AndroidApp` and calls `main` | A platform entry stub in `volery.pkg.window` (Phase 12) |
| `#[derive(EnumVariantMeta)]` (`enum_variant_meta.rs`) | `enum_variant_index()`, `enum_variant_name()` | `int(e)` and `e.str()` are built in for V enums |
| `#[derive(AppLabel)]` (`lib.rs:228`; `bevy_macro_utils/src/label.rs:58`) | `dyn_clone` with `'static+Send+Sync+Clone+Eq+Hash+Debug` bounds, interned through `Interned<dyn Label>` (`crates/bevy_ecs/src/intern.rs:54-140`) | Labels as strings or typed ints. Interning is a `map[string]int` |
| `plugin_group!` (`crates/bevy_app/src/plugin_group.rs:120`) | Group struct, `build()`, per-entry cfg, `Default` check, generated docs | A hand-written `build()` with `$if` |
| `#[derive(States/SubStates)]` (`crates/bevy_state/macros/src/lib.rs:14,21`) | Marker impls, `should_exist` from `#[source]` | §5.3 |
| `#[derive(ExtractComponent/ExtractResource)]` (`crates/bevy_extract/macros/src/lib.rs:14,50`) | Trait impl per `#[extract_app]` label | §7.3 |
| `#[derive(SettingsGroup)]` (`crates/bevy_ecs/macros/src/lib.rs:671`) | Group, key and file metadata | §10 |

`bevy_macro_utils` is a support library for these macros: manifest path resolution, `derive_label`, `ensure_no_collision`, attribute parsing and fully-qualified std paths. Nothing in it needs a V counterpart.

---

## 13. Input for decisions

### D4: module layout
- One V module per Bevy crate, keeping Bevy's DAG:
  - `volery.pkg.app` (with `TaskPoolPlugin`, `ScheduleRunnerPlugin`, Ctrl+C, hierarchy validation and propagation, as in Bevy)
  - `volery.pkg.tasks`, `volery.pkg.time`, `volery.pkg.state`, `volery.pkg.transform`, `volery.pkg.diagnostic` (with `FrameCount`), `volery.pkg.log`, `volery.pkg.settings`
  - **`volery.pkg.extract`** (new; depends on `ecs` and `app`, not on `render` or `camera`; the visibility filter is a parameter)
  - `volery.pkg.platform`: merge `bevy_platform` + `bevy_utils`, since most of their surface disappears in V
- **`bevy_internal` → `volery.defaults`** holds `DefaultPlugins`/`MinimalPlugins` with `$if` gates. V compiles only imported modules, so a headless user who imports `volery.pkg.app` and `volery.pkg.ecs` never compiles render.
- **Do not lean on V tolerating cycles.** V 0.5.2 compiled a two-module import cycle with cross-module struct fields (verified), so the compiler will not enforce layering. Add a CI check that mirrors Bevy's Cargo DAG.
- **Prelude:** V has no `pub use`. `pub type X = mod.X` re-exports a type together with its methods, and `pub const f = mod.f` re-exports non-generic fns (both verified). Generic functions need wrappers, so a `volery.prelude` can carry types but not `add_systems[T]`-style generics.
- `TransformGizmoRenderStep`, `AnimationSystems` and `SceneSpawnerSystems` live in `bevy_app` only so other crates can order against them. Keep them in `volery.pkg.app` for the same reason.

### D8: errors and panics
- Bevy has three kinds of failure here:
  1. **Programmer-error panics** (§1.6 list, double entity sync, missing pool, cycle in hierarchy, `advance_to` backwards). Keep these as V `panic`.
  2. **Fallible "try" APIs** (`try_add_before`, `try_set`, `try_register_required_components`, `TransformHelper`'s `ComputeGlobalTransformError`). Use V `!T` with small `IError` structs.
  3. **System, observer and command errors routed to `FallbackErrorHandler`**, which `App::set_error_handler` installs per sub-app world. The handler is `fn (err IError, ctx ErrorContext)`, stored as a resource.
- **Panic catching is impossible in V.** Bevy 0.20 catches panics in executors (§0.4), in plugin build, and in task workers. Volery treats every panic as fatal, and the task pool must not try to recover. Update the spec's ECS "Errors" paragraph and its gap-register row accordingly.
- **`AppExit`:** the first error wins. Map it to the process exit code with `exit()`. Ctrl+C gives 130; a second Ctrl+C exits immediately.

### D12: tasks without async (concrete)
1. **`TaskPool`.** N persistent workers created once with `spawn`, parked on a semaphore, pulling `Job{f fn(voidptr, int), ctx voidptr}` from a ring. Thread counts come from Bevy's `TaskPoolOptions` arithmetic (§3.2). `shutdown()` is explicit and is called from the App exit path.
2. **`Scope`.** `pool.scope(fn (mut s Scope))` returns `[]R` in spawn order from preallocated slots. With no spawns it returns at once. The waiting thread runs queued jobs, from any scope, until `pending == 0`, which prevents nested-scope deadlock. It parks only when the queue is empty.
3. **`par_iter`.** One atomic batch-claim descriptor per call. Bevy's `calc_batch_size` and the merge rule for small storages. Sequential when `threads <= 1`.
4. **Worker index.** Every job receives `worker int`, which replaces `thread_local!`, `Parallel<T>` and `BufferedChannel`'s per-thread buffers. This is required, because V's `@[thread_local]` globals do not work (verified).
5. **Main-thread queue.** It replaces `ThreadExecutor`/`spawn_on_external`/`NonSend` dispatch. The executor's scope drains it while waiting, and `Last` drains up to 100 jobs per frame.
6. **Long work.** `pool.spawn[T](f) &Task[T]`, checked with `task.poll() ?T` each frame. This covers `async_compute`, asset loading and settings saves. Blocking IO is allowed on IO-pool threads only. Infinite producers (sysinfo, `external_source_external_thread`) get a dedicated `spawn` thread plus a `chan`.
7. **Web and `-d volery_single_threaded`.** No workers, `thread_num() == 1`. `scope` runs jobs inline in spawn order, and `spawn` runs eagerly (Bevy's `while try_tick()`).

---

## 14. Spec and roadmap divergences

| # | Where | Issue | Fix |
|---|---|---|---|
| 1 | spec crate map | `bevy_extract` missing; `bevy_shape`, `bevy_curve` missing (0.20 splits) | Add `volery.pkg.extract` (sync + extract generic over sub-app label); add shape/curve rows or fold them into `math` explicitly |
| 2 | spec "Schedules" | Omits: `StateTransition` before `PreStartup` (startup list) and after `PreUpdate` (only with `StatesPlugin`); `Main`/`FixedMain`/`RunFixedMainLoop` are schedules themselves; editable `MainScheduleOrder`/`FixedMainScheduleOrder`; `RunFixedMainLoopSystems::{Before,FixedMainLoop,After}`; message swap in `First`; time update in `First` | Rewrite the list as the startup list plus the per-frame list, and name both order resources |
| 3 | spec "ExtractSchedule moves data into the render sub-app" | Extraction is generic; sub-apps update in hash-map order; main `clear_trackers` happens after extract | Describe sub-app update and extract per label |
| 4 | spec ECS "Errors" | Promises panic→error (0.20 does it) via per-thread recovery | V cannot; D8 = panics fatal. Record as a permanent divergence |
| 5 | spec Tasks "work-stealing pool" | Bevy uses smol `async-executor` (global + local queues); ECS main thread does not run compute tasks | Persistent pool + atomic batch claim (D12) |
| 6 | spec Settings "loaded at startup and saved on change" | Loaded at **plugin build**; **no autosave**; debounced or explicit save commands; TOML; opt-in | Correct the text; settings needs explicit registration (D13) |
| 7 | roadmap Phase 2 "Time wired in" | `TimePlugin` changes message-update policy (`Waiting` until FixedUpdate ran) | Include in Phase 2 scope and tests (`lib.rs:310`) |
| 8 | roadmap Phase 3 "delayed commands" under ECS | They live in `bevy_time` (`delayed_commands.rs`) | Put in `volery.pkg.time`, or keep in ECS and pass the clock in |
| 9 | roadmap Phase 2 "`Plugin` (a V interface, satisfied implicitly by any type with `build`)" | Plugins also need optional `ready/finish/cleanup/name/is_unique` | Interface for `build` + comptime method detection (verified) |
| 10 | roadmap Phase 2 "schedule runner for headless apps" | Default `RunMode::Loop{wait: None}` busy-spins; `DefaultPlugins` includes it only without `bevy_window` | Add `-d volery_headless`; tests use `run_once`/`run_loop` |
| 11 | spec log/diagnostic | Logging is process-global; `LogDiagnostics` output order is unspecified in Bevy | One global logger with a reset for tests; registration order in V |
| 12 | roadmap acceptance lists | Phase 3 lacks `state/custom_transitions`, `ecs/state_scoped`, `ecs/delayed_commands`, `time/*`, `transforms/*`, `async_tasks/*` | Add (see §15) |

---

## 15. Examples (from root `Cargo.toml` `[[example]]` entries)

| Area | Examples | Notes for porting |
|---|---|---|
| app | `app/empty`, `app/empty_defaults`, `app/headless` (needs `bevy_log`, no window), `app/plugin`, `app/plugin_group` (uses `DefaultPlugins` and `MinimalPlugins`), `app/custom_loop` (`set_runner` + stdin), `app/return_after_run`, `app/thread_pool_resources` (`TaskPoolOptions::with_num_threads(4)`), `app/logs`, `app/log_layers`, `app/log_layers_ecs`, `app/no_renderer`, `app/without_winit`, `app/drag_and_drop`, `app/headless_renderer`, `app/externally_driven_headless_renderer` (drives `SubApps` manually), `app/render_recovery`, `app/settings` (needs `bevy_settings`) | Headless candidates for Phase 2: `empty`, `headless`, `plugin`, `plugin_group`, `custom_loop`, `thread_pool_resources`, `logs` |
| state | `state/states`, `state/sub_states`, `state/computed_states`, `state/custom_transitions`; also `ecs/state_scoped` | All use `DefaultPlugins` with UI. Port the logic with a headless variant first |
| time | `time/time` (`MinimalPlugins`, stdin), `time/timers`, `time/virtual_time`; also `ecs/fixed_timestep`, `ecs/delayed_commands`, `movement/physics_in_fixed_timestep` | `time/time` is headless-ready |
| transforms | `transforms/3d_rotation`, `transforms/align`, `transforms/scale`, `transforms/transform`, `transforms/translation`; also `ecs/hierarchy`, `stress_tests/transform_hierarchy` | Need 3D rendering (Phase 7). Propagation tests and benchmarks come earlier |
| async_tasks | `async_tasks/async_compute` (`check_ready` polling), `async_tasks/async_channel_pattern` (detached tasks + crossbeam), `async_tasks/external_source_external_thread` (`std::thread` + bounded channel) | Become `Task[T].poll()`, detached jobs + `chan`, and `spawn` + `chan` |
| diagnostics | `diagnostics/log_diagnostics`, `diagnostics/custom_diagnostic`, `diagnostics/enabling_disabling_diagnostic` | `log_diagnostics` is listed for Phase 3 |
| extract | `ecs/extraction` | Phase 5 |
| other | `ecs/parallel_query`, `ecs/system_stepping`, `ecs/custom_schedule`, `window/persisting_window_settings` (settings) | |
