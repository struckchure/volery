# volery.pkg.ui_widgets

Bevy 0.20's `bevy_ui_widgets`: headless widgets (state components, observers,
`Activate` and `ValueChange` events), styled by the app or by Feathers. Phase 9
T9f ([spec](../../docs/phases/phase-09-interaction-and-widgets.md)).

| Widget | Status |
|---|---|
| `Button` (`ButtonPlugin`) | Pointer press, release, click, drag end and cancel, as Bevy. Keyboard activation (Enter, Space) waits for input focus (T9e). Landed with T9b, because `ui.Pressed` moved from the Phase 8 hit test to the button. |
| checkbox, radio group, slider, scrollbar, menu, tabs, text input | T9f, T9g |

Differences from Bevy: `ValueChange[T]`'s target field is `entity` (Bevy names
it `source` with `#[event_target]`; our ECS finds the target by the name
`entity`). The accessibility node Bevy requires on `Button` arrives with the
accessibility tree (T9i).

Tests: `button_test.v` (press, click, release, disabled, activate on press,
cancel, propagation stopped at the button).
