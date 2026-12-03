# volery.pkg.input_focus

Bevy 0.20's `bevy_input_focus`: the focused entity, input dispatched to it,
focus changes as events, tab navigation, pointer focus and directional
navigation. Phase 9 T9e ([spec](../../docs/phases/phase-09-interaction-and-widgets.md)).

| File | Bevy |
|---|---|
| `input_focus.v` | `lib.rs`: `InputFocus`, `InputFocusVisible`, `FocusedInput[M]`, `AcquireFocus`, window traversal, `InputFocusPlugin`, `InputDispatchPlugin`, `is_focused` and friends |
| `gained_and_lost.v` | `gained_and_lost.rs`, `autofocus.rs` |
| `tab_navigation.v` | `tab_navigation.rs` |
| `pointer_focus.v` | `pointer_focus.rs` |
| `directional_navigation.v`, `navigator.v` | `directional_navigation.rs`, `navigator.rs` |

The UI's automatic directional navigation (Bevy's
`bevy_ui/src/auto_directional_navigation.rs`) is `ui.AutoDirectionalNavigation`
and `ui.auto_directional_navigate` in `pkg/ui`.

Differences from Bevy:

- `FocusedInput` and `AcquireFocus` name their target `entity` (Bevy:
  `focused_entity` with `#[event_target]`); the ECS finds targets by that name.
- `TabNavigation` is a view of the world (`tab_navigation(w)`), not a system
  param; `HandleTabNavigation` reads the world and changes the focus through
  commands, applied when the key event finishes.
- `IsFocused` is four functions taking the world.
- `InputDispatchPlugin` dispatches keyboard and mouse wheel input; Volery has
  no gamepads yet (Phase 12).
- `TabNavigationError` and `DirectionalNavigationError` are error structs with
  a `kind`; `NavNeighbor` is a struct with a `kind` and an entity.
- `DirectionalNavigation` (a system param of the focus and the map) is the
  function `directional_navigate(mut focus, map, direction)`;
  `AutoDirectionalNavigator` is `ui.auto_directional_navigate(mut world, direction)`.

Tests: `directional_navigation_test.v` ports Bevy's map, navigation,
auto-generation and navigator tests; `input_focus_test.v` ports Bevy's tab navigation, gained-and-lost,
keyboard dispatch, acquire-focus and pointer focus tests (shortened where
Bevy's repeat the same path).
