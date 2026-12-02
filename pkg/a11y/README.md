# volery.pkg.a11y

Bevy 0.20's `bevy_a11y`: `AccessibilityNode`, `ActionRequest`,
`AccessibilityRequested`, `ManageAccessibilityUpdates`, `AccessibilitySystems`
and `AccessibilityPlugin`. Phase 9 T9i ([spec](../../docs/phases/phase-09-interaction-and-widgets.md)).

Decided 2026-11-13 (spec §8 Q1): Volery builds the accessibility tree data only.
There is no platform bridge (Bevy's AccessKit adapter in `bevy_winit`), so
nothing sets `AccessibilityRequested` or sends `ActionRequest` yet.

Differences from Bevy:

- `AccessibilityNode` is a V struct with the AccessKit `Node` fields Bevy's UI
  and widgets set (role, label, value, bounds, transform, disabled, toggled,
  selected, numeric value, range and step, actions), with AccessKit's setter
  names; `Role`, `Toggled` and `Action` list the values Bevy uses.
- `build_tree` collects the accessible entities into the data of AccessKit's
  `TreeUpdate` (nodes, children through the nearest accessible ancestor,
  roots), which a future bridge would send.
- `AccessibilityRequested` is a plain bool (Bevy shares an atomic with the
  adapter thread).

The UI side (Bevy's `bevy_ui/src/accessibility.rs`, `AccessibleLabel`,
`Label`, and the accessibility hooks of the interaction states) is
`pkg/ui/accessibility.v`.

Tests: `a11y_test.v`; the UI side in `pkg/ui/accessibility_test.v`.
