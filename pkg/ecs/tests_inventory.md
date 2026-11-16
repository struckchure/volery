# volery.pkg.ecs: Bevy test inventory (Phase 2, T1)

Every `#[test]` in Bevy 0.20.1's `crates/bevy_ecs/src` (1022), classified on 2026-11-12 for [Phase 2](../docs/phases/phase-02-ecs-core-and-headless-app.md):

- **2**: in Phase 2 scope; **Task** is the Phase 2 task that ports it ([todo](../tasks/12-11-26-phase-02-ecs-core-and-headless-app-todo.md)).
- **3**, **4**, **5**: needs a feature from that phase (named in the note).
- **n/a**: tests a Rust-only mechanism (lifetimes, `ParamSet`, `NonSend`, `Drop` counting, derive output, trait impls) or one the V design replaces; the note says which.

"adapted" means the port changes how the test is written (for example a struct system instead of a function system) without changing what it checks. "spec gap" marks APIs added to the spec after this inventory (spec §2, "Added after the T1 inventory"). The task that ports a test ticks its **Done** cell (`[x]`); a test that turns out to need a later task's API moves to that task.

**Totals:** Phase 2: 267 · Phase 3: 596 · Phase 4: 32 · Phase 5: 0 · n/a: 127

**Phase 2 tests by task:** T2: 7 · T3a: 2 · T3b: 3 · T4a: 25 · T4b: 9 · T4c: 9 · T5a: 35 · T5b: 21 · T5c: 11 · T6: 12 · T7a: 37 · T7b: 12 · T7c: 20 · T8: 13 · T9: 3 · T10a: 29 · T10b: 20

## Summary by file

| File | Tests | 2 | 3 | 4 | 5 | n/a |
|---|---|---|---|---|---|---|
| [`bundle/remove.rs`](#bundleremovers) | 1 | 1 |  |  |  |  |
| [`bundle/tests.rs`](#bundletestsrs) | 11 | 2 | 9 |  |  |  |
| [`bundle/writer.rs`](#bundlewriterrs) | 1 |  |  | 1 |  |  |
| [`change_detection/mod.rs`](#change_detectionmodrs) | 11 | 5 |  | 1 |  | 5 |
| [`component/required.rs`](#componentrequiredrs) | 30 |  | 30 |  |  |  |
| [`entity/clone_entities.rs`](#entityclone_entitiesrs) | 31 |  | 31 |  |  |  |
| [`entity/entity_set.rs`](#entityentity_setrs) | 4 |  |  |  |  | 4 |
| [`entity/map_entities.rs`](#entitymap_entitiesrs) | 2 |  |  | 2 |  |  |
| [`entity/mod.rs`](#entitymodrs) | 10 | 7 |  |  |  | 3 |
| [`entity/remote_allocator.rs`](#entityremote_allocatorrs) | 5 |  | 5 |  |  |  |
| [`entity_disabling.rs`](#entity_disablingrs) | 2 | 2 |  |  |  |  |
| [`error/bevy_error.rs`](#errorbevy_errorrs) | 7 | 4 |  |  |  | 3 |
| [`event/mod.rs`](#eventmodrs) | 25 |  | 25 |  |  |  |
| [`hierarchy.rs`](#hierarchyrs) | 25 |  | 25 |  |  |  |
| [`intern.rs`](#internrs) | 6 |  |  |  |  | 6 |
| [`lib.rs`](#librs) | 75 | 52 | 9 | 2 |  | 12 |
| [`message/message_reader.rs`](#messagemessage_readerrs) | 1 | 1 |  |  |  |  |
| [`message/messages.rs`](#messagemessagesrs) | 2 | 2 |  |  |  |  |
| [`name.rs`](#namers) | 3 |  | 2 | 1 |  |  |
| [`observer/entity_cloning.rs`](#observerentity_cloningrs) | 1 |  | 1 |  |  |  |
| [`observer/mod.rs`](#observermodrs) | 50 |  | 50 |  |  |  |
| [`observer/runner.rs`](#observerrunnerrs) | 3 |  | 3 |  |  |  |
| [`query/access.rs`](#queryaccessrs) | 25 | 11 |  |  |  | 14 |
| [`query/access_iter.rs`](#queryaccess_iterrs) | 21 | 4 | 17 |  |  |  |
| [`query/builder.rs`](#querybuilderrs) | 9 |  | 9 |  |  |  |
| [`query/error.rs`](#queryerrorrs) | 1 | 1 |  |  |  |  |
| [`query/fetch.rs`](#queryfetchrs) | 15 | 3 | 7 |  |  | 5 |
| [`query/iter.rs`](#queryiterrs) | 8 | 1 | 7 |  |  |  |
| [`query/mod.rs`](#querymodrs) | 24 | 7 | 12 |  |  | 5 |
| [`query/state.rs`](#querystaters) | 32 | 5 | 27 |  |  |  |
| [`reflect/entity_commands.rs`](#reflectentity_commandsrs) | 8 |  |  | 8 |  |  |
| [`relationship/mod.rs`](#relationshipmodrs) | 14 |  | 14 |  |  |  |
| [`relationship/related_methods.rs`](#relationshiprelated_methodsrs) | 8 |  | 8 |  |  |  |
| [`relationship/relationship_source_collection.rs`](#relationshiprelationship_source_collectionrs) | 9 |  | 9 |  |  |  |
| [`resource.rs`](#resourcers) | 5 | 2 | 3 |  |  |  |
| [`schedule/condition.rs`](#scheduleconditionrs) | 7 |  | 7 |  |  |  |
| [`schedule/executor/mod.rs`](#scheduleexecutormodrs) | 33 | 10 | 19 |  |  | 4 |
| [`schedule/executor/multi_threaded.rs`](#scheduleexecutormulti_threadedrs) | 4 |  | 4 |  |  |  |
| [`schedule/graph/dag.rs`](#schedulegraphdagrs) | 8 | 7 | 1 |  |  |  |
| [`schedule/graph/graph_map.rs`](#schedulegraphgraph_maprs) | 2 | 2 |  |  |  |  |
| [`schedule/graph/tarjan_scc.rs`](#schedulegraphtarjan_sccrs) | 1 | 1 |  |  |  |  |
| [`schedule/mod.rs`](#schedulemodrs) | 52 | 17 | 34 |  |  | 1 |
| [`schedule/node.rs`](#schedulenoders) | 2 | 1 | 1 |  |  |  |
| [`schedule/schedule.rs`](#scheduleschedulers) | 61 | 12 | 49 |  |  |  |
| [`schedule/set.rs`](#schedulesetrs) | 5 | 3 |  |  |  | 2 |
| [`schedule/stepping.rs`](#schedulesteppingrs) | 27 |  | 27 |  |  |  |
| [`spawn.rs`](#spawnrs) | 5 |  | 5 |  |  |  |
| [`storage/blob_array.rs`](#storageblob_arrayrs) | 1 |  |  |  |  | 1 |
| [`storage/sparse_set.rs`](#storagesparse_setrs) | 2 | 2 |  |  |  |  |
| [`storage/table/mod.rs`](#storagetablemodrs) | 2 | 2 |  |  |  |  |
| [`system/access.rs`](#systemaccessrs) | 11 | 11 |  |  |  |  |
| [`system/builder.rs`](#systembuilderrs) | 20 |  | 20 |  |  |  |
| [`system/combinator.rs`](#systemcombinatorrs) | 4 |  | 4 |  |  |  |
| [`system/commands/mod.rs`](#systemcommandsmodrs) | 17 | 11 | 5 |  |  | 1 |
| [`system/function_system.rs`](#systemfunction_systemrs) | 1 |  |  |  |  | 1 |
| [`system/input.rs`](#systeminputrs) | 3 |  | 3 |  |  |  |
| [`system/mod.rs`](#systemmodrs) | 83 | 44 | 29 |  |  | 10 |
| [`system/observer_system.rs`](#systemobserver_systemrs) | 2 |  | 2 |  |  |  |
| [`system/query.rs`](#systemqueryrs) | 1 | 1 |  |  |  |  |
| [`system/system.rs`](#systemsystemrs) | 5 | 3 | 1 |  |  | 1 |
| [`system/system_name.rs`](#systemsystem_namers) | 4 |  | 4 |  |  |  |
| [`system/system_param.rs`](#systemsystem_paramrs) | 41 | 11 | 3 |  |  | 27 |
| [`system/system_registry.rs`](#systemsystem_registryrs) | 24 |  | 24 |  |  |  |
| [`template.rs`](#templaters) | 1 |  |  |  |  | 1 |
| [`world/command_queue.rs`](#worldcommand_queuers) | 9 | 1 | 2 |  |  | 6 |
| [`world/entity_access/mod.rs`](#worldentity_accessmodrs) | 69 | 9 | 44 | 11 |  | 5 |
| [`world/error.rs`](#worlderrorrs) | 1 |  | 1 |  |  |  |
| [`world/identifier.rs`](#worldidentifierrs) | 3 | 3 |  |  |  |  |
| [`world/mod.rs`](#worldmodrs) | 20 | 6 | 4 | 4 |  | 6 |
| [`world/reflect.rs`](#worldreflectrs) | 2 |  |  | 2 |  |  |
| [`world/spawn_batch.rs`](#worldspawn_batchrs) | 1 | 1 |  |  |  |  |
| [`world/unsafe_world_cell.rs`](#worldunsafe_world_cellrs) | 3 |  |  |  |  | 3 |

## `bundle/remove.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `sorted_remove` | 504 | 2 | T3b | [x] | internal sorted_remove helper |

## `bundle/tests.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `can_spawn_bundle_without_extract` | 63 | 3 |  |  | relationships (Children::spawn) |
| `component_hook_order_spawn_despawn` | 76 | 3 |  |  | component hooks |
| `component_hook_order_spawn_despawn_with_macro_hooks` | 92 | 3 |  |  | component hooks |
| `component_hook_order_insert_remove` | 103 | 3 |  |  | component hooks |
| `component_hook_order_replace` | 121 | 3 |  |  | component hooks |
| `component_hook_order_recursive` | 142 | 3 |  |  | component hooks |
| `component_hook_order_recursive_multiple` | 174 | 3 |  |  | component hooks |
| `insert_if_new` | 208 | 2 | T4c | [x] | spec gap: insert_if_new |
| `sparse_set_insert_if_new` | 230 | 2 | T4c | [x] | spec gap: insert_if_new on sparse components |
| `new_archetype_created` | 244 | 3 |  |  | observers (ArchetypeCreated) |
| `new_archetype_created_triggered_first` | 263 | 3 |  |  | observers (ArchetypeCreated, Insert) |

## `bundle/writer.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `write_component` | 186 | 4 |  |  | dynamic bundle writer (runtime component list), Name |

## `change_detection/mod.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `change_expiration` | 70 | 2 | T7a | [x] | adapted: struct system with @[optional] Single[Ref[C]]; MAX_CHANGE_AGE |
| `change_tick_wraparound` | 105 | 2 | T6 | [x] | needs settable world last_change_tick |
| `change_tick_scan` | 122 | 2 | T6 | [x] | check_change_ticks clamps to MAX_CHANGE_AGE |
| `mut_from_res_mut` | 152 | n/a |  |  | From<ResMut> for Mut conversion; trait impl |
| `mut_new` | 182 | 2 | T6 | [x] | Mut constructed from ticks; is_added/is_changed |
| `mut_from_non_send_mut` | 206 | n/a |  |  | NonSendMut conversion |
| `map_mut` | 236 | n/a |  |  | map_unchanged reference projection; V uses Mut.get_mut |
| `set_if_neq` | 277 | 2 | T6 | [x] | needs clear_trackers |
| `as_deref_mut` | 303 | n/a |  |  | DerefMut as_deref_mut; V has no deref |
| `mut_untyped_to_reflect` | 329 | 4 |  |  | reflection (ReflectFromPtr) |
| `mut_untyped_from_mut` | 369 | n/a |  |  | From<Mut> for MutUntyped conversion |

## `component/required.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `required_components` | 671 | 3 |  |  | required components |
| `generic_required_components` | 743 | 3 |  |  | required components |
| `required_components_spawn_nonexistent_hooks` | 763 | 3 |  |  | required components |
| `required_components_insert_existing_hooks` | 793 | 3 |  |  | required components |
| `required_components_take_leaves_required` | 823 | 3 |  |  | required components |
| `required_components_retain_keeps_required` | 838 | 3 |  |  | required components |
| `required_components_spawn_then_insert_no_overwrite` | 858 | 3 |  |  | required components |
| `dynamic_required_components` | 878 | 3 |  |  | required components |
| `remove_component_and_its_runtime_required_components` | 900 | 3 |  |  | required components |
| `remove_component_and_its_required_components` | 945 | 3 |  |  | required components |
| `remove_bundle_and_his_required_components` | 990 | 3 |  |  | required components |
| `runtime_required_components` | 1032 | 3 |  |  | required components |
| `runtime_required_components_override_1` | 1105 | 3 |  |  | required components |
| `runtime_required_components_override_2` | 1134 | 3 |  |  | required components |
| `runtime_required_components_propagate_up` | 1165 | 3 |  |  | required components |
| `runtime_required_components_propagate_up_even_more` | 1189 | 3 |  |  | required components |
| `runtime_required_components_deep_require_does_not_override_shallow_require` | 1214 | 3 |  |  | required components |
| `runtime_required_components_deep_require_does_not_override_shallow_require_deep_subtree_after_shallow` | 1243 | 3 |  |  | required components |
| `runtime_required_components_existing_archetype` | 1277 | 3 |  |  | required components |
| `runtime_required_components_fail_with_duplicate` | 1296 | 3 |  |  | required components |
| `required_components_bundle_priority` | 1314 | 3 |  |  | required components |
| `required_components_recursion_errors` | 1346 | 3 |  |  | required components |
| `required_components_self_errors` | 1364 | 3 |  |  | required components |
| `regression_19333` | 1373 | 3 |  |  | required components |
| `required_components_depth_first_2v1` | 1400 | 3 |  |  | required components |
| `required_components_depth_first_3v1` | 1427 | 3 |  |  | required components |
| `runtime_required_components_depth_first_2v1` | 1458 | 3 |  |  | required components |
| `runtime_required_components_propagate_metadata_alternate` | 1503 | 3 |  |  | required components |
| `runtime_required_components_propagate_metadata_chain` | 1547 | 3 |  |  | required components |
| `runtime_required_components_cyclic` | 1587 | 3 |  |  | required components |

## `entity/clone_entities.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `clone_entity_using_reflect` | 1489 | 3 |  |  | entity cloning |
| `clone_entity_using_reflect_all_paths` | 1515 | 3 |  |  | entity cloning |
| `read_source_component_reflect_should_return_none_on_invalid_reflect_from_ptr` | 1606 | 3 |  |  | entity cloning |
| `clone_entity_specialization` | 1639 | 3 |  |  | entity cloning |
| `clone_entity_using_reflect_should_skip_without_panic` | 1670 | 3 |  |  | entity cloning |
| `clone_with_reflect_from_world` | 1706 | 3 |  |  | entity cloning |
| `clone_entity_using_clone` | 1747 | 3 |  |  | entity cloning |
| `clone_entity_with_allow_filter` | 1766 | 3 |  |  | entity cloning |
| `clone_entity_with_deny_filter` | 1791 | 3 |  |  | entity cloning |
| `clone_entity_with_deny_filter_without_required_by` | 1821 | 3 |  |  | entity cloning |
| `clone_entity_with_deny_filter_if_new` | 1849 | 3 |  |  | entity cloning |
| `allow_and_allow_if_new_always_allows` | 1879 | 3 |  |  | entity cloning |
| `with_and_without_required_components_include_required` | 1905 | 3 |  |  | entity cloning |
| `clone_required_becoming_explicit` | 1938 | 3 |  |  | entity cloning |
| `required_not_cloned_because_requiring_missing` | 1966 | 3 |  |  | entity cloning |
| `clone_entity_with_required_components` | 1986 | 3 |  |  | entity cloning |
| `clone_entity_with_default_required_components` | 2013 | 3 |  |  | entity cloning |
| `clone_entity_with_missing_required_components` | 2042 | 3 |  |  | entity cloning |
| `skipped_required_components_counter_is_reset_on_early_return` | 2069 | 3 |  |  | entity cloning |
| `clone_entity_with_dynamic_components` | 2096 | 3 |  |  | entity cloning |
| `recursive_clone` | 2151 | 3 |  |  | entity cloning |
| `cloning_with_required_components_preserves_existing` | 2196 | 3 |  |  | entity cloning |
| `move_without_clone` | 2218 | 3 |  |  | entity cloning |
| `move_with_remove_hook` | 2243 | 3 |  |  | entity cloning |
| `move_with_deferred` | 2266 | 3 |  |  | entity cloning |
| `move_relationship` | 2299 | 3 |  |  | entity cloning |
| `move_hierarchy` | 2350 | 3 |  |  | entity cloning |
| `clone_relationship_with_data` | 2402 | 3 |  |  | entity cloning |
| `clone_linked_relationship_with_data` | 2453 | 3 |  |  | entity cloning |
| `move_relationship_with_data` | 2507 | 3 |  |  | entity cloning |
| `move_linked_relationship_with_data` | 2567 | 3 |  |  | entity cloning |

## `entity/entity_set.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `preserving_uniqueness` | 809 | n/a |  |  | UniqueEntityIter iterator adapters; aliasing proof by type |
| `nesting_queries` | 841 | n/a |  |  | iter_many_unique typing; aliasing proof by type |
| `entity_equivalent_map_test` | 878 | n/a |  |  | EntityEquivalent trait impl; maps keyed by to_bits |
| `entity_equivalent_set_test` | 896 | n/a |  |  | EntityEquivalent trait impl; maps keyed by to_bits |

## `entity/map_entities.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `entity_mapper` | 389 | 4 |  |  | MapEntities (scenes) |
| `world_scope_reserves_generations` | 418 | 4 |  |  | MapEntities (scenes) |

## `entity/mod.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `entity_niche_optimization` | 1240 | n/a |  |  | Option niche layout |
| `entity_bits_roundtrip` | 1245 | 2 | T2 | [x] |  |
| `entity_const` | 1257 | 2 | T2 | [x] | adapted: const fns become plain calls; index stored inverted |
| `entity_comparison` | 1280 | 2 | T2 | [x] |  |
| `entity_hash_keeps_similar_ids_together` | 1421 | n/a |  |  | EntityHash hasher; V maps keyed by to_bits |
| `entity_hash_id_bitflip_affects_high_7_bits` | 1438 | n/a |  |  | EntityHash hasher; V maps keyed by to_bits |
| `entity_generation_is_approximately_ordered` | 1457 | 2 | T2 | [x] | spec gap: EntityGeneration cmp_approx, after_versions, DIFF_MAX |
| `entity_debug` | 1475 | 2 | T2 | [x] | PLACEHOLDER prints as PLACEHOLDER |
| `entity_display` | 1486 | 2 | T2 | [x] | adapted: padding via string interpolation |
| `allocator` | 1503 | 2 | T2 | [x] | needs alloc_many |

## `entity/remote_allocator.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `chunk_capacity_sums` | 1096 | 3 |  |  | remote entity reservation |
| `chunk_indexing` | 1109 | 3 |  |  | remote entity reservation |
| `buffer_len_encoding` | 1131 | 3 |  |  | remote entity reservation |
| `uniqueness` | 1146 | 3 |  |  | remote entity reservation |
| `allocation_order_correctness` | 1173 | 3 |  |  | remote entity reservation |

## `entity_disabling.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `filters_modify_access` | 255 | 2 | T5b | [x] | needs DefaultQueryFilters.modify_access over FilteredAccess with/without sets |
| `multiple_disabling_components` | 322 | 2 | T5a | [x] | adapted: drop EntityRef/EntityMut lines; needs register_disabling_component; ?&Disabled not a mention |

## `error/bevy_error.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `filtered_backtrace_test` | 720 | n/a |  |  | Rust backtrace filtering |
| `downcasting` | 814 | 2 | T7c | [x] | adapted: cause matched with `is` instead of downcast |
| `bevy_error_macro` | 834 | n/a |  |  | bevy_error! macro compile check |
| `bevy_bail_macro` | 848 | n/a |  |  | bail! macro; V returns error directly |
| `bevy_ensure_macro` | 869 | 2 | T7c | [x] | adapted: ensure! as plain checks; default severity panic |
| `context` | 895 | 2 | T7c | [x] | context chaining and "Caused by:" display format |
| `context_downcasting` | 925 | 2 | T7c | [x] | adapted: context keeps cause matchable with `is` |

## `event/mod.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `test_events` | 487 | 3 |  |  | events and observers |
| `test_events_clear_and_read` | 602 | 3 |  |  | events and observers |
| `test_events_drain_and_read` | 607 | 3 |  |  | events and observers |
| `test_events_write_default` | 616 | 3 |  |  | events and observers |
| `test_write_events_ids` | 625 | 3 |  |  | events and observers |
| `test_event_registry_can_add_and_remove_events_to_world` | 664 | 3 |  |  | events and observers |
| `test_events_update_drain` | 680 | 3 |  |  | events and observers |
| `test_events_empty` | 705 | 3 |  |  | events and observers |
| `test_events_extend_impl` | 722 | 3 |  |  | events and observers |
| `test_event_cursor_read` | 734 | 3 |  |  | events and observers |
| `test_event_cursor_read_mut` | 754 | 3 |  |  | events and observers |
| `test_event_cursor_clear` | 787 | 3 |  |  | events and observers |
| `test_event_cursor_len_update` | 798 | 3 |  |  | events and observers |
| `test_event_cursor_len_current` | 814 | 3 |  |  | events and observers |
| `test_event_cursor_iter_len_updated` | 825 | 3 |  |  | events and observers |
| `test_event_cursor_len_empty` | 842 | 3 |  |  | events and observers |
| `test_event_cursor_len_filled` | 849 | 3 |  |  | events and observers |
| `test_event_cursor_par_read` | 858 | 3 |  |  | events and observers |
| `test_event_cursor_par_read_mut` | 900 | 3 |  |  | events and observers |
| `ensure_reader_readonly` | 940 | 3 |  |  | events and observers |
| `test_event_reader_iter_last` | 947 | 3 |  |  | events and observers |
| `test_event_mutator_iter_last` | 978 | 3 |  |  | events and observers |
| `test_event_reader_iter_nth` | 1009 | 3 |  |  | events and observers |
| `test_event_mutator_iter_nth` | 1035 | 3 |  |  | events and observers |
| `test_derive_entity_event` | 1061 | 3 |  |  | events and observers |

## `hierarchy.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `hierarchy` | 534 | 3 |  |  | ChildOf / Children |
| `with_children` | 582 | 3 |  |  | ChildOf / Children |
| `add_children` | 605 | 3 |  |  | ChildOf / Children |
| `insert_children` | 619 | 3 |  |  | ChildOf / Children |
| `insert_child` | 648 | 3 |  |  | ChildOf / Children |
| `insert_children_index_bound` | 672 | 3 |  |  | ChildOf / Children |
| `detach_children` | 708 | 3 |  |  | ChildOf / Children |
| `detach_child` | 728 | 3 |  |  | ChildOf / Children |
| `self_parenting_invalid` | 747 | 3 |  |  | ChildOf / Children |
| `missing_parent_invalid` | 758 | 3 |  |  | ChildOf / Children |
| `reinsert_same_parent` | 770 | 3 |  |  | ChildOf / Children |
| `spawn_children` | 783 | 3 |  |  | ChildOf / Children |
| `spawn_many_children` | 790 | 3 |  |  | ChildOf / Children |
| `replace_children` | 826 | 3 |  |  | ChildOf / Children |
| `replace_children_with_nothing` | 857 | 3 |  |  | ChildOf / Children |
| `insert_same_child_twice` | 874 | 3 |  |  | ChildOf / Children |
| `replace_with_difference` | 892 | 3 |  |  | ChildOf / Children |
| `replace_with_difference_on_empty` | 959 | 3 |  |  | ChildOf / Children |
| `replace_with_difference_totally_new_children` | 974 | 3 |  |  | ChildOf / Children |
| `replace_children_order` | 1026 | 3 |  |  | ChildOf / Children |
| `replace_children_duplicates` | 1050 | 3 |  |  | ChildOf / Children |
| `replace_diff_invariant_overlapping_unrelate_with_relate` | 1097 | 3 |  |  | ChildOf / Children |
| `replace_diff_invariant_overlapping_unrelate_with_newly` | 1119 | 3 |  |  | ChildOf / Children |
| `replace_diff_invariant_newly_not_subset` | 1144 | 3 |  |  | ChildOf / Children |
| `child_replace_hook_skip` | 1160 | 3 |  |  | ChildOf / Children |

## `intern.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `zero_sized_type` | 192 | n/a |  |  | Rust static interning by pointer; labels are interned values (T10a own tests) |
| `fieldless_enum` | 217 | n/a |  |  | Rust static interning by pointer; labels are interned values (T10a own tests) |
| `static_sub_strings` | 248 | n/a |  |  | Rust static interning by pointer; labels are interned values (T10a own tests) |
| `same_interned_instance` | 271 | n/a |  |  | Rust static interning by pointer; labels are interned values (T10a own tests) |
| `same_interned_content` | 284 | n/a |  |  | Rust static interning by pointer; labels are interned values (T10a own tests) |
| `different_interned_content` | 299 | n/a |  |  | Rust static interning by pointer; labels are interned values (T10a own tests) |

## `lib.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `random_access` | 219 | 2 | T4a | [x] |  |
| `bundle_derive` | 241 | 2 | T4a | [x] | needs take[Bundle] and a bundle field-ignore attribute (spec gap) |
| `spawning_with_manual_entity_allocation` | 373 | 2 | T4c | [x] | spec gap: spawn_at, despawn_no_free, allocator alloc/free on World |
| `despawn_table_storage` | 406 | 2 | T4a | [x] |  |
| `despawn_mixed_storage` | 420 | 2 | T4a | [x] |  |
| `query_all` | 435 | 2 | T5a | [x] |  |
| `query_all_for_each` | 455 | 2 | T5c | [x] | adapted: for_each closure via each() |
| `query_single_component` | 475 | 2 | T5a | [x] |  |
| `stateful_query_handles_new_archetype` | 489 | 2 | T5a | [x] | query state picks up archetypes created after it |
| `query_single_component_for_each` | 503 | 2 | T5c | [x] | adapted: for_each via each() |
| `par_for_each_dense` | 519 | 3 |  |  | par_iter (multi-threaded) |
| `par_for_each_sparse` | 541 | 3 |  |  | par_iter (multi-threaded) |
| `query_missing_component` | 561 | 2 | T5a | [x] |  |
| `query_sparse_component` | 569 | 2 | T5a | [x] |  |
| `query_filter_with` | 582 | 2 | T5a | [x] |  |
| `query_filter_with_for_each` | 595 | 2 | T5c | [x] | adapted: for_each via each() |
| `query_filter_with_sparse` | 609 | 2 | T5a | [x] |  |
| `query_filter_with_sparse_for_each` | 623 | 2 | T5c | [x] | adapted: for_each via each() |
| `query_filter_without` | 637 | 2 | T5a | [x] |  |
| `query_optional_component_table` | 650 | 2 | T5a | [x] |  |
| `query_optional_component_sparse` | 666 | 2 | T5a | [x] |  |
| `query_optional_component_sparse_no_match` | 689 | 2 | T5a | [x] |  |
| `add_remove_components` | 705 | 2 | T4a | [x] |  |
| `table_add_remove_many` | 762 | 2 | T4a | [x] |  |
| `sparse_set_add_remove_many` | 789 | 2 | T4a | [x] |  |
| `remove_missing` | 810 | 2 | T4a | [x] | take of absent component returns none |
| `spawn_batch` | 817 | 2 | T4a | [x] |  |
| `query_get` | 830 | 2 | T5a | [x] |  |
| `query_get_works_across_sparse_removal` | 848 | 2 | T5a | [x] | regression: get after sparse removal |
| `remove_tracking` | 871 | 3 |  |  | removal detection (world.removed, RemovedComponents) |
| `added_tracking` | 942 | 2 | T6 | [x] | needs World.clear_trackers / last_change_tick (spec gap) |
| `added_queries` | 992 | 2 | T6 | [x] | needs clear_trackers; Added filters combined |
| `changed_trackers` | 1022 | 2 | T6 | [x] | needs clear_trackers; re-insert keeps Added, sets Changed |
| `changed_trackers_sparse` | 1127 | 2 | T6 | [x] | sparse-set ticks move with archetype; needs clear_trackers |
| `empty_spawn` | 1223 | 2 | T4a | [x] |  |
| `changed_query` | 1232 | 2 | T6 | [x] | needs clear_trackers |
| `resource` | 1250 | 2 | T4b | [x] | needs World.is_resource_added/changed; resource id stable on remove |
| `remove` | 1327 | 2 | T4a | [x] | remove with a bundle containing absent components |
| `take` | 1365 | 2 | T4a | [x] | take[Bundle] returns the values |
| `non_send` | 1418 | n/a |  |  | NonSend; replaced by Phase 3 main-thread flag |
| `non_send_points_to_distinct_data` | 1427 | n/a |  |  | NonSend; replaced by Phase 3 main-thread flag |
| `non_send_panic` | 1437 | n/a |  |  | NonSend thread check; replaced by main-thread flag |
| `exact_size_query` | 1448 | 2 | T5a | [x] | adapted: ExactSizeIterator len() -> count() |
| `duplicate_components_panic` | 1461 | 2 | T4a | [x] | panics: duplicate component check at bundle first use |
| `ref_and_mut_query_panic` | 1468 | 2 | T5a | [x] | panics: B0001 conflict within one query |
| `entity_ref_and_mut_query_panic` | 1475 | 3 |  |  | EntityRef query term |
| `mut_and_ref_query_panic` | 1482 | 2 | T5a | [x] | panics: B0001 conflict within one query |
| `mut_and_entity_ref_query_panic` | 1489 | 3 |  |  | EntityRef query term |
| `entity_ref_and_entity_mut_query_panic` | 1496 | 3 |  |  | EntityRef/EntityMut query terms |
| `entity_mut_and_entity_mut_query_panic` | 1503 | 3 |  |  | EntityMut query term |
| `entity_ref_and_entity_ref_query_no_panic` | 1509 | 3 |  |  | EntityRef query term |
| `mut_and_mut_query_panic` | 1516 | 2 | T5a | [x] | panics: B0001 conflict within one query |
| `multiple_worlds_same_query_iter` | 1523 | 2 | T5a | [x] | panics: query state used with another world (needs WorldId) |
| `query_filters_dont_collide_with_fetches` | 1532 | 2 | T5a | [x] | Changed[A] filter does not conflict with mut A |
| `filtered_query_access` | 1538 | 2 | T5a | [x] | needs comparable FilteredAccess; filter reads join access |
| `multiple_worlds_same_query_get` | 1557 | 2 | T5a | [x] | panics: query state used with another world (needs WorldId) |
| `multiple_worlds_same_query_for_each` | 1567 | 2 | T5c | [x] | panics: other world; adapted: for_each via each() |
| `resource_scope` | 1576 | n/a |  |  | resource_scope splits borrows; V holds resource_mut and world together |
| `resource_scope_unwind` | 1589 | n/a |  |  | resource_scope with catch_unwind; borrow-splitting, no unwinding in V |
| `resource_scope_resources_cleared` | 1608 | n/a |  |  | resource_scope borrow-splitting; no V counterpart |
| `non_send_drop_from_different_thread` | 1621 | n/a |  |  | NonSend and Drop across threads |
| `non_send_drop_from_same_thread` | 1644 | n/a |  |  | NonSend and Drop counting |
| `insert_overwrite_drop` | 1662 | n/a |  |  | Drop counting; GC frees values |
| `insert_overwrite_drop_sparse` | 1675 | n/a |  |  | Drop counting; GC frees values |
| `clear_entities` | 1691 | 2 | T4b | [x] | clear_entities also removes resources (resource entities) |
| `test_is_archetypal_size_hints` | 1724 | n/a |  |  | Iterator::size_hint; V has no size_hint |
| `insert_batch` | 1758 | 2 | T4c | [x] | spec gap: World.insert_batch |
| `insert_batch_same_archetype` | 1790 | 2 | T4c | [x] | spec gap: insert_batch, Query.get_many |
| `insert_batch_if_new` | 1810 | 2 | T4c | [x] | spec gap: insert_batch_if_new |
| `try_insert_batch` | 1842 | 2 | T4c | [x] | spec gap: try_insert_batch error listing entities |
| `try_insert_batch_if_new` | 1866 | 2 | T4c | [x] | spec gap: try_insert_batch_if_new |
| `map_struct_entities` | 1901 | 4 |  |  | MapEntities derive (#[entities]) |
| `map_enum_entities` | 1943 | 4 |  |  | MapEntities derive (#[entities]) |
| `clone_entities` | 2037 | 3 |  |  | entity cloning (clone_behavior) |
| `queue_register_component_toctou` | 2081 | n/a |  |  | threaded component registration race |

## `message/message_reader.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `test_populated_message_reader` | 206 | 2 | T9 | [x] | spec gap: PopulatedMessageReader (skips when no messages) |

## `message/messages.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `iter_current_update_messages_iterates_over_current_messages` | 403 | 2 | T9 | [x] | iter_current_update_messages not listed in spec |
| `write_batch_iter_size_hint` | 435 | 2 | T9 | [x] | adapted: check returned id count; size_hint is Rust iterator |

## `name.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `test_display_of_debug_name` | 294 | 3 |  |  | Name component (with diagnostic, Phase 3) |
| `test_name_hash_is_fixed` | 308 | 3 |  |  | Name component (with diagnostic, Phase 3) |
| `test_serde_name` | 321 | 4 |  |  | serde (scenes) |

## `observer/entity_cloning.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `clone_entity_with_observer` | 90 | 3 |  |  | observers, cloning |

## `observer/mod.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `observer_order_spawn_despawn` | 535 | 3 |  |  | observers |
| `observer_order_insert_remove` | 555 | 3 |  |  | observers |
| `observer_order_insert_remove_sparse` | 577 | 3 |  |  | observers |
| `observer_order_replace` | 599 | 3 |  |  | observers |
| `observer_order_recursive` | 619 | 3 |  |  | observers |
| `observer_trigger_ref` | 656 | 3 |  |  | observers |
| `observer_multiple_listeners` | 669 | 3 |  |  | observers |
| `observer_multiple_events` | 684 | 3 |  |  | observers |
| `observer_multiple_components` | 707 | 3 |  |  | observers |
| `observer_despawn` | 723 | 3 |  |  | observers |
| `observer_despawn_archetype_flags` | 736 | 3 |  |  | observers |
| `observer_multiple_matches` | 759 | 3 |  |  | observers |
| `observer_entity_routing` | 772 | 3 |  |  | observers |
| `observer_multiple_targets` | 795 | 3 |  |  | observers |
| `observer_dynamic_component` | 890 | 3 |  |  | observers |
| `observer_dynamic_trigger` | 910 | 3 |  |  | observers |
| `observer_fully_dynamic_trigger` | 946 | 3 |  |  | observers |
| `observer_fully_dynamic_trigger_targets` | 1002 | 3 |  |  | observers |
| `observer_fully_dynamic_trigger_targets_components` | 1093 | 3 |  |  | observers |
| `observer_propagating` | 1202 | 3 |  |  | observers |
| `observer_propagating_redundant_dispatch_same_entity` | 1232 | 3 |  |  | observers |
| `observer_propagating_redundant_dispatch_parent_child` | 1260 | 3 |  |  | observers |
| `observer_propagating_halt` | 1288 | 3 |  |  | observers |
| `observer_propagating_join` | 1313 | 3 |  |  | observers |
| `observer_propagating_no_next` | 1348 | 3 |  |  | observers |
| `observer_propagating_parallel_propagation` | 1364 | 3 |  |  | observers |
| `observer_propagating_world` | 1407 | 3 |  |  | observers |
| `observer_propagating_world_skipping` | 1425 | 3 |  |  | observers |
| `observer_modifies_relationship` | 1448 | 3 |  |  | observers |
| `observer_on_remove_during_despawn_spawn_empty` | 1465 | 3 |  |  | observers |
| `observer_invalid_params` | 1486 | 3 |  |  | observers |
| `observer_apply_deferred_from_param_set` | 1502 | 3 |  |  | observers |
| `observer_caller_location_event` | 1521 | 3 |  |  | observers |
| `observer_caller_location_command_archetype_move` | 1535 | 3 |  |  | observers |
| `observer_watch_entities` | 1551 | 3 |  |  | observers |
| `unregister_global_observer` | 1571 | 3 |  |  | observers |
| `unregister_entity_observer` | 1585 | 3 |  |  | observers |
| `unregister_component_observer` | 1600 | 3 |  |  | observers |
| `observer_run_condition_true` | 1618 | 3 |  |  | observers |
| `observer_run_condition_false` | 1635 | 3 |  |  | observers |
| `observer_run_condition_chained` | 1652 | 3 |  |  | observers |
| `observer_run_condition_re_evaluated` | 1679 | 3 |  |  | observers |
| `observer_run_condition_result_bool` | 1700 | 3 |  |  | observers |
| `observer_conditions_and_change_detection` | 1728 | 3 |  |  | observers |
| `entity_observer_with_run_condition` | 1778 | 3 |  |  | observers |
| `observer_builder_run_if` | 1803 | 3 |  |  | observers |
| `observer_new_old_archetypes` | 1825 | 3 |  |  | observers |
| `despawning_observer_removes_observed_by` | 1879 | 3 |  |  | observers |
| `despawning_observer_removes_observed_by_repeated` | 1903 | 3 |  |  | observers |
| `observer_system_despawns_observer` | 1930 | 3 |  |  | observers |

## `observer/runner.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `test_fallible_observer` | 140 | 3 |  |  | observers |
| `test_fallible_observer_ignored_errors` | 152 | 3 |  |  | observers |
| `exclusive_system_cannot_be_observer` | 181 | 3 |  |  | observers |

## `query/access.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `test_access_clone` | 1371 | n/a |  |  | Rust Clone impl; V copies structs by value |
| `test_access_clone_from` | 1391 | n/a |  |  | Rust clone_from impl; V copies structs by value |
| `test_filtered_access_clone` | 1421 | n/a |  |  | Rust Clone impl; V copies structs by value |
| `test_filtered_access_clone_from` | 1440 | n/a |  |  | Rust clone_from impl; V copies structs by value |
| `test_access_filters_clone` | 1466 | n/a |  |  | Rust Clone impl; V copies structs by value |
| `test_access_filters_clone_from` | 1481 | n/a |  |  | Rust clone_from impl; V copies structs by value |
| `test_filtered_access_set_clone` | 1503 | n/a |  |  | Rust Clone impl; V copies structs by value |
| `test_filtered_access_set_from` | 1519 | n/a |  |  | Rust clone_from impl; V copies structs by value |
| `read_all_access_conflicts` | 1543 | 2 | T5b | [x] | read-all from WorldAccess default section |
| `access_get_conflicts` | 1567 | 2 | T5b | [x] | conflict ids reported for B0001 message |
| `filtered_combined_access` | 1598 | 2 | T5b | [x] |  |
| `filtered_access_extend` | 1617 | 2 | T5b | [x] | with/without merged when query plan combines terms |
| `filtered_access_extend_or` | 1648 | 2 | T5b | [x] | Or filter sets in access; spec lists only with/without |
| `try_iter_component_access_simple` | 1701 | 2 | T5b | [x] | adapted: list plan's read/write/archetypal (Has) ids |
| `try_iter_component_access_unbounded_write_all` | 1729 | n/a |  |  | inverted-bitset internals; Volery uses read-all/write-all flags |
| `try_iter_component_access_unbounded_read_all` | 1752 | n/a |  |  | inverted-bitset internals; Volery uses read-all/write-all flags |
| `invertible_union_tests` | 1783 | n/a |  |  | inverted-bitset internals, no Volery counterpart |
| `invertible_union_with_different_lengths` | 1826 | n/a |  |  | inverted-bitset internals, no Volery counterpart |
| `invertible_difference_tests` | 1843 | n/a |  |  | inverted-bitset internals, no Volery counterpart |
| `invertible_intersection_tests` | 1886 | n/a |  |  | inverted-bitset internals, no Volery counterpart |
| `component_id_set_insert_remove_clear` | 1929 | 2 | T5b | [x] | adapted: Volery's component id set behind access sets |
| `component_id_set_remove_out_of_range` | 1965 | 2 | T5b | [x] | adapted: Volery's component id set behind access sets |
| `component_id_set_is_subset_is_disjoint` | 1979 | 2 | T5b | [x] | adapted: Volery's component id set behind access sets |
| `component_id_set_union_intersection_difference` | 1999 | 2 | T5b | [x] | adapted: Volery's component id set behind access sets |
| `component_id_set_union_intersection_difference_with` | 2017 | 2 | T5b | [x] | adapted: Volery's component id set behind access sets |

## `query/access_iter.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `simple_compatible` | 357 | 2 | T5b | [x] | intra-query: two read fields of one component allowed |
| `conflict_component_read_conflicts_write` | 365 | 2 | T5b | [x] | panics; intra-query conflict check (spec silent) |
| `conflict_component_write_conflicts_read` | 371 | 2 | T5b | [x] | panics; intra-query conflict check (spec silent) |
| `conflict_component_write_conflicts_write` | 377 | 2 | T5b | [x] | panics; intra-query conflict check (spec silent) |
| `entity_ref_compatible` | 382 | 3 |  |  | EntityRef query term |
| `entity_ref_conflicts_component_write` | 390 | 3 |  |  | EntityRef query term |
| `component_write_conflicts_entity_ref` | 396 | 3 |  |  | EntityRef query term |
| `entity_mut_conflicts_component_read` | 402 | 3 |  |  | EntityMut query term |
| `component_read_conflicts_entity_mut` | 408 | 3 |  |  | EntityMut query term |
| `entity_mut_conflicts_component_write` | 414 | 3 |  |  | EntityMut query term |
| `component_write_conflicts_entity_mut` | 420 | 3 |  |  | EntityMut query term |
| `entity_mut_conflicts_entity_ref` | 426 | 3 |  |  | EntityRef/EntityMut query terms |
| `entity_ref_conflicts_entity_mut` | 432 | 3 |  |  | EntityRef/EntityMut query terms |
| `entity_ref_except_compatible` | 437 | 3 |  |  | EntityRefExcept query term |
| `entity_ref_except_conflicts_component_write` | 450 | 3 |  |  | EntityRefExcept query term |
| `component_write_conflicts_entity_ref_except` | 456 | 3 |  |  | EntityRefExcept query term |
| `entity_mut_except_compatible` | 461 | 3 |  |  | EntityMutExcept query term |
| `entity_mut_except_conflicts_component_read` | 473 | 3 |  |  | EntityMutExcept query term |
| `component_read_conflicts_entity_mut_except` | 479 | 3 |  |  | EntityMutExcept query term |
| `entity_mut_except_conflicts_component_write` | 485 | 3 |  |  | EntityMutExcept query term |
| `component_write_conflicts_entity_mut_except` | 491 | 3 |  |  | EntityMutExcept query term |

## `query/builder.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `builder_with_without_static` | 297 | 3 |  |  | QueryBuilder (dynamic queries) |
| `builder_with_without_dynamic` | 316 | 3 |  |  | QueryBuilder (dynamic queries) |
| `builder_or` | 338 | 3 |  |  | QueryBuilder (dynamic queries) |
| `builder_transmute` | 372 | 3 |  |  | QueryBuilder (dynamic queries) |
| `builder_static_components` | 385 | 3 |  |  | QueryBuilder (dynamic queries) |
| `builder_dynamic_components` | 406 | 3 |  |  | QueryBuilder (dynamic queries) |
| `builder_provide_access` | 432 | 3 |  |  | QueryBuilder (dynamic queries) |
| `builder_static_dense_dynamic_sparse` | 522 | 3 |  |  | QueryBuilder (dynamic queries) |
| `builder_dynamic_can_be_dense` | 544 | 3 |  |  | QueryBuilder (dynamic queries) |

## `query/error.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `query_does_not_match` | 51 | 2 | T5a | [x] | QueryDoesNotMatch carries entity and archetype id |

## `query/fetch.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `world_query_struct_variants` | 4319 | n/a |  |  | derive output; D1 struct queries replace QueryData derive |
| `world_query_phantom_data` | 4339 | n/a |  |  | derive output (PhantomData generic query) |
| `derive_release_state` | 4352 | n/a |  |  | ReleaseStateQueryData trait-impl proof |
| `read_only_field_visibility` | 4489 | n/a |  |  | derived ReadOnly variant; D1 read-only fields replace it |
| `world_query_metadata_collision` | 4515 | n/a |  |  | derive-macro name collision |
| `test_entity_ref_query_with_ticks` | 4543 | 3 |  |  | EntityRef query term with Ref ticks |
| `test_contiguous_query_data` | 4570 | 2 | T5c | [x] | adapted: chunks()/chunks_mut() replace contiguous_iter |
| `sparse_set_contiguous_query` | 4633 | 2 | T5c | [x] | chunks must reject sparse-set queries (spec silent) |
| `any_of_contiguous_test` | 4647 | 3 |  |  | AnyOf |
| `option_contiguous_test` | 4686 | 2 | T5c | [x] | adapted: chunks with ?&T field (spec silent on optional) |
| `contiguous_par_iter_basic_test` | 4722 | 3 |  |  | par_iter (contiguous) |
| `contiguous_par_iter_single_table_scheduling_test` | 4770 | 3 |  |  | par_iter batching |
| `contiguous_par_iter_multi_table_scheduling_test` | 4819 | 3 |  |  | par_iter batching |
| `contiguous_par_iter_table_job_limit_test` | 4934 | 3 |  |  | par_iter batching |
| `contiguous_par_iter_failure_test` | 5049 | 3 |  |  | par_iter (contiguous) on sparse sets |

## `query/iter.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `query_iter_sorts` | 3316 | 3 |  |  | query sort |
| `query_iter_sort_after_next` | 3391 | 3 |  |  | query sort |
| `query_iter_sort_after_next_dense` | 3421 | 3 |  |  | query sort |
| `empty_query_iter_sort_after_next_does_not_panic` | 3450 | 3 |  |  | query sort |
| `query_iter_cursor_state_non_empty_after_next` | 3475 | 2 | T5c | [x] | adapted: assert cursor rows loaded after first next |
| `query_iter_many_sorts` | 3509 | 3 |  |  | query sort on iter_many |
| `query_iter_many_sort_doesnt_panic_after_next` | 3612 | 3 |  |  | query sort on iter_many |
| `query_iter_many_sorts_duplicate_entities_no_ub` | 3637 | 3 |  |  | query sort on iter_many |

## `query/mod.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `query` | 145 | 2 | T5a | [x] |  |
| `query_filtered_exactsizeiterator_len` | 162 | 2 | T5c | [x] | adapted: drop iter_combinations; check len/count with nested Or |
| `query_iter_combinations` | 312 | 3 |  |  | iter_combinations |
| `query_filtered_iter_combinations` | 355 | 3 |  |  | iter_combinations |
| `query_iter_combinations_sparse` | 430 | 3 |  |  | iter_combinations |
| `get_many_only_mut_checks_duplicates` | 449 | 2 | T5a | [x] | needs read-only get_many (spec lists only get_many_mut) |
| `multi_storage_query` | 461 | 2 | T5a | [x] | sparse and table components in one query |
| `any_query` | 483 | 3 |  |  | AnyOf |
| `has_query` | 500 | 2 | T5a | [x] |  |
| `self_conflicting_worldquery` | 518 | 2 | T5a | [x] | panics; two mut fields of one component (spec silent) |
| `derived_worldqueries` | 531 | n/a |  |  | derive vs tuple equivalence; V has only struct queries |
| `many_entities` | 715 | 2 | T5c | [x] | iter_many yields Results in 0.20; spec says matches only |
| `mut_to_immut_query_methods_have_immut_item` | 757 | n/a |  |  | ReadOnly item type proof; D1 has one item struct |
| `par_iter_mut_change_detection` | 794 | 3 |  |  | par_iter_mut change ticks regression |
| `par_iter_many_unique_visits_each_listed_entity_once` | 822 | 3 |  |  | par_iter_many_unique |
| `query_data_derive_where_clause` | 861 | n/a |  |  | derive-macro where-clause regression |
| `summary_tick_is_disabled_by_default` | 890 | 3 |  |  | summary ticks |
| `summary_tick_is_enabled_via_an_attribute` | 907 | 3 |  |  | summary ticks |
| `summary_tick_is_updated_when_archetypes_change` | 925 | 3 |  |  | summary ticks |
| `summary_tick_is_updated_when_archetypes_change_on_remove` | 947 | 3 |  |  | summary ticks |
| `summary_ticks_reflect_changes_to_multiple_instances_of_a_component` | 962 | 3 |  |  | summary ticks |
| `summary_ticks_reflect_changes_to_a_single_instance_of_a_component` | 1000 | 3 |  |  | summary ticks |
| `query_data_derive_contiguous_tuple` | 1019 | n/a |  |  | derive-macro contiguous attribute regression |
| `query_data_derive_empty` | 1037 | n/a |  |  | derive-macro empty struct regression |

## `query/state.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `right_world_get` | 2119 | 2 | T5a | [x] | panics; query state checks world id (spec silent) |
| `right_world_get_many` | 2129 | 2 | T5a | [x] | panics; query state checks world id (spec silent) |
| `right_world_get_many_mut` | 2139 | 2 | T5a | [x] | panics; query state checks world id (spec silent) |
| `can_transmute_to_more_general` | 2160 | 3 |  |  | transmute |
| `cannot_get_data_not_in_original_query` | 2173 | 3 |  |  | transmute |
| `can_transmute_empty_tuple` | 2187 | 3 |  |  | transmute |
| `can_transmute_immut_fetch` | 2198 | 3 |  |  | transmute |
| `can_transmute_mut_fetch` | 2211 | 3 |  |  | transmute |
| `can_transmute_entity_mut` | 2221 | 3 |  |  | transmute, EntityMut term |
| `can_generalize_with_option` | 2230 | 3 |  |  | transmute |
| `cannot_transmute_to_include_data_not_in_original_query` | 2241 | 3 |  |  | transmute; panics |
| `cannot_transmute_immut_to_mut` | 2253 | 3 |  |  | transmute; panics |
| `cannot_transmute_option_to_immut` | 2263 | 3 |  |  | transmute; panics |
| `cannot_transmute_entity_ref` | 2275 | 3 |  |  | transmute, EntityRef term; panics |
| `can_transmute_filtered_entity` | 2284 | 3 |  |  | transmute, FilteredEntityRef |
| `can_transmute_added` | 2300 | 3 |  |  | transmute |
| `can_transmute_changed` | 2320 | 3 |  |  | transmute |
| `cannot_transmute_changed_without_access` | 2341 | 3 |  |  | transmute; panics |
| `cannot_transmute_mutable_after_readonly` | 2351 | 3 |  |  | transmute_lens; panics |
| `transmute_with_different_world` | 2367 | 3 |  |  | transmute; panics |
| `transmute_from_sparse_to_dense` | 2379 | 3 |  |  | transmute |
| `transmute_from_dense_to_sparse` | 2400 | 3 |  |  | transmute |
| `transmute_to_or_filter` | 2425 | 3 |  |  | transmute |
| `dense_query_over_option_is_buggy` | 2451 | 3 |  |  | transmute from EntityRef |
| `join` | 2478 | 3 |  |  | join |
| `join_with_get` | 2493 | 3 |  |  | join |
| `cannot_join_wrong_fetch` | 2511 | 3 |  |  | join; panics |
| `cannot_join_wrong_filter` | 2521 | 3 |  |  | join; panics |
| `cannot_join_mutable_after_readonly` | 2530 | 3 |  |  | join; panics |
| `join_to_filtered_entity_mut` | 2544 | 3 |  |  | join, FilteredEntityMut |
| `query_respects_default_filters` | 2558 | 2 | T5a | [x] | adapted: drop Allow case; needs custom disabling components |
| `query_default_filters_updates_is_dense` | 2598 | 2 | T5a | [x] | dense flag with custom disabling component (spec silent) |

## `reflect/entity_commands.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `insert_reflected` | 453 | 4 |  |  | reflection |
| `insert_reflected_with_registry` | 497 | 4 |  |  | reflection |
| `remove_reflected` | 529 | 4 |  |  | reflection |
| `remove_reflected_with_registry` | 556 | 4 |  |  | reflection |
| `insert_reflect_bundle` | 587 | 4 |  |  | reflection |
| `insert_reflect_bundle_with_registry` | 615 | 4 |  |  | reflection |
| `remove_reflected_bundle` | 647 | 4 |  |  | reflection |
| `remove_reflected_bundle_with_registry` | 683 | 4 |  |  | reflection |

## `relationship/mod.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `custom_relationship` | 808 | 3 |  |  | relationships |
| `self_relationship_fails_by_default` | 825 | 3 |  |  | relationships |
| `self_relationship_succeeds_with_allow_self_referential` | 842 | 3 |  |  | relationships |
| `self_relationship_removal_with_allow_self_referential` | 861 | 3 |  |  | relationships |
| `relationship_with_missing_target_fails` | 883 | 3 |  |  | relationships |
| `relationship_with_multiple_non_target_fields_compiles` | 901 | 3 |  |  | relationships |
| `relationship_target_with_multiple_non_target_fields_compiles` | 926 | 3 |  |  | relationships |
| `relationship_with_multiple_unnamed_non_target_fields_compiles` | 952 | 3 |  |  | relationships |
| `parent_child_relationship_with_custom_relationship` | 973 | 3 |  |  | relationships |
| `spawn_batch_with_relationship` | 1030 | 3 |  |  | relationships |
| `insert_batch_with_relationship` | 1048 | 3 |  |  | relationships |
| `dynamically_traverse_hierarchy` | 1060 | 3 |  |  | relationships |
| `relationship_accessor` | 1106 | 3 |  |  | relationships |
| `component_hooks_compatibility` | 1208 | 3 |  |  | relationships |

## `relationship/related_methods.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `insert_and_remove_recursive` | 681 | 3 |  |  | relationships |
| `remove_all_related` | 720 | 3 |  |  | relationships |
| `replace_related_works` | 735 | 3 |  |  | relationships |
| `add_related_keeps_relationship_data` | 762 | 3 |  |  | relationships |
| `insert_related_keeps_relationship_data` | 796 | 3 |  |  | relationships |
| `replace_related_keeps_relationship_data` | 832 | 3 |  |  | relationships |
| `replace_related_keeps_relationship_target_data` | 877 | 3 |  |  | relationships |
| `despawn_related_observers_can_access_relationship_data` | 907 | 3 |  |  | relationships |

## `relationship/relationship_source_collection.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `vec_relationship_source_collection` | 592 | 3 |  |  | relationships |
| `smallvec_relationship_source_collection` | 613 | 3 |  |  | relationships |
| `entity_relationship_source_collection` | 634 | 3 |  |  | relationships |
| `vec_ordered_relationship_source_collection` | 655 | 3 |  |  | relationships |
| `smallvec_ordered_relationship_source_collection` | 678 | 3 |  |  | relationships |
| `one_to_one_relationships` | 701 | 3 |  |  | relationships |
| `entity_index_map` | 734 | 3 |  |  | relationships |
| `one_to_one_relationship_shared_target` | 772 | 3 |  |  | relationships |
| `one_to_one_relationship_reinsert` | 806 | 3 |  |  | relationships |

## `resource.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `unique_resource_entities` | 235 | 2 | T4b | [x] | adapted: typed insert/remove for *_by_id; resource entity stable |
| `is_resource_presence` | 287 | 2 | T4b | [x] | IsResource marker; removal and duplicate cleanup (hooks in Bevy) |
| `derive_resource_component_features` | 338 | 3 |  |  | component hooks, immutable components on resources |
| `derive_resource_require_features` | 358 | 3 |  |  | required components on resources |
| `get_multiple_dynamic_resources` | 379 | 3 |  |  | SystemParamBuilder, FilteredEntityRef |

## `schedule/condition.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `run_condition` | 1678 | 3 |  |  | run conditions |
| `combinators_with_maybe_failing_condition` | 1705 | 3 |  |  | run conditions |
| `run_condition_combinators` | 1951 | 3 |  |  | run conditions |
| `multiple_run_conditions` | 1977 | 3 |  |  | run conditions |
| `multiple_run_conditions_is_and_operation` | 1994 | 3 |  |  | run conditions |
| `distributive_run_if_compiles` | 2026 | 3 |  |  | run conditions |
| `run_if_error_contains_system` | 2044 | 3 |  |  | run conditions |

## `schedule/executor/mod.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `single_and_populated_skipped_and_run_singlethreaded` | 361 | 2 | T10b | [x] | Single/Populated skip in executor |
| `single_and_populated_skipped_and_run_multithreaded` | 368 | 2 | T10b | [x] | adapted: run on single-threaded executor |
| `missing_resource_panics_single_threaded` | 400 | 2 | T10b | [x] | panics via default error handler |
| `missing_resource_panics_multi_threaded` | 411 | 2 | T10b | [x] | adapted: single-threaded executor; panics |
| `piped_systems_first_system_skipped` | 421 | 3 |  |  | piping and In |
| `piped_system_second_system_skipped` | 443 | 3 |  |  | piping and In |
| `piped_system_first_system_panics` | 467 | 3 |  |  | piping and In |
| `piped_system_second_system_panics` | 484 | 3 |  |  | piping and In |
| `piped_system_skip_and_panic` | 502 | 3 |  |  | piping and In |
| `piped_system_panic_and_skip` | 520 | 3 |  |  | piping and In |
| `piped_system_panic_and_panic` | 539 | 3 |  |  | piping and In |
| `piped_system_skip_and_skip` | 557 | 3 |  |  | piping and In |
| `function_system_validation_failure_is_error` | 636 | 2 | T7c | [x] | run_system_once returns Failed on missing Res |
| `function_system_validation_skip` | 648 | 2 | T7c | [x] | run_system_once returns Skipped for Single |
| `function_system_validation_success` | 660 | 2 | T7c | [x] | struct system instead of fn |
| `adapter_system_validation_failure` | 670 | 3 |  |  | system.map adapter (piping family) |
| `adapter_system_validation_skip` | 684 | 3 |  |  | system.map adapter (piping family) |
| `pipe_system_validation_failure_in_first` | 698 | 3 |  |  | piping and In |
| `pipe_system_validation_failure_in_second` | 713 | 3 |  |  | piping and In |
| `pipe_system_validation_skip_in_first` | 728 | 3 |  |  | piping and In |
| `pipe_system_validation_skip_in_second` | 743 | 3 |  |  | piping and In |
| `builder_system_validation_failure` | 759 | 3 |  |  | SystemParamBuilder |
| `builder_system_validation_skip` | 771 | 3 |  |  | SystemParamBuilder |
| `dyn_system_param_validation_failure` | 783 | 3 |  |  | DynSystemParam, SystemParamBuilder |
| `dyn_system_param_validation_skip` | 796 | 3 |  |  | DynSystemParam, SystemParamBuilder |
| `dyn_system_param_validation_success` | 809 | 3 |  |  | DynSystemParam, SystemParamBuilder |
| `exclusive_system_validation_failure` | 823 | n/a |  |  | exclusive param besides World; Volery allows only WorldAccess |
| `exclusive_system_validation_success` | 835 | 2 | T7c | [x] | Local becomes struct field beside WorldAccess |
| `validation_skips_system_in_schedule_singlethreaded` | 847 | 2 | T10b | [x] | Skipped system body not run |
| `validation_skips_system_in_schedule_multithreaded` | 854 | 2 | T10b | [x] | adapted: run on single-threaded executor |
| `param_set_validation_skip` | 882 | n/a |  |  | ParamSet left out in V |
| `param_set_validation_failure` | 896 | n/a |  |  | ParamSet left out in V |
| `param_set_validation_success` | 910 | n/a |  |  | ParamSet left out in V |

## `schedule/executor/multi_threaded.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `skipped_systems_notify_dependents` | 951 | 3 |  |  | multi-threaded executor |
| `exclusive_system_reporting_send_releases_the_local_thread` | 972 | 3 |  |  | multi-threaded executor |
| `check_spawn_exclusive_system_task_miri` | 999 | 3 |  |  | multi-threaded executor |
| `panic_to_error` | 1008 | 3 |  |  | multi-threaded executor |

## `schedule/graph/dag.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `mark_dirty` | 746 | 2 | T10a | [x] | internal DAG dirty flag |
| `toposort` | 770 | 2 | T10a | [x] | internal DAG toposort |
| `analyze` | 787 | 2 | T10a | [x] | reachability, redundant edges, cross dependencies |
| `group_by_key` | 911 | 2 | T10a | [x] | set-to-systems grouping |
| `flatten` | 933 | 2 | T10a | [x] | flatten sets into system edges |
| `flatten_undirected` | 959 | 3 |  |  | undirected flatten serves ambiguity detection |
| `overlapping_groups` | 988 | 2 | T10a | [x] | backs sets_have_order_but_intersect error |
| `disjoint_groups` | 1004 | 2 | T10a | [x] | backs sets_have_order_but_intersect error |

## `schedule/graph/graph_map.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `node_order_preservation` | 563 | 2 | T10a | [x] | insertion order; swap-remove only matters for removal |
| `strongly_connected_components` | 611 | 2 | T10a | [x] | Tarjan SCC order; spec says Kahn |

## `schedule/graph/tarjan_scc.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `a_b_c_a` | 264 | 2 | T10a | [x] | Tarjan SCC for cycle reporting |

## `schedule/mod.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `run_system` | 97 | 2 | T10b | [x] | closure system becomes struct with tag field |
| `run_exclusive_system` | 110 | 2 | T10b | [x] | exclusive system via WorldAccess field |
| `exclusive_system_change_detection` | 123 | 2 | T10b | [x] | exclusive system sees resource change ticks |
| `failed_systems_should_update_change_ticks` | 149 | 2 | T7c | [x] | ticks advance even when run() returns error |
| `parallel_execution` | 173 | 3 |  |  | multi-threaded executor, task pool barrier |
| `order_systems` | 199 | 2 | T10a | [x] | before/after, in_set, configure_sets after first run |
| `order_exclusive_systems` | 237 | 2 | T10a | [x] | ordering exclusive systems |
| `add_systems_correct_order` | 254 | 2 | T10a | [x] | chain mixing exclusive systems |
| `add_systems_correct_order_nested` | 275 | 2 | T10a | [x] | needs nested unchained groups inside chain |
| `system_with_condition_bool` | 329 | 3 |  |  | run conditions |
| `system_with_condition_result_bool` | 349 | 3 |  |  | run conditions returning Result; FallbackErrorHandler |
| `systems_with_distributive_condition` | 371 | 3 |  |  | distributive_run_if |
| `run_exclusive_system_with_condition` | 397 | 3 |  |  | run conditions |
| `multiple_conditions_on_system` | 417 | 3 |  |  | run conditions |
| `multiple_conditions_on_system_sets` | 435 | 3 |  |  | run conditions on sets |
| `systems_nested_in_system_sets` | 455 | 3 |  |  | run conditions on sets |
| `system_conditions_and_change_detection` | 475 | 3 |  |  | run conditions with change detection |
| `system_set_conditions_and_change_detection` | 523 | 3 |  |  | set run conditions with change detection |
| `mixed_conditions_and_change_detection` | 573 | 3 |  |  | run conditions |
| `dependency_loop` | 629 | 2 | T10a | [x] | self-edge loop error from configure_sets |
| `dependency_loop_from_chain` | 643 | 2 | T10a | [x] | chain_sets with same set twice gives loop error |
| `dependency_cycle` | 657 | 2 | T10a | [x] | cycle errors for sets and flattened systems |
| `hierarchy_loop` | 689 | 2 | T10a | [x] | set in_set itself; needs set nesting |
| `hierarchy_cycle` | 703 | 2 | T10a | [x] | set hierarchy cycle error; needs set nesting |
| `system_type_set_ambiguity` | 720 | 2 | T10a | [x] | adapted: drop ambiguous_with half; type-set ordering error |
| `configure_system_type_set` | 762 | 2 | T10a | [x] | panics: configuring a system type set |
| `hierarchy_redundancy` | 769 | 3 |  |  | build settings hierarchy_detection LogLevel |
| `cross_dependency` | 798 | 2 | T10a | [x] | error: set both in_set and after same set |
| `sets_have_order_but_intersect` | 813 | 2 | T10a | [x] | error: system in two ordered sets |
| `ambiguity` | 838 | 3 |  |  | ambiguity detection |
| `one_of_everything` | 903 | 3 |  |  | ambiguity detection |
| `read_only` | 920 | 3 |  |  | ambiguity detection |
| `read_world` | 950 | 3 |  |  | ambiguity detection |
| `resources` | 970 | 3 |  |  | ambiguity detection |
| `nonsend` | 983 | n/a |  |  | NonSend ambiguity; main-thread flag replaces NonSend |
| `components` | 996 | 3 |  |  | ambiguity detection |
| `filtered_components` | 1009 | 3 |  |  | ambiguity detection |
| `events` | 1025 | 3 |  |  | ambiguity detection |
| `resource_mut_and_entity_ref` | 1043 | 3 |  |  | ambiguity detection with EntityRef |
| `resource_and_entity_mut` | 1066 | 3 |  |  | ambiguity detection with EntityMut |
| `write_component_and_entity_ref` | 1090 | 3 |  |  | ambiguity detection with EntityRef |
| `read_component_and_entity_mut` | 1103 | 3 |  |  | ambiguity detection with EntityMut |
| `exclusive` | 1116 | 3 |  |  | ambiguity detection |
| `before_and_after` | 1137 | 3 |  |  | ambiguity detection |
| `ignore_all_ambiguities` | 1154 | 3 |  |  | ambiguous_with_all |
| `ambiguous_with_label` | 1171 | 3 |  |  | ambiguous_with |
| `ambiguous_with_system` | 1191 | 3 |  |  | ambiguous_with |
| `correct_ambiguities` | 1210 | 3 |  |  | ambiguity reporting |
| `anonymous_set_name` | 1283 | 3 |  |  | ambiguity reporting, run_if |
| `ignore_component_resource_ambiguities` | 1320 | 3 |  |  | allow_ambiguous_resource/component |
| `single_threaded_executor` | 1375 | 3 |  |  | stepping |
| `multi_threaded_executor` | 1381 | 3 |  |  | stepping, multi-threaded executor |

## `schedule/node.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `systems` | 927 | 2 | T10a | [x] | internal Systems store; run conditions list stays empty |
| `system_sets` | 952 | 3 |  |  | internal SystemSets store with run conditions |

## `schedule/schedule.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `unchanged_auto_insert_apply_deferred_has_no_effect` | 1971 | 3 |  |  | chain_ignore_deferred |
| `ambiguous_with_not_breaking_run_conditions` | 2012 | 3 |  |  | ambiguous_with and set run_if |
| `inserts_a_sync_point` | 2029 | 2 | T10b | [x] | counts sync point node in executable |
| `explicit_sync_point_used_as_auto_sync_point` | 2046 | 2 | T10b | [x] | needs explicit ApplyDeferred system reused as sync |
| `conditional_explicit_sync_point_not_used_as_auto_sync_point` | 2064 | 3 |  |  | run_if on ApplyDeferred |
| `conditional_explicit_sync_point_not_used_as_auto_sync_point_condition_on_chain` | 2082 | 3 |  |  | run_if on chain |
| `conditional_explicit_sync_point_not_used_as_auto_sync_point_condition_on_system_set` | 2100 | 3 |  |  | run_if on set |
| `conditional_explicit_sync_point_not_used_as_auto_sync_point_condition_on_nested_system_set` | 2122 | 3 |  |  | run_if on nested set |
| `merges_sync_points_into_one` | 2148 | 2 | T10b | [x] | parallel group shares one sync point; nested groups |
| `adds_multiple_consecutive_syncs` | 2182 | 2 | T10b | [x] | one sync point per deferred edge |
| `do_not_consider_ignore_deferred_before_exclusive_system` | 2200 | 3 |  |  | chain_ignore_deferred |
| `bubble_sync_point_through_ignore_deferred_node` | 2224 | 3 |  |  | chain_ignore_deferred |
| `disable_auto_sync_points` | 2257 | 2 | T10b | [x] | needs auto_insert_apply_deferred=false build setting |
| `system_to_system_after` | 2304 | 3 |  |  | after_ignore_deferred |
| `system_to_system_before` | 2314 | 3 |  |  | before_ignore_deferred |
| `set_to_system_after` | 2324 | 3 |  |  | after_ignore_deferred |
| `set_to_system_before` | 2333 | 3 |  |  | before_ignore_deferred |
| `set_to_set_after` | 2342 | 3 |  |  | after_ignore_deferred |
| `set_to_set_before` | 2354 | 3 |  |  | before_ignore_deferred |
| `only_chain_outside` | 2389 | 3 |  |  | second half chain_ignore_deferred; first half Phase 2 |
| `chain_first` | 2436 | 3 |  |  | second half chain_ignore_deferred; first half Phase 2 |
| `chain_second` | 2491 | 3 |  |  | second half chain_ignore_deferred; first half Phase 2 |
| `chain_all` | 2552 | 3 |  |  | second half chain_ignore_deferred; first half Phase 2 |
| `add_systems_to_existing_schedule` | 2628 | 2 | T10b | [x] | Schedules.add_systems, world.run_schedule |
| `add_systems_to_non_existing_schedule` | 2648 | 2 | T10b | [x] | Schedules.add_systems creates missing schedule |
| `configure_set_on_existing_schedule` | 2672 | 2 | T10b | [x] | Schedules.configure_sets with chained sets |
| `configure_set_on_new_schedule` | 2710 | 2 | T10b | [x] | Schedules.configure_sets creates schedule |
| `test_default_error_handler` | 2745 | 3 |  |  | FallbackErrorHandler resource |
| `get_a_system_key` | 2773 | 2 | T10a | [x] | needs graph systems_in_set query for type set |
| `get_system_keys_in_set` | 2789 | 2 | T10a | [x] | needs graph systems_in_set query |
| `get_system_keys_with_same_name` | 2806 | 2 | T10a | [x] | type set holds both instances |
| `remove_a_system` | 2822 | 3 |  |  | remove_systems_in_set, ScheduleCleanupPolicy |
| `remove_multiple_systems` | 2842 | 3 |  |  | remove_systems_in_set |
| `remove_a_system_with_dependencies` | 2862 | 3 |  |  | remove_systems_in_set |
| `remove_a_system_and_still_ordered` | 2883 | 3 |  |  | remove_systems_in_set, ambiguity check |
| `remove_a_set_and_still_ordered` | 2908 | 3 |  |  | remove_systems_in_set, ambiguity check |
| `build_pass_iteration_order` | 2936 | 3 |  |  | build passes |
| `schedule_builds_randomly_with_shuffler` | 2991 | 3 |  |  | debug schedule randomisation |
| `chain_weak_adds_no_edges_for_non_conflicting_systems` | 3088 | 3 |  |  | chain_weak |
| `chain_weak_orders_conflicting_systems_with_finish_edge` | 3109 | 3 |  |  | chain_weak |
| `chain_weak_keeps_finish_dependency_for_deferred` | 3123 | 3 |  |  | chain_weak |
| `chain_weak_keeps_finish_dependency_for_exclusive` | 3145 | 3 |  |  | chain_weak |
| `chain_weak_between_non_conflicting_sets_adds_no_edges` | 3161 | 3 |  |  | chain_weak |
| `chain_weak_between_sets_fans_out_conflict_edges` | 3181 | 3 |  |  | chain_weak |
| `before_weak_between_non_conflicting_sets_adds_no_edges` | 3206 | 3 |  |  | before_weak |
| `after_weak_orders_conflicting_sets_with_finish_edge` | 3226 | 3 |  |  | after_weak |
| `before_weak_keeps_finish_dependency_for_deferred` | 3247 | 3 |  |  | before_weak |
| `before_weak_orders_conflicting_systems` | 3270 | 3 |  |  | before_weak |
| `chain_weak_orders_conflicting_systems` | 3298 | 3 |  |  | chain_weak |
| `chain_weak_materializes_transitive_conflict_edge` | 3320 | 3 |  |  | chain_weak |
| `weak_chain_leaves_explicit_strict_edge_intact` | 3340 | 3 |  |  | chain_weak |
| `weak_ordering_keeps_edge_shared_with_strict_ordering` | 3368 | 3 |  |  | weak ordering |
| `strict_chain_after_weak_group_waits_for_whole_group` | 3391 | 3 |  |  | weak ordering |
| `chain_weak_orders_writer_before_system_with_conflicting_condition` | 3407 | 3 |  |  | chain_weak, run conditions |
| `chain_weak_orders_system_with_conflicting_condition_before_writer` | 3423 | 3 |  |  | chain_weak, run conditions |
| `chain_weak_orders_writer_before_set_with_conflicting_condition` | 3439 | 3 |  |  | chain_weak, run conditions |
| `weak_set_ordering_with_ignore_deferred_adds_no_sync_point` | 3463 | 3 |  |  | weak ordering, ignore_deferred |
| `weak_edge_after_ignore_deferred_edge_gets_bubbled_sync_point` | 3494 | 3 |  |  | weak ordering, ignore_deferred |
| `chain_ignore_deferred_around_weak_group_fans_out_without_sync_point` | 3524 | 3 |  |  | chain_ignore_deferred, weak |
| `chain_weak_between_ignore_deferred_groups_drops_edge_between_them` | 3549 | 3 |  |  | chain_weak, chain_ignore_deferred |
| `ignore_deferred_still_syncs_before_exclusive_system_in_weak_chain` | 3572 | 3 |  |  | chain_weak, ignore_deferred |

## `schedule/set.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `test_schedule_label` | 308 | 2 | T10b | [x] | interned labels distinct; world.add_schedule/run_schedule |
| `test_derive_schedule_label` | 340 | n/a |  |  | derive/DynEq; interned schedule_label values replace |
| `test_derive_system_set` | 448 | n/a |  |  | derive/DynEq; ecs.set(enum value) replaces |
| `system_set_matches_default_system_set` | 547 | 2 | T10a | [x] | system_set[T]() equals system's default set |
| `system_set_matches_default_system_set_exclusive` | 556 | 2 | T10a | [x] | same for exclusive (WorldAccess) system |

## `schedule/stepping.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `stepping_disabled` | 947 | 3 |  |  | stepping |
| `unknown_schedule` | 958 | 3 |  |  | stepping |
| `disabled_always_run` | 968 | 3 |  |  | stepping |
| `waiting_always_run` | 981 | 3 |  |  | stepping |
| `step_always_run` | 994 | 3 |  |  | stepping |
| `continue_always_run` | 1008 | 3 |  |  | stepping |
| `disabled_never_run` | 1022 | 3 |  |  | stepping |
| `waiting_never_run` | 1034 | 3 |  |  | stepping |
| `step_never_run` | 1047 | 3 |  |  | stepping |
| `continue_never_run` | 1061 | 3 |  |  | stepping |
| `disabled_breakpoint` | 1075 | 3 |  |  | stepping |
| `waiting_breakpoint` | 1088 | 3 |  |  | stepping |
| `step_breakpoint` | 1101 | 3 |  |  | stepping |
| `continue_breakpoint` | 1127 | 3 |  |  | stepping |
| `continue_step_continue_with_breakpoint` | 1147 | 3 |  |  | stepping |
| `clear_breakpoint` | 1170 | 3 |  |  | stepping |
| `clear_system` | 1190 | 3 |  |  | stepping |
| `clear_schedule` | 1207 | 3 |  |  | stepping |
| `set_behavior_then_clear_schedule` | 1227 | 3 |  |  | stepping |
| `clear_schedule_then_set_behavior` | 1246 | 3 |  |  | stepping |
| `multiple_calls_per_frame_continue` | 1266 | 3 |  |  | stepping |
| `multiple_calls_per_frame_step` | 1292 | 3 |  |  | stepping |
| `step_duplicate_systems` | 1306 | 3 |  |  | stepping |
| `step_run_if_false` | 1338 | 3 |  |  | stepping |
| `remove_schedule` | 1399 | 3 |  |  | stepping |
| `schedules` | 1416 | 3 |  |  | stepping |
| `verify_cursor` | 1465 | 3 |  |  | stepping |

## `spawn.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `spawn` | 652 | 3 |  |  | related spawning (children) |
| `spawn_iter` | 675 | 3 |  |  | related spawning (children) |
| `spawn_with` | 698 | 3 |  |  | related spawning (children) |
| `with_related` | 723 | 3 |  |  | related spawning (children) |
| `with_one_related` | 754 | 3 |  |  | related spawning (children) |

## `storage/blob_array.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `make_sure_zst_components_get_dropped` | 569 | n/a |  |  | Drop of ZST components |

## `storage/sparse_set.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `sparse_set` | 865 | 2 | T3b | [x] |  |
| `sparse_sets` | 914 | 2 | T3b | [x] |  |

## `storage/table/mod.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `only_one_empty_table` | 871 | 2 | T3a | [x] | only one empty table, id 0 |
| `table` | 883 | 2 | T3a | [x] | needs power-of-two capacity growth (256 for 200) |

## `system/access.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `check_default_access` | 303 | 2 | T7b | [x] | adapted: system access kinds none/shared/exclusive |
| `check_shared_access` | 320 | 2 | T7b | [x] | adapted: system access kinds none/shared/exclusive |
| `check_exclusive_access` | 339 | 2 | T7b | [x] | adapted: WorldAccess in mut: = exclusive |
| `check_compatibility` | 358 | 2 | T7b | [x] | exclusive system conflicts with any shared access |
| `conflict_reporting` | 382 | 2 | T7b | [x] | exclusive vs shared reports all-conflict |
| `require_shared_access_panics_on_exclusive` | 416 | 2 | T7b | [x] | panics; exclusive plus other params rejected at init |
| `require_exclusive_access_panics_on_shared` | 423 | 2 | T7b | [x] | panics; exclusive plus other params rejected at init |
| `require_exclusive_access_panics_on_exclusive` | 430 | 2 | T7b | [x] | panics; two WorldAccess fields rejected at init |
| `try_add_returns_correctly` | 436 | 2 | T7b | [x] | adding query access to exclusive system errors |
| `conversion_to_access_sets` | 451 | 2 | T7b | [x] | exclusive access converts to write-all set |
| `extending_access` | 482 | 2 | T7b | [x] | param group access union |

## `system/builder.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `local_builder` | 984 | 3 |  |  | SystemParamBuilder |
| `query_builder` | 1001 | 3 |  |  | SystemParamBuilder |
| `query_builder_system_result_fallible` | 1026 | 3 |  |  | SystemParamBuilder |
| `query_builder_result_infallible` | 1055 | 3 |  |  | SystemParamBuilder |
| `query_builder_state` | 1084 | 3 |  |  | SystemParamBuilder |
| `multi_param_builder` | 1106 | 3 |  |  | SystemParamBuilder |
| `vec_builder` | 1126 | 3 |  |  | SystemParamBuilder |
| `multi_param_builder_inference` | 1159 | 3 |  |  | SystemParamBuilder |
| `param_set_builder` | 1176 | 3 |  |  | SystemParamBuilder |
| `param_set_vec_builder` | 1218 | 3 |  |  | SystemParamBuilder |
| `dyn_builder` | 1249 | 3 |  |  | SystemParamBuilder |
| `custom_param_builder` | 1287 | 3 |  |  | SystemParamBuilder |
| `filtered_resource_conflicts_read_with_res` | 1319 | 3 |  |  | SystemParamBuilder |
| `filtered_resource_conflicts_read_with_resmut` | 1334 | 3 |  |  | SystemParamBuilder |
| `filtered_resource_conflicts_read_all_with_resmut` | 1349 | 3 |  |  | SystemParamBuilder |
| `filtered_resource_mut_conflicts_read_with_res` | 1363 | 3 |  |  | SystemParamBuilder |
| `filtered_resource_mut_conflicts_read_with_resmut` | 1378 | 3 |  |  | SystemParamBuilder |
| `filtered_resource_mut_conflicts_write_with_res` | 1393 | 3 |  |  | SystemParamBuilder |
| `filtered_resource_mut_conflicts_write_all_with_res` | 1408 | 3 |  |  | SystemParamBuilder |
| `filtered_resource_mut_conflicts_write_with_resmut` | 1423 | 3 |  |  | SystemParamBuilder |

## `system/combinator.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `combinator_with_error_handler_access` | 584 | 3 |  |  | combinator systems (piping, conditions) |
| `exclusive_system_piping_is_possible` | 617 | 3 |  |  | combinator systems (piping, conditions) |
| `pipe_system_names` | 635 | 3 |  |  | combinator systems (piping, conditions) |
| `pipe_system_zst` | 659 | 3 |  |  | combinator systems (piping, conditions) |

## `system/commands/mod.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `entity_commands_entry` | 2549 | 2 | T8 | [x] | spec gap: EntityCommands entry API (or_insert, and_modify) |
| `commands` | 2601 | 2 | T8 | [x] | double despawn warns (error), not panic; Commands over own queue |
| `insert_components` | 2652 | 2 | T8 | [x] | spec gap: insert_if, insert_if_new(_and), try_ variants |
| `insert_component_if_not_equal` | 2691 | 2 | T8 | [x] | spec gap: insert_if_neq; uses clear_trackers |
| `insert_component_if_not_equal_tracks_caller` | 2749 | 3 |  |  | changed_by locations (track_location) |
| `remove_components` | 2789 | 2 | T8 | [x] | adapted: drop-count asserts removed; sparse and table removal |
| `remove_components_by_id` | 2835 | 2 | T8 | [x] | spec gap: remove_by_id(ComponentId); adapted: no drop counts |
| `remove_resources` | 2888 | 2 | T8 | [x] | Commands insert/remove_resource |
| `insert_resource_if_not_equal` | 2912 | 2 | T8 | [x] | spec gap: insert_resource_if_neq, is_resource_added/changed |
| `insert_resource_if_not_equal_tracks_caller` | 2953 | 3 |  |  | changed_by locations (track_location) |
| `remove_component_with_required_components` | 3017 | 3 |  |  | required components (remove_with_requires) |
| `unregister_system_cached_commands` | 3053 | 3 |  |  | cached one-shot systems |
| `test_commands_are_send_and_sync` | 3075 | n/a |  |  | Send/Sync trait check |
| `append` | 3081 | 2 | T8 | [x] | spec gap: CommandQueue.append |
| `track_spawn_ticks` | 3100 | 3 |  |  | spawn ticks (Spawned / SpawnDetails) |
| `despawn_all_command_despawns` | 3113 | 2 | T8 | [x] | Commands.despawn_all with Or filter |
| `despawn_all_where_command_checks` | 3144 | 2 | T8 | [x] | spec gap: despawn_all_where with predicate |

## `system/function_system.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `into_system_type_id_consistency` | 1002 | n/a |  |  | IntoSystem/TypeId; struct type is the system type |

## `system/input.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `two_tuple` | 336 | 3 |  |  | system inputs (In) |
| `compatible_input` | 366 | 3 |  |  | system inputs (In) |
| `option_input` | 381 | 3 |  |  | system inputs (In) |

## `system/mod.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `simple_system` | 472 | 2 | T7c | [x] | spec gap: run a built system directly (initialize/run) |
| `get_many_is_ordered` | 497 | 2 | T7a | [x] | get_many / get_many_mut ordered; get_many not listed |
| `or_param_set_system` | 550 | 2 | T7a | [x] | adapted: two read-only queries instead of ParamSet |
| `changed_resource_system` | 578 | 2 | T10b | [x] | adapted: struct systems; explicit ApplyDeferred, clear_trackers system |
| `option_has_no_filter_with` | 629 | 2 | T7a | [x] | panics B0001; ?&A adds no With<A> |
| `option_doesnt_remove_unrelated_filter_with` | 636 | 2 | T7a | [x] | &A field keeps With<A> despite ?&A |
| `any_of_working` | 643 | 3 |  |  | AnyOf query term |
| `any_of_with_and_without_common` | 650 | 3 |  |  | AnyOf query term |
| `any_of_with_mut_and_ref` | 658 | 3 |  |  | AnyOf query term |
| `any_of_with_ref_and_mut` | 666 | 3 |  |  | AnyOf query term |
| `any_of_with_mut_and_option` | 674 | 3 |  |  | AnyOf query term |
| `any_of_with_entity_and_mut` | 681 | 3 |  |  | AnyOf query term |
| `any_of_with_empty_and_mut` | 688 | 3 |  |  | AnyOf query term |
| `any_of_has_no_filter_with` | 696 | 3 |  |  | AnyOf query term |
| `any_of_with_conflicting` | 704 | 3 |  |  | AnyOf query term |
| `any_of_has_filter_with_when_both_have_it` | 711 | 3 |  |  | AnyOf query term |
| `any_of_doesnt_remove_unrelated_filter_with` | 718 | 3 |  |  | AnyOf query term |
| `any_of_and_without` | 725 | 3 |  |  | AnyOf query term |
| `or_has_no_filter_with` | 733 | 2 | T7a | [x] | panics B0001; Or filter disjointness |
| `or_has_filter_with_when_both_have_it` | 740 | 2 | T7a | [x] | Or(With A, With A) still disjoint from Without A |
| `or_has_filter_with` | 747 | 2 | T7a | [x] | Or disjoint from Without both |
| `or_expanded_with_and_without_common` | 758 | 2 | T7a | [x] | With + Or expansion disjoint via common With |
| `or_expanded_nested_with_and_without_common` | 765 | 2 | T7a | [x] | nested Or expansion (DNF) disjointness |
| `or_expanded_nested_with_and_disjoint_without` | 777 | 2 | T7a | [x] | panics B0001; nested Or expansion |
| `or_expanded_nested_or_with_and_disjoint_without` | 789 | 2 | T7a | [x] | panics B0001; nested Or in Or |
| `or_expanded_nested_with_and_common_nested_without` | 800 | 2 | T7a | [x] | Or-of-Without vs Or-of-With disjointness |
| `or_with_without_and_compatible_with_without` | 811 | 2 | T7a | [x] | Or with Without in filter clause |
| `with_and_disjoint_or_empty_without` | 823 | 2 | T7a | [x] | panics B0001; Or with empty clause |
| `or_expanded_with_and_disjoint_nested_without` | 831 | 2 | T7a | [x] | panics B0001; Or vs Or disjointness |
| `or_expanded_nested_with_and_disjoint_nested_without` | 843 | 2 | T7a | [x] | panics B0001; nested Or vs Or |
| `or_doesnt_remove_unrelated_filter_with` | 854 | 2 | T7a | [x] | Or plus With keeps With disjointness |
| `conflicting_query_mut_system` | 862 | 2 | T7a | [x] | panics B0001; two mut queries |
| `disjoint_query_mut_system` | 870 | 2 | T7a | [x] | With/Without makes queries disjoint |
| `disjoint_query_mut_read_component_system` | 878 | 2 | T7a | [x] | &B data implies With<B> for disjointness |
| `conflicting_query_immut_system` | 887 | 2 | T7a | [x] | panics B0001; read vs write |
| `changed_trackers_or_conflict` | 896 | 2 | T7a | [x] | panics; Changed in Or reads component |
| `nested_query_conflicts_with_main_query` | 905 | 3 |  |  | NestedQuery query term |
| `nested_query_conflicts_with_earlier_query` | 914 | 3 |  |  | NestedQuery query term |
| `nested_query_conflicts_with_later_query` | 923 | 3 |  |  | NestedQuery query term |
| `query_set_system` | 931 | n/a |  |  | ParamSet; V uses union of accesses |
| `conflicting_query_with_query_set_system` | 939 | n/a |  |  | ParamSet conflict; no ParamSet in V |
| `conflicting_query_sets_system` | 948 | n/a |  |  | ParamSet conflict; no ParamSet in V |
| `conflicting_system_resources` | 970 | 2 | T7a | [x] | panics B0001-style; Res vs ResMut same resource |
| `conflicting_system_resources_reverse_order` | 977 | 2 | T7a | [x] | panics; Res vs ResMut reverse order |
| `conflicting_system_resources_multiple_mutable` | 984 | 2 | T7a | [x] | panics; two ResMut same resource |
| `nonconflicting_system_resources` | 990 | 2 | T7a | [x] | adapted: local fields alongside ResMut, no conflict |
| `local_system` | 996 | 2 | T7a | [x] | spec gap: local state initialised from world (FromWorld) |
| `non_send_option_system` | 1034 | n/a |  |  | NonSend; main-thread flag replaces (Phase 3) |
| `non_send_system` | 1064 | n/a |  |  | NonSend; main-thread flag replaces (Phase 3) |
| `removal_tracking` | 1087 | 3 |  |  | RemovedComponents removal detection |
| `world_collections_system` | 1161 | 2 | T7b | [x] | adapted: read-only WorldAccess for archetype/bundle metadata |
| `get_system_conflicts` | 1205 | 2 | T7a | [x] | access get_conflicts between two systems |
| `query_is_empty` | 1223 | 2 | T7a | [x] | is_empty with and without filters |
| `can_have_16_parameters` | 1247 | n/a |  |  | function arity limit; struct fields unlimited |
| `read_system_state` | 1294 | 2 | T7c | [x] | adapted: param fetch outside schedule; ParamSet dropped; SystemState gap |
| `write_system_state` | 1320 | 2 | T7c | [x] | adapted: SystemState-style fetch with ResMut, @[optional] Single |
| `system_state_change_detection` | 1347 | 2 | T7b | [x] | spec gap: persistent SystemState across fetches for Changed |
| `system_state_spawned` | 1374 | 3 |  |  | Spawned filter / SpawnDetails |
| `system_state_invalid_world` | 1394 | 2 | T7c | [x] | panics; state used with a different World (WorldId check) |
| `system_state_archetype_update` | 1402 | 2 | T7b | [x] | query sees archetypes created after init |
| `long_life_test` | 1438 | n/a |  |  | lifetimes ('w data outliving state) |
| `immutable_mut_test` | 1476 | 2 | T7a | [x] | iter and iter_mut on a mut query |
| `convert_mut_to_immut` | 1501 | n/a |  |  | as_readonly type conversion; mut: section decides access |
| `commands_param_set` | 1639 | 2 | T8 | [x] | adapted: two Commands fields instead of ParamSet |
| `into_iter_impl` | 1658 | 2 | T7a | [x] | iter_mut writes then iter reads |
| `assert_system_does_not_conflict` | 1674 | 2 | T7a | [x] | panics B0001; same component written twice in one query |
| `assert_world_and_entity_mut_system_does_conflict_first` | 1681 | 3 |  |  | EntityMut query term |
| `assert_world_and_entity_mut_system_does_conflict_second` | 1688 | 3 |  |  | EntityMut query term |
| `assert_entity_ref_and_entity_mut_system_does_conflict` | 1695 | 3 |  |  | EntityRef / EntityMut query terms |
| `assert_entity_mut_system_does_conflict` | 1702 | 3 |  |  | EntityMut query term |
| `assert_deferred_world_and_entity_ref_system_does_conflict_first` | 1709 | 3 |  |  | DeferredWorld param, EntityRef term |
| `assert_deferred_world_and_entity_ref_system_does_conflict_second` | 1716 | 3 |  |  | DeferredWorld param, EntityRef term |
| `assert_deferred_world_and_empty_query_does_not_conflict_first` | 1722 | 3 |  |  | DeferredWorld param |
| `assert_deferred_world_and_empty_query_does_not_conflict_second` | 1728 | 3 |  |  | DeferredWorld param |
| `panic_inside_system` | 1735 | n/a |  |  | a panic ends the process (D8); V tests cannot catch it |
| `assert_systems` | 1744 | n/a |  |  | compile check of map/pipe/IntoSystem impls |
| `pipe_change_detection` | 1796 | 3 |  |  | piping and In inputs |
| `test_combinator_clone` | 1872 | 3 |  |  | run conditions (distributive_run_if, or_eager) |
| `simple_fallible_system` | 1905 | 2 | T7c | [x] | panics via default handler; message names the system |
| `simple_fallible_exclusive_system` | 1920 | 2 | T7c | [x] | panics via default handler; exclusive system error |
| `nondiverging_never_trait_impls` | 1944 | n/a |  |  | compile check: never-type trait impls, closures |
| `with_input` | 1983 | 3 |  |  | In / InMut inputs, with_input |
| `with_input_from` | 1996 | 3 |  |  | InMut inputs, with_input_from |

## `system/observer_system.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `test_piped_observer_systems_no_input` | 62 | 3 |  |  | observer systems |
| `test_piped_observer_systems_with_inputs` | 71 | 3 |  |  | observer systems |

## `system/query.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `get_many_uniqueness` | 3098 | 2 | T5a | [x] | get_many_mut AliasedMutability |

## `system/system.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `run_system_once` | 415 | 3 |  |  | In input and system output (run_system_once_with) |
| `run_two_systems` | 438 | 2 | T7c | [x] | run_system_once twice |
| `command_processing` | 456 | 2 | T8 | [x] | run_system_once applies commands |
| `non_send` | 464 | n/a |  |  | NonSend; main-thread flag replaces (Phase 3) |
| `run_system_once_invalid_params` | 477 | 2 | T7c | [x] | error instead of panic: missing Res, "Resource does not exist" |

## `system/system_name.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `test_system_name_regular_param` | 92 | 3 |  |  | SystemName param |
| `test_system_name_exclusive_param` | 104 | 3 |  |  | SystemName param |
| `test_closure_system_name_regular_param` | 116 | 3 |  |  | SystemName param |
| `test_exclusive_closure_system_name_regular_param` | 125 | 3 |  |  | SystemName param |

## `system/system_param.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `non_send_alias` | 2850 | n/a |  |  | NonSend aliasing |
| `non_send_and_entities` | 2866 | n/a |  |  | NonSend with EntityMut query |
| `res_and_entities` | 2877 | 3 |  |  | EntityMut query conflicts with ResMut (resources are entities) |
| `res_and_entities_filtered` | 2887 | 3 |  |  | EntityMut with Without<IsResource>; NonSend half n/a |
| `system_param_generic_bounds` | 2904 | n/a |  |  | SystemParam derive generic bounds |
| `system_param_flexibility` | 2921 | n/a |  |  | SystemParam derive with generics, lifetimes |
| `system_param_const_generics` | 2944 | n/a |  |  | SystemParam derive const generics |
| `system_param_field_limit` | 2958 | 2 | T7a | [x] | param group with 17 fields, distinct types |
| `system_param_phantom_data` | 2989 | n/a |  |  | SystemParam derive PhantomData |
| `system_param_struct_variants` | 3002 | n/a |  |  | SystemParam derive unit/tuple structs |
| `system_param_private_fields` | 3022 | n/a |  |  | SystemParam derive privacy |
| `system_param_where_clause` | 3039 | n/a |  |  | SystemParam derive where clause |
| `system_param_name_collision` | 3054 | n/a |  |  | SystemParam derive name hygiene |
| `system_param_invariant_lifetime` | 3069 | n/a |  |  | lifetime variance with ParamSet |
| `non_sync_local` | 3081 | n/a |  |  | Sync bound on Local |
| `param_set_non_send_first` | 3094 | n/a |  |  | ParamSet with NonSend |
| `param_set_non_send_second` | 3109 | n/a |  |  | ParamSet with NonSendMut |
| `missing_resource_error` | 3132 | 2 | T7c | [x] | panics: missing Res fails param validation |
| `missing_message_error` | 3146 | 2 | T9 | [x] | panics: MessageReader without add_message |
| `test_exclusive_system_params` | 3161 | 2 | T7a | [x] | WorldAccess in mut: with local state field |
| `mutable_world_conflicts_with_commands_first` | 3187 | 2 | T8 | [x] | panics: WorldAccess with Commands rejected at init |
| `mutable_world_conflicts_with_commands_second` | 3194 | 2 | T8 | [x] | panics: WorldAccess with Commands rejected (other order) |
| `mutable_world_conflicts_with_entities_first` | 3201 | n/a |  |  | &Entities metadata param; no V counterpart |
| `mutable_world_conflicts_with_entities_second` | 3208 | n/a |  |  | &Entities metadata param; no V counterpart |
| `mutable_world_conflicts_with_archetypes` | 3215 | n/a |  |  | &Archetypes metadata param; no V counterpart |
| `mutable_world_conflicts_with_components` | 3222 | n/a |  |  | &Components metadata param; no V counterpart |
| `mutable_world_conflicts_with_entity_allocator` | 3229 | n/a |  |  | &EntityAllocator metadata param; no V counterpart |
| `mutable_world_conflicts_with_bundles` | 3236 | n/a |  |  | &Bundles metadata param; no V counterpart |
| `mutable_world_conflicts_with_immutable_world` | 3243 | 2 | T7a | [x] | panics: mut WorldAccess with read WorldAccess rejected |
| `mutable_world_conflicts_with_deferred_world` | 3250 | 3 |  |  | DeferredWorld param |
| `mutable_world_with_query_and_system_state_works` | 3256 | n/a |  |  | &mut QueryState / SystemState params; local fields instead |
| `mutable_world_param_set_works` | 3262 | n/a |  |  | ParamSet of &mut World |
| `mutable_world_param_set_conflicts_outside` | 3269 | n/a |  |  | ParamSet of &mut World |
| `mutable_world_param_set_conflicts_outside_reverse` | 3276 | n/a |  |  | ParamSet of &mut World |
| `mutable_world_conflicts_with_optional_entities` | 3283 | n/a |  |  | &Entities metadata param; no V counterpart |
| `mutable_world_conflicts_with_optional_query` | 3290 | 2 | T7a | [x] | panics B0002: WorldAccess with @[optional] Query |
| `mutable_world_conflicts_with_query` | 3299 | 2 | T7a | [x] | panics B0002: WorldAccess with Query |
| `mutable_world_conflicts_with_empty_query` | 3308 | 2 | T7a | [x] | panics B0002: WorldAccess with empty Query |
| `metadata_readers_work` | 3314 | 2 | T8 | [x] | adapted: read WorldAccess + Commands; drop DeferredWorld, metadata |
| `query_and_query_state_works` | 3341 | n/a |  |  | &mut QueryState as param; no V counterpart |
| `exclusive_systems_are_non_send` | 3355 | n/a |  |  | is_send on exclusive systems; NonSend flag |

## `system/system_registry.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `change_detection` | 926 | 3 |  |  | one-shot systems |
| `local_variables` | 957 | 3 |  |  | one-shot systems |
| `input_values` | 979 | 3 |  |  | one-shot systems |
| `output_values` | 1017 | 3 |  |  | one-shot systems |
| `fallible_system` | 1045 | 3 |  |  | one-shot systems |
| `exclusive_system` | 1058 | 3 |  |  | one-shot systems |
| `nested_systems` | 1069 | 3 |  |  | one-shot systems |
| `nested_systems_with_inputs` | 1099 | 3 |  |  | one-shot systems |
| `cached_system` | 1127 | 3 |  |  | one-shot systems |
| `cached_fallible_system` | 1158 | 3 |  |  | one-shot systems |
| `cached_system_commands` | 1175 | 3 |  |  | one-shot systems |
| `cached_fallible_system_commands` | 1191 | 3 |  |  | one-shot systems |
| `cached_fallible_system_commands_can_fail` | 1209 | 3 |  |  | one-shot systems |
| `cached_system_adapters` | 1221 | 3 |  |  | one-shot systems |
| `cached_system_into_same_system_type` | 1240 | 3 |  |  | one-shot systems |
| `system_with_input_ref` | 1275 | 3 |  |  | one-shot systems |
| `system_with_input_mut` | 1289 | 3 |  |  | one-shot systems |
| `run_system_invalid_params` | 1315 | 3 |  |  | one-shot systems |
| `run_system_recursive` | 1342 | 3 |  |  | one-shot systems |
| `run_system_exclusive_adapters` | 1365 | 3 |  |  | one-shot systems |
| `wrong_system_type` | 1374 | 3 |  |  | one-shot systems |
| `despawn_unused` | 1391 | 3 |  |  | one-shot systems |
| `system_handle_template` | 1410 | 3 |  |  | one-shot systems |
| `run_system_with_owned_system_handle` | 1438 | 3 |  |  | one-shot systems |

## `template.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `option_template` | 594 | n/a |  |  | BSN templates, out of scope (roadmap) |

## `world/command_queue.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `test_command_queue_inner_drop` | 423 | n/a |  |  | Drop counting; V has no destructors |
| `test_command_queue_inner_drop_early` | 445 | n/a |  |  | Drop on early queue drop; no destructors |
| `test_command_queue_inner` | 477 | 2 | T8 | [x] | adapted: queue(fn (mut w World)) instead of Command trait |
| `test_command_queue_inner_panic_safe_panic` | 508 | n/a |  |  | catch_unwind after panicking command; D8 panics fatal |
| `test_command_queue_inner_panic_safe_handled` | 530 | 3 |  |  | FallbackErrorHandler; failing command returns error, not panic |
| `test_command_queue_inner_nested_panic_safe_panic` | 563 | n/a |  |  | catch_unwind nested flush; D8 panics fatal |
| `test_command_queue_inner_nested_panic_safe_handled` | 593 | 3 |  |  | FallbackErrorHandler; nested flush continues after failing command |
| `test_command_is_send` | 643 | n/a |  |  | Send trait check |
| `test_uninit_bytes` | 660 | n/a |  |  | miri uninit padding bytes; Rust-only |

## `world/entity_access/mod.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `entity_ref_get_by_id` | 57 | 4 |  |  | untyped get_by_id on entity (type-erased Ptr) |
| `entity_mut_get_by_id` | 74 | 4 |  |  | untyped get_mut_by_id (type-erased) |
| `entity_ref_get_by_id_invalid_component_id` | 101 | 4 |  |  | untyped get_by_id error path |
| `entity_mut_get_by_id_invalid_component_id` | 110 | 4 |  |  | untyped get_by_id/get_mut_by_id error path |
| `entity_mut_resource_scope` | 122 | n/a |  |  | EntityWorldMut resource/world scopes are borrow workarounds |
| `entity_mut_resource_scope_panic` | 137 | n/a |  |  | cached EntityWorldMut location under unwinding |
| `entity_mut_world_scope_panic` | 160 | n/a |  |  | cached EntityWorldMut location under unwinding |
| `entity_mut_reborrow_scope_panic` | 183 | n/a |  |  | reborrow_scope and unwinding; Rust-only |
| `removing_sparse_updates_archetype_row` | 206 | 2 | T4a | [x] | adapted: World methods; sparse remove |
| `removing_dense_updates_table_row` | 224 | 2 | T4a | [x] | adapted: World methods; dense remove with sparse present |
| `retain_nothing` | 242 | 3 |  |  | retain[B] and archetype().components() not in Phase 2 |
| `retain_some_components` | 255 | 3 |  |  | retain[B] not in Phase 2 World API |
| `inserting_sparse_updates_archetype_row` | 271 | 2 | T4a | [x] | adapted: World methods |
| `inserting_dense_updates_archetype_row` | 289 | 2 | T4a | [x] | adapted: World methods; archetype vs table row order |
| `inserting_dense_updates_table_row` | 315 | 2 | T4a | [x] | adapted: World methods; archetype vs table row order |
| `despawning_entity_updates_archetype_row` | 342 | 2 | T4a | [x] | adapted: World methods |
| `despawning_entity_updates_table_row` | 366 | 2 | T4a | [x] | adapted: World methods |
| `entity_mut_insert_by_id` | 389 | 4 |  |  | dynamic insert_by_id/insert_by_ids with OwningPtr |
| `entity_mut_insert_bundle_by_id` | 417 | 4 |  |  | dynamic insert_by_ids bundle path |
| `entity_mut_remove_by_id` | 457 | 4 |  |  | dynamic remove_by_id |
| `entity_ref_except` | 474 | 3 |  |  | EntityRefExcept query term |
| `entity_ref_except_conflicts_with_self` | 502 | 3 |  |  | EntityRefExcept access conflict; panics |
| `entity_ref_except_conflicts_with_other` | 518 | 3 |  |  | EntityRefExcept access conflict; panics |
| `entity_ref_except_doesnt_conflict` | 533 | 3 |  |  | EntityRefExcept query term |
| `entity_mut_except` | 555 | 3 |  |  | EntityMutExcept query term |
| `entity_mut_except_conflicts_with_self` | 581 | 3 |  |  | EntityMutExcept access conflict; panics |
| `entity_mut_except_conflicts_with_other` | 597 | 3 |  |  | EntityMutExcept access conflict; panics |
| `entity_mut_except_doesnt_conflict` | 618 | 3 |  |  | EntityMutExcept query term |
| `entity_mut_except_registers_components` | 637 | 3 |  |  | EntityMutExcept component registration |
| `disjoint_access` | 653 | 3 |  |  | EntityRef/EntityMut query terms |
| `ref_compatible` | 663 | 3 |  |  | EntityRef query term access |
| `ref_compatible_with_resource` | 670 | 3 |  |  | EntityRef query term vs Res |
| `ref_incompatible_with_resource_mut` | 678 | 3 |  |  | EntityRef term conflicts with ResMut; panics |
| `ref_compatible_with_resource_mut` | 685 | 3 |  |  | EntityRef term with Without<IsResource> |
| `ref_incompatible_with_mutable_component` | 693 | 3 |  |  | EntityRef term conflict; panics |
| `ref_incompatible_with_mutable_query` | 701 | 3 |  |  | EntityRef term conflict; panics |
| `mut_compatible_with_entity` | 708 | 3 |  |  | EntityMut query term |
| `mut_incompatible_with_resource` | 716 | 3 |  |  | EntityMut term conflicts with Res; panics |
| `mut_incompatible_with_resource_mut` | 724 | 3 |  |  | EntityMut term conflicts with ResMut; panics |
| `mut_compatible_with_resource` | 731 | 3 |  |  | EntityMut term with Without<IsResource> |
| `mut_compatible_with_resource_mut` | 738 | 3 |  |  | EntityMut term with Without<IsResource> |
| `mut_incompatible_with_read_only_component` | 746 | 3 |  |  | EntityMut term conflict; panics |
| `mut_incompatible_with_mutable_component` | 754 | 3 |  |  | EntityMut term conflict; panics |
| `mut_incompatible_with_read_only_query` | 762 | 3 |  |  | EntityMut term conflict; panics |
| `mut_incompatible_with_mutable_query` | 770 | 3 |  |  | EntityMut term conflict; panics |
| `filtered_entity_ref_normal` | 777 | 3 |  |  | FilteredEntityRef |
| `filtered_entity_ref_missing` | 791 | 3 |  |  | FilteredEntityRef |
| `filtered_entity_mut_normal` | 805 | 3 |  |  | FilteredEntityMut |
| `filtered_entity_mut_missing` | 821 | 3 |  |  | FilteredEntityMut |
| `get_components` | 843 | 2 | T5a | [x] | adapted: world.query[D]().get(e); QueryDoesNotMatch error |
| `get_components_mut` | 864 | 2 | T5a | [x] | adapted: world.query[D]().get_mut(e) |
| `get_by_id_array` | 882 | 4 |  |  | dynamic multi get_by_id; EntityComponentError |
| `get_by_id_vec` | 924 | 4 |  |  | dynamic multi get_by_id; EntityComponentError |
| `get_mut_by_id_array` | 978 | 4 |  |  | dynamic multi get_mut_by_id; MissingComponent/AliasedMutability |
| `get_mut_by_id_vec` | 1041 | 4 |  |  | dynamic multi get_mut_by_id; MissingComponent/AliasedMutability |
| `get_mut_by_id_unchecked` | 1116 | n/a |  |  | unsafe unchecked aliasing bypass; no borrow rules in V |
| `adding_observer_updates_location` | 1142 | 3 |  |  | entity observers, triggers |
| `location_on_despawned_entity_panics` | 1167 | 3 |  |  | observers despawning mid-insert; panics |
| `archetype_modifications_trigger_flush` | 1186 | 3 |  |  | observers; command flush after each archetype change |
| `command_ordering_is_correct` | 1331 | 3 |  |  | hooks and observers ordering |
| `entity_world_mut_clone_and_move_components` | 1367 | 3 |  |  | entity cloning (clone_components, move_components) |
| `entity_world_mut_clone_with_move_and_require` | 1394 | 3 |  |  | entity cloning with required components |
| `command_despawns_dont_invalidate_entity_world_muts` | 1439 | 3 |  |  | on_add hook despawns entity |
| `using_despawned_entity_world_mut_panics` | 1449 | 3 |  |  | on_add hook despawn; panics |
| `update_despawned_by_after_observers` | 1459 | 3 |  |  | on_remove hook, despawned_by location tracking |
| `with_component_activates_hooks` | 1521 | 3 |  |  | hooks, immutable components, modify_component |
| `bundle_remove_only_triggers_for_present_components` | 1604 | 3 |  |  | Remove observers |
| `spawned_after_swap_remove` | 1642 | 3 |  |  | spawned_by location tracking |
| `spawned_by_set_before_flush` | 1670 | 3 |  |  | on_despawn hook, location tracking |

## `world/error.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `fixing_panicking_entity_commands` | 90 | 3 |  |  | observers, EntityEvent, queue_silenced |

## `world/identifier.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `world_ids_unique` | 109 | 2 | T4c | [x] | spec gap: WorldId, unique per World |
| `world_id_system_param` | 123 | 2 | T7a | [x] | adapted: run_system_once instead of register_system; WorldId param |
| `world_id_cannot_be_exclusive_system_param` | 136 | 2 | T7a | [x] | panics: WorldAccess with another param rejected |

## `world/mod.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `panic_while_overwriting_component` | 4208 | n/a |  |  | Drop-order logging under panic; V has no destructors |
| `get_resource_by_id` | 4244 | 4 |  |  | untyped by-id resource access (type-erased Ptr) |
| `get_resource_mut_by_id` | 4260 | 4 |  |  | untyped by-id mutable resource access (type-erased) |
| `iter_resources` | 4284 | 4 |  |  | type-erased resource iteration (id, info, Ptr) |
| `iter_resources_mut` | 4317 | 4 |  |  | type-erased mutable resource iteration |
| `custom_non_send_with_layout` | 4358 | n/a |  |  | NonSend + raw layout/drop fn; main-thread queue replaces NonSend |
| `init_resource_does_not_overwrite` | 4415 | 2 | T4b | [x] | adapted: T.default() init instead of FromWorld |
| `init_non_send_does_not_overwrite` | 4428 | n/a |  |  | NonSend replaced by per-system main-thread flag |
| `inspect_entity_components` | 4450 | 3 |  |  | inspect_entity (ComponentInfo per entity) not in Phase 2 API |
| `iterate_entities` | 4511 | 2 | T5a | [x] | adapted: Query[Entity] for iter_entities; counts resource entity |
| `spawn_empty_bundle` | 4580 | 2 | T4a | [x] | adapted: empty @[ecs.Bundle] struct |
| `get_entity` | 4586 | 2 | T4a | [x] | adapted: World methods (contains); multi-entity forms dropped |
| `get_entity_mut` | 4639 | n/a |  |  | EntityMut multi-fetch aliasing check; V uses World methods |
| `entity_spawn_despawn_tracking` | 4702 | 3 |  |  | spawn/despawn location+tick tracking, despawn_no_free, spawn_empty_at |
| `new_world_has_disabling` | 4747 | 2 | T5a | [x] |  |
| `entities_and_commands` | 4759 | n/a |  |  | borrow split of fetcher and Commands; V reads World directly |
| `resource_query_after_resource_scope` | 4778 | 3 |  |  | observers, triggers, resource_scope |
| `entities_and_commands_deferred` | 4796 | 3 |  |  | DeferredWorld (hook/observer world view) |
| `resource_scope_ticks` | 4817 | n/a |  |  | resource_scope is a borrow workaround; V needs no scope |
| `world_resource_entity` | 4836 | 2 | T4b | [x] | resource_entity[T]() lookup; API not named in spec |

## `world/reflect.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `get_component_as_reflect` | 272 | 4 |  |  | reflection |
| `get_component_as_mut_reflect` | 304 | 4 |  |  | reflection |

## `world/spawn_batch.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `spawn_batch_does_not_leak_entities` | 137 | 2 | T4a | [x] | needs allocator flush_freed and index count |

## `world/unsafe_world_cell.rs`

| Test | Line | Phase | Task | Done | Note |
|---|---|---|---|---|---|
| `as_unsafe_world_cell_readonly_world_mut_forbidden` | 1461 | n/a |  |  | UnsafeWorldCell, Rust aliasing |
| `as_unsafe_world_cell_readonly_resource_mut_forbidden` | 1473 | n/a |  |  | UnsafeWorldCell, Rust aliasing |
| `as_unsafe_world_cell_readonly_component_mut_forbidden` | 1486 | n/a |  |  | UnsafeWorldCell, Rust aliasing |
