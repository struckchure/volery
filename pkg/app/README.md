# volery.pkg.app

Bevy 0.20.1's `bevy_app` in V: `App`, plugins and plugin groups, the `Main` and `FixedMain` schedules, the schedule runner and `AppExit`. Built in [Phase 2](../docs/phases/phase-02-ecs-core-and-headless-app.md) (T11a, T11b); sub-apps arrive with the render world in Phase 5.

Status: T1 (test inventory), T11a (`App`, plugins, plugin groups) and T11b (`Main` / `FixedMain`, the schedule runner, `AppExit`, frame count, Ctrl-C) done: all 27 Phase 2 tests of `bevy_app` pass.

## Parity notes and divergences

- **`App`** (T11a) is a handle: copies share one `AppState` (world, runner, plugin registry). Its methods return the app so calls chain as in Bevy. A V bug (pinned in `spikes/v_capabilities/comptime_test.v`) runs a generic `mut` method called on a chained result on a copy of the receiver; with a handle, the copy changes the same app. `run()` does not consume the app (Rust moves it into the runner); the runner is `fn (mut a App) AppExit` and is reset to the default after `run`.
- **`Plugin`** (T11a) is an implicit interface with `build(mut a App)`. Bevy's default methods `ready`, `finish`, `cleanup`, `name` and `is_unique` are optional: `add_plugins` finds them by comptime and stores the plugin as a type-erased entry with a closure per method. A function `fn (mut a App)` is a plugin; its identity is the function's address, as each Rust fn item is its own type. Plugins are identified by type (`typeof[P]().idx`), so generic instances are different plugins, as in Bevy; `name()` defaults to the V type name (`app.PluginA`).
- **Tuples of plugins** become chained calls: `a.add_plugins(A{}).add_plugins(B{})`. `add_plugins` also takes a `PluginGroup` (any type with `build() PluginGroupBuilder`) or a `PluginGroupBuilder`.
- **`PluginGroupBuilder`** (T11a) is keyed by plugin type (`typeof[P]().idx`; T12 replaced type names, which V qualifies differently depending on the instantiating module: `app.FrameCountPlugin` in this module's tests, `volery.pkg.app.FrameCountPlugin` in a program). Its methods return a new builder (Rust consumes `self`), so earlier builders are unchanged. The `try_` forms return an error instead of Bevy's `Err((self, plugin))`; `add_before[X, P](p)` takes the target and plugin types explicitly, since V cannot infer one generic argument and take the other.
- **Panics** (T11a): adding a unique plugin twice and adding plugins after `finish` panic with Bevy's messages; `try_add_plugins` returns the same messages as errors, and the ported `#[should_panic]` tests use it. `update` and `run` panic while a plugin builds, as in Bevy.
- **Schedule labels** (T11b) are module constants: `app.startup`, `app.update`, `app.fixed_update` and so on; `Main` is `app.main_label`. `MainSchedulePlugin` adds `Main`, `FixedMain`, `RunFixedMainLoop`, `MainScheduleOrder` and `FixedMainScheduleOrder` as in Bevy; `Main` runs `RunMain`, an exclusive struct system whose `run_at_least_once` field is Bevy's `Local<bool>`. The `StateTransition` slots are filled by the states plugin in Phase 3; the gizmo set `TransformGizmoRenderStep` arrives with gizmos.
- **`ScheduleRunnerPlugin`** (T11b): `RunMode` is a sum type `RunLoop | RunOnce`; frames are timed with `volery.pkg.platform` instants and `time.sleep`.
- **`AppExit`** (T11b) is a struct with a `code` (0 is success) instead of Rust's enum with `NonZero<u8>`; `str()` prints `Success` / `Error(n)` like Bevy's `Debug`.
- **`FrameCountPlugin`** (T11b) lives in `app` until Phase 3 adds `volery.pkg.diagnostic`; Bevy's tuple field is `FrameCount.count`.
- **`TerminalCtrlCHandlerPlugin`** (T11b) installs a SIGINT handler with vlib's `os.signal_opt` (Bevy uses the `ctrlc` crate). Bevy's `register_exit_handler` list is left out until something needs it.
- **Shutdown hooks** (Phase 10 audio, T10d; no Bevy counterpart, where `Drop` releases devices): `add_shutdown_hook(key, hook) !` registers a main-thread hook under a unique key (from a plugin's `build`; not after `finish` or shutdown). `shutdown()` runs the hooks newest first, at most once per app; it does not clear the world, call plugin `cleanup` or quit SDL. `run_once`, `ScheduleRunnerPlugin` and the SDL runner call it on every return path (the SDL runner before destroying windows and quitting SDL), and `run()` calls it after any runner as a fallback. Apps that drive `update()` themselves call it. `run()` can still be called again; hooks do not run again.
- **`PanicHandlerPlugin`** (T11b) does nothing, as Bevy's does on native targets without `error_panic_hook`.

## Bevy tests

[`tests_inventory.md`](tests_inventory.md) classifies all 54 `#[test]`s of `bevy_app`: 27 are ported in Phase 2 (13 of `app.rs`, 14 of `plugin_group.rs`), 20 wait for Phase 3, 2 for Phase 5, and 5 test Rust-only mechanisms.

## Examples (T13a)

`examples/hello_world.v`, `examples/ecs/startup_system.v`, `examples/ecs/system_param.v`, `examples/app/headless.v`, `examples/app/plugin.v` and `examples/app/plugin_group.v` are Bevy's examples ported, each with a `.out` file. `tools/check.vsh` runs them (step `examples-run`) and compares stdout and stderr, with log timestamps removed, `NO_COLOR` set and `RUST_LOG` / `VOLERY_LOG` unset. Changes from Bevy, also noted in each file's header:

- `hello_world` prints nothing, as Bevy's does: it has no `LogPlugin`.
- `headless`: the looping app stops when its count reaches 180 (Bevy's loops forever); Bevy's `bevy_window` feature check is left out.
- `plugin`: time advances 1/60 s per frame (`TimeUpdateStrategy`), and the app exits after the third message.
- `plugin_group`: the app exits after three frames.

**V limits met while porting** (see `spikes/v_capabilities/README.md`): a system struct that a program declares but never adds can fail to compile (its param types are left undeclared), so remove unused systems; and a user type named like an ECS type (`Tick`) clashes inside `ecs.system`.

