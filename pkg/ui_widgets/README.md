# volery.pkg.ui_widgets

Bevy 0.20's `bevy_ui_widgets`: headless widgets (state components, observers,
`Activate` and `ValueChange` events), styled by the app or by Feathers. Phase 9
T9f ([spec](../../docs/phases/phase-09-interaction-and-widgets.md)).

| Widget (file) | Status and differences from Bevy |
|---|---|
| `Button` (`button.v`, `ButtonPlugin`) | Pointer press, release, click, drag end and cancel; Enter and Space. Landed with T9b, because `ui.Pressed` moved from the Phase 8 hit test to the button. |
| `Checkbox` (`checkbox.v`, `CheckboxPlugin`) | As Bevy, with `SetChecked`, `ToggleChecked` and `CheckboxSelfUpdate` (Bevy's `checkbox_self_update`). |
| `RadioGroup`, `RadioButton` (`radio.v`, `RadioGroupPlugin`) | As Bevy, with `RadioSelfUpdate` (`radio_self_update`). |
| `Slider` (`slider.v`, `SliderPlugin`) | As Bevy. `SliderValue`, `SliderStep` and `SliderPrecision` hold named fields (`value`, `step`, `digits`); `SliderValueChange` is a struct with a `kind` (Bevy's enum with data); `UiScale` and `PointerCaptureMap` are optional (Bevy requires them). The accessibility `Insert` observers wait for T9i. |
| `Scrollbar`, `ScrollbarThumb` (`scrollbar.v`, `ScrollbarPlugin`) | As Bevy, with `UpdateScrollbarThumb` after `ui.UiLayoutSystem`. The thumb requires `ui.ComputedStackIndex` (Bevy gets it through `ComputedNode`) and no `FocusPolicy` (not in Volery yet). The thumb has no `ui.Node`; as in Bevy, `pkg/ui`'s stack includes children with a `ComputedStackIndex`, so it is picked, and `ui_render` extracts it from its `ComputedNode`. |
| `ScrollArea` (`scrollarea.v`, `ScrollAreaPlugin`) | As Bevy, with `ScrollIntoView`. Lines are converted with `picking.scroll_pixels_per_line` (Bevy reads the `MouseScrollPixelsPerLine` resource, which Volery does not have). |
| `Popover` (`popover.v`, `PopoverPlugin`) | As Bevy (`PositionPopover` after layout, before the scrollbar thumbs). |
| `MenuButton`, `MenuPopup`, `MenuItem` (`menu.v`, `MenuPlugin`) | As Bevy. `MenuAction` and `MenuFocusState` are structs with a kind (`menu_open(nav)`, `menu_toggle`, `menu_close_all`, `menu_focus_root`, `menu_opening(nav)`); `MenuAcquireFocus` is exclusive and `MenuOnKeyEvent` reads the world, moving the focus through commands, since tab navigation is a view of the world. ArrowRight in a row menu focuses the next item; Bevy's code sets and then clears the focus there, which looks like a slip. Not ordered before the text input's autoscroll (not ported). |
| `TabList`, `Tab` (`tabs.v`, `TabPlugin`) | As Bevy, with `TablistSelfUpdate`; the selection event is `ValueChange[?ecs.Entity]`. `UpdateTablistDerivedState` runs every frame (it changes nothing when nothing changed) instead of gating on `Changed`, `Added` and `RemovedComponents`. |
| `ListBox`, `ListItem` (`list.v`, `ListBoxPlugin`) | As Bevy, with `ReselectListRow`, `SetSelected` and `ListboxUpdateSelection` (`listbox_update_selection`); `ActiveDescendant`'s field is `active`. |
| `Dialog` (`dialog.v`, `DialogPlugin`) | As Bevy: `DialogStack`, bring to front, `SyncDialogZ`, `DialogDragHandle`, `RequestClose`. |
| `ModalDialog` (`modal.v`, `ModalDialogPlugin`) | As Bevy; the delayed focus uses `time.delayed_secs` (it needs `TimePlugin`) and is also `focus_modal_dialog(mut world, dialog)`. |
| text input | Another task (T9g). |

Differences from Bevy: event targets are named `entity` (`ValueChange[T]`,
`MenuEvent`, `RequestClose`, `ReselectListRow`; Bevy names them `source` with
`#[event_target]`; our ECS finds the target by the name `entity`). Bevy's
self-update observer functions are observer structs (`CheckboxSelfUpdate` and
so on), added with `ecs.observer(...)`. Bevy's `observe` bundle helper
(`observe.rs`) is not ported: call `observe` on the spawned entity. Bevy's
`#[require]` lists are `required()` methods; the accessibility nodes Bevy
requires on every widget arrive with the accessibility tree (T9i). Enum
defaults that differ from V's first-variant default are field defaults
(`Scrollbar.orientation` is `.vertical`, `TabList.orientation` `.horizontal`,
`PopoverPlacement.side` `.bottom`).

Tests: one `_test.v` per widget. Bevy's tests are ported where they exist
(checkbox 4, radio 3, slider 7 in 5 functions, menu 3, tabs 13 with the accessibility one reduced to `Selectable`);
the other widgets have focused tests of their own. App tests use input focus
and keyboard dispatch, without `TabNavigationPlugin` (its window observer
`HandleTabNavigation` fails with B0002 when a key reaches the window, because
its `WorldAccess` field is in the `mut:` section next to `Commands`). V compiles
each test file on its own, so the shared helpers (`widget_app`, `click_entity`,
`press_key`, …) are copied into each; `click_entity` triggers picking's order
(press, click, release), where Bevy's tests trigger press, release, click.
`ui_widgets_test.v` builds `UiWidgetsPlugins` into an app.

Example: `examples/ui/standard_widgets.v` (Bevy's `standard_widgets`).

## Text input (T9g)

`text_input.v` is Bevy's `bevy_ui_widgets/src/text_input.rs`: `TextInput`,
`SelectAllOnFocus`, keyboard shortcuts (macOS chosen at compile time),
click, double and triple click, shift-click, drag selection with autoscroll,
IME, clipboard and focus handling. Differences: Volery's ECS has no
`register_required_components`, so `TextInput.required()` also requires the
UI parts Bevy attaches to `EditableText` (`ui.Node`, `TextNodeFlags`,
`ContentSize`, `EditableTextContentSizeState`). Editing itself (Parley's
`PlainEditor`, Bevy's `EditableText`) is in `pkg/text` (README there).
Tests: `text_input_test.v`.
