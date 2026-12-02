# Phase 6–7 close-out

Todo: [01-12-26-phase-06-07-close-out-todo.md](01-12-26-phase-06-07-close-out-todo.md).

## Why

Phases 6 and 7 landed as an integration checkpoint (I0–I7, `tasks/14-11-26-phase-06-07-main-integration-*`) that deliberately left acceptance open. An audit on 2026-12-01 checked every open item against the code: most I3/I4 items were stale (built and verified natively in I6's slice results) and are now ticked with evidence. This plan finishes what is genuinely missing so both phases can be marked done on macOS, which also lifts the integration plan's rule "no Phase 8 implementation before the remaining Phase 6–7 work is finished".

## Decisions (user, 2026-12-01)

- **Phase 7 exit criterion** becomes: Volery's reviewed Metal references plus the white-furnace check (exact, ≤1%), not pixel matching against Bevy's own screenshots. Bevy screenshot parity for `testbed/3d` (its Light, Bloom, Gltf, Gizmos, RenderLayers scenes) moves to Phase 11.
- **Human checks**: the user reviews the `sprites` and `instanced_gizmos` references and drives the two camera-controller examples interactively.
- **Linux GL and Windows D3D11** stay in `30-11-26-non-macos-verification-todo.md`; they do not block marking the phases done on macOS (macOS-first verification).

## Work

1. **Paperwork**: tick stale items (done), write the roadmap status lines, tick the spec task lists, rewrite Phase 7's exit criterion.
2. **Quick native runs** (Metal): fog (`VOLERY_SKYBOX_FOG=1` skybox), the 3D gizmos HDR × MSAA matrix, the screenshot harness rejecting a failing example, and the Phase 7 probes re-run on run-time compiled shaders.
3. **Missing acceptance examples**, each small, self-checking where a numeric oracle is natural, with a screenshot recipe where a picture is the evidence:
   - Phase 6: `2d/move_sprite`, `2d/sprite_sheet` (animated atlas index), `gizmos/2d_gizmos` and `gizmos/3d_gizmos` (shapes, axes, grids), `math/render_primitives`.
   - Phase 7: `3d/3d_scene`, `3d/3d_shapes`, `3d/lighting`, `3d/split_screen`, `scene/world_serialization`, `window/screenshot`.
4. **Scope gaps**: `ExtendedMaterial` for 3D and 2D (Bevy's base + extension material), and one richer glTF sample with normal maps and several materials.
5. **macOS GL default-vsync stall**: reproduce, then fix in our SDL layer or record it as a host limit (Linux GL is the GL target that matters).
6. **References**: recipes for the new examples, Metal captures for user review.

Order: 1 → 2 → 3 → 4 → 5, references collected as examples land; one commit per numbered step (task ids C1–C6), each after `v run tools/check.vsh`.
