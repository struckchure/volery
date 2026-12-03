# volery.pkg.feathers

Bevy 0.20's `bevy_feathers`: styled, themed widgets for editors and
inspectors, built on the headless widgets of `pkg/ui_widgets`. Phase 9 T9j
([spec](../../docs/phases/phase-09-interaction-and-widgets.md)). Each Bevy
file is a V file of the same name (controls without `controls/`);
`tokens` and `palette` are submodules.

Widgets are constructor functions, `feathers.button(mut c, feathers.ButtonProps{…})`,
returning the widget's `EntityCommands` (Bevy writes them as BSN scenes).
Scene-list props (`caption`, `rows`, `options`, `contents`) are `Contents`
functions (`text_caption('…')` covers the common case); callers attach
widgets with `.insert(ecs.ChildOf{parent})`, observers with `.observe(…)`, and
override a widget's `Node` with `patch_node`.

Differences from Bevy:

- Fonts and icons ship under `assets/feathers/` (Bevy embeds them);
  `InheritableFont.font` is an asset path, loaded by the observer, and other
  template loads are queued commands (`insert_text_font`, `insert_image_node`).
- `ThemeToken` / `SemanticToken` live in `feathers.tokens`; theme maps are keyed
  by token name; Bevy's `constants::{fonts, icons, size}` are the prefixes
  `fonts_`, `icons_`, `size_`.
- Text styles and `ThemeContext` propagate with `app.HierarchyPropagatePlugin`
  (`pkg/app/propagate.v`), which recomputes the propagated subtrees each run
  instead of Bevy's incremental systems and observers.
- UI materials (alpha pattern, colour planes, colour wheel) are
  `ui_render.quads.MaterialNode{material, params}` with string keys registered
  by `quads.UiMaterialPlugin`; shaders are in `shaders/feathers/`.
- `select` is a V keyword: the select widget is `select_box`.
- Colour planes emit `ValueChange[math.Vec2T[f32]]` (the `math.Vec2` alias is a
  different event type to the compiler).
- `virtual_keyboard` is not ported (none of the three examples uses it).

Each control's file names its other differences. Tests: one `_test.v` per
control (Bevy's own number input and menu tests are ported). Examples:
`examples/ui/feathers_counter.v`, `feathers_number_input.v`, `feathers_gallery.v`.
