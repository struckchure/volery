# volery.pkg.clipboard

Bevy 0.20's `bevy_clipboard`: the `Clipboard` resource with text and image
read and write. Phase 9 T9h ([spec](../../docs/phases/phase-09-interaction-and-widgets.md)).

The OS clipboard is reached through SDL3 (decision D2; Bevy uses arboard), so
`volery.internal.sdl3` allows `clipboard` as an importer (`docs/modules.md`).
SDL's clipboard needs the video subsystem; without it (headless apps, tests)
text goes to an in-process buffer with a one-time warning, which is what Bevy
does without its `system_clipboard` feature. Images travel as PNG
(`image/png`), checked as Bevy's `try_imagedata_from_image` does (RGBA8 only).

Differences from Bevy: `ClipboardRead.poll_result` returns `?ReadResult`
(`.get()` gives the text or the error) since V has no option of a result;
`ClipboardError` is one error struct with a `kind`; there is no pending (web)
read.

Tests: `clipboard_test.v` (fallback text round trip, format check, and text
and PNG image round trips through SDL's clipboard under the dummy video driver).
