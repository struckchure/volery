# volery.app

Bevy 0.20.1's `bevy_app` in V: `App`, plugins and plugin groups, the `Main` and `FixedMain` schedules, the schedule runner and `AppExit`. Built in [Phase 2](../docs/phases/phase-02-ecs-core-and-headless-app.md) (T11a, T11b); sub-apps arrive with the render world in Phase 5.

Status: T1 done (test inventory); the module code starts with T11a.

## Bevy tests

[`tests_inventory.md`](tests_inventory.md) classifies all 54 `#[test]`s of `bevy_app`: 27 are ported in Phase 2 (13 of `app.rs`, 14 of `plugin_group.rs`), 20 wait for Phase 3, 2 for Phase 5, and 5 test Rust-only mechanisms.
