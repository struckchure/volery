# volery.pkg.app: Bevy test inventory (Phase 2, T1)

Every `#[test]` in Bevy 0.20.1's `crates/bevy_app/src` (54), classified on 2026-11-12 for [Phase 2](../docs/phases/phase-02-ecs-core-and-headless-app.md):

- **2**: in Phase 2 scope; **Task** is the Phase 2 task that ports it ([todo](../tasks/12-11-26-phase-02-ecs-core-and-headless-app-todo.md)).
- **3**, **4**, **5**: needs a feature from that phase (named in the note).
- **n/a**: tests a Rust-only mechanism (lifetimes, `ParamSet`, `NonSend`, `Drop` counting, derive output, trait impls) or one the V design replaces; the note says which.

"adapted" means the port changes how the test is written (for example a struct system instead of a function system) without changing what it checks. "spec gap" marks APIs added to the spec after this inventory (spec §2, "Added after the T1 inventory"). The task that ports a test ticks its **Done** cell (`[x]`); a test that turns out to need a later task's API moves to that task.

**Totals:** Phase 2: 27 · Phase 3: 20 · Phase 4: 0 · Phase 5: 2 · n/a: 5

**Phase 2 tests by task:** T11a: 24 · T11b: 3

## Summary by file

| File | Tests | 2 | 3 | 4 | 5 | n/a |
|---|---|---|---|---|---|---|
| [`app.rs`](#apprs) | 19 | 13 | 2 |  | 1 | 3 |
| [`plugin_group.rs`](#plugin_grouprs) | 16 | 14 |  |  |  | 2 |
| [`propagate.rs`](#propagaters) | 17 |  | 17 |  |  |  |
| [`sub_app.rs`](#sub_apprs) | 1 |  |  |  | 1 |  |
| [`task_pool_plugin.rs`](#task_pool_pluginrs) | 1 |  | 1 |  |  |  |

## `app.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `can_add_two_plugins` | 1693 | 2 | T11a | [x] | plugin array instead of tuple |
| `cant_add_twice_the_same_plugin` | 1699 | 2 | T11a | [x] | panics (spec: error with Bevy's message) |
| `can_add_twice_the_same_plugin_with_different_type_param` | 1704 | 2 | T11a | [x] | generic plugin instances keyed by full type |
| `can_add_twice_the_same_plugin_not_unique` | 1709 | 2 | T11a | [x] | is_unique() false allows duplicates |
| `cant_call_app_run_from_plugin_build` | 1715 | 2 | T11a | [x] | panics: run() inside build |
| `add_systems_should_create_schedule_if_it_does_not_exist` | 1744 | 2 | T11a | [x] | app.add_systems creates custom schedule |
| `test_is_plugin_added_works_during_finish` | 1754 | 2 | T11a | [x] | panics; needs is_plugin_added during finish |
| `test_get_added_plugins_works_during_finish_and_cleanup` | 1762 | 2 | T11a | [x] | needs get_added_plugins |
| `test_adding_plugin_works_during_finish` | 1770 | 2 | T11a | [x] | registry order incl. MainSchedulePlugin; names differ |
| `test_derive_app_label` | 1795 | n/a |  |  | derive/DynEq AppLabel; sub-app labels Phase 5 |
| `test_update_clears_trackers_once` | 1905 | 3 |  |  | RemovedComponents |
| `test_extract_sees_changes` | 1934 | 5 |  |  | SubApp and extract |
| `runner_returns_correct_exit_code` | 1960 | 2 | T11b | [x] | first error AppExit wins over Success |
| `regression_test_10385` | 1979 | 2 | T11b | [x] | custom set_runner owns update calls |
| `app_exit_size` | 2009 | n/a |  |  | Rust layout check of AppExit |
| `initializing_resources_from_world` | 2016 | n/a |  |  | init_non_send and FromWorld trait |
| `plugin_should_not_be_added_during_build_time` | 2046 | 2 | T11a | [x] | is_plugin_added false inside own build |
| `events_should_be_updated_once_per_update` | 2058 | 2 | T11b | [x] | message swap once per update; iter_current_update_messages |
| `auto_despawn_unused_registered_systems` | 2095 | 3 |  |  | register_tracked_system, one-shot systems |

## `plugin_group.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `contains` | 649 | 2 | T11a | [x] | needs contains[T] and enabled[T] |
| `basic_ordering` | 664 | 2 | T11a | [x] | builder order |
| `add_before` | 681 | 2 | T11a | [x] | add_before[T] |
| `try_add_before` | 698 | 2 | T11a | [x] | needs try_add_before returning error |
| `add_before_nonexistent` | 717 | 2 | T11a | [x] | panics with Bevy's message |
| `add_after` | 724 | 2 | T11a | [x] | add_after[T] |
| `try_add_after` | 741 | 2 | T11a | [x] | needs try_add_after returning error |
| `add_after_nonexistent` | 766 | 2 | T11a | [x] | panics with Bevy's message |
| `add_overwrite` | 773 | 2 | T11a | [x] | re-add replaces; try_add_*_overwrite variants |
| `readd` | 835 | 2 | T11a | [x] | re-add moves plugin to end |
| `readd_before` | 853 | 2 | T11a | [x] | add_before on existing plugin moves it |
| `readd_after` | 871 | 2 | T11a | [x] | add_after on existing plugin moves it |
| `add_basic_subgroup` | 889 | 2 | T11a | [x] | needs add_group |
| `add_conflicting_subgroup` | 909 | 2 | T11a | [x] | add_group merges duplicate plugins |
| `construct_nested_plugin_groups` | 954 | n/a |  |  | plugin_group! macro; builder add_group replaces |
| `construct_nested_plugin_groups_with_plugin_functions` | 985 | n/a |  |  | plugin_group! macro and fn-as-Plugin impl |

## `propagate.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `test_simple_propagate` | 383 | 3 |  |  | HierarchyPropagatePlugin (relationships) |
| `test_remove_propagate` | 411 | 3 |  |  | HierarchyPropagatePlugin (relationships) |
| `test_remove_and_reinsert_propagate` | 440 | 3 |  |  | HierarchyPropagatePlugin (relationships) |
| `test_remove_orphan` | 466 | 3 |  |  | HierarchyPropagatePlugin (relationships) |
| `test_reparented` | 494 | 3 |  |  | HierarchyPropagatePlugin (relationships) |
| `test_reparented_with_prior` | 524 | 3 |  |  | HierarchyPropagatePlugin (relationships) |
| `test_detach_and_reattach_propagates_to_descendants` | 553 | 3 |  |  | HierarchyPropagatePlugin (relationships) |
| `test_propagate_over` | 592 | 3 |  |  | HierarchyPropagatePlugin (relationships) |
| `test_remove_propagate_over` | 618 | 3 |  |  | HierarchyPropagatePlugin (relationships) |
| `test_propagate_over_parent_removed` | 668 | 3 |  |  | HierarchyPropagatePlugin (relationships) |
| `test_orphaned_propagate_over` | 700 | 3 |  |  | HierarchyPropagatePlugin (relationships) |
| `test_propagate_stop` | 737 | 3 |  |  | HierarchyPropagatePlugin (relationships) |
| `test_remove_propagate_stop` | 763 | 3 |  |  | HierarchyPropagatePlugin (relationships) |
| `test_intermediate_override` | 800 | 3 |  |  | HierarchyPropagatePlugin (relationships) |
| `test_filter` | 840 | 3 |  |  | HierarchyPropagatePlugin (relationships) |
| `test_removed_propagate_still_inherits` | 899 | 3 |  |  | HierarchyPropagatePlugin (relationships) |
| `test_reparent_respects_stop` | 933 | 3 |  |  | HierarchyPropagatePlugin (relationships) |

## `sub_app.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `sub_app_add_message_schedules_update_system` | 615 | 5 |  |  | sub-apps (render world) |

## `task_pool_plugin.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `runs_spawn_local_tasks` | 266 | 3 |  |  | TaskPoolPlugin (tasks) |
