# volery.pkg.text

Bevy 0.20's `bevy_text` on a V port of Parley 0.11's layout (`layout.v`:
itemizing and shaping into a pointer-free `ShapedParagraph`; `line_break.v`:
line breaking, alignment, positioned glyphs).

## Editable text (Phase 9 T9g)

| File | Port of |
|---|---|
| `layout_cluster.v` | Parley `layout/cluster.rs` (navigation, hit testing, `visual_offset`) and `Layout::line_for_byte_index` / `line_for_offset` |
| `editing_cursor.v` | Parley `editing/cursor.rs` (`Cursor`) |
| `editing_selection.v` | Parley `editing/selection.rs` (`Selection`, selection geometry) |
| `editing_editor.v` | Parley `editing/editor.rs` (`PlainEditor`, `PlainEditorDriver`, `Generation`) |
| `scroll.v` | Bevy `scroll.rs` (`TextViewport`, `scrollable_text_layout_width`) |
| `text_edit.v` | Bevy `text_edit.rs` (`TextEdit`, `cursor_reveal_rect`, `reveal_cursor`) |
| `editing.v` | Bevy `editing.rs` and `cursor.rs` (`EditableText`, `ApplyTextEdits`, `TextEditChange`, `TextCursorStyle`) |

Differences from Parley and Bevy:

- Parley's borrowed `Cluster<'a>` is the value `LayoutCluster`; methods that
  walk the layout are on `ShapedParagraph`. Cluster pairs are `ClusterPair`.
- Clusters now carry word boundaries (`Boundary.word`, UAX #29 through
  libunibreak), which word movement needs; line boundaries take precedence.
- The editor's style is one `TextStyle` plus `LineBreak` (`set_style`,
  `set_linebreak`) instead of Parley's `StyleSet`; `text()` returns a joined
  string rather than `SplitString`. The IME preedit is not underlined through
  a style: the UI layout draws it from `raw_compose` (`underline_rects`).
- Run and hit-test advances sum cluster advances (correct after
  justification); out-of-flow inline boxes take no width, as in `positioned`.
- `BoundingBox` is f32. Parley's per-cluster emoji flag is approximated from
  the cluster's characters (backspace deletes a whole emoji cluster).
- `TextEdit` is a `kind` enum plus payload fields; the filter is an optional V
  fn (`CharFilter`); the blink period is f32 seconds. Clipboard reads are
  always ready, so a queued paste never waits.
- An empty layout breaks with an unbounded width (Parley's hack) but its lines
  now report the real layout width, as Parley's do (fixes right-aligned empty
  carets).

Tests: `editing_editor_test.v` (insert, delete, words, hit testing, lines,
wrapping, IME, generation, RTL), `scroll_test.v` (Bevy's `scroll.rs` tests),
`editing_test.v` (Bevy's `editing.rs` and `text_edit.rs` tests, filter, max
characters, clipboard, `ApplyTextEdits`).
