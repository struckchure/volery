# Phase 6 T2/T8 acceptance manifest

This is a **partial acceptance manifest, not a completed acceptance report**.
It maps the original [Phase 6 tasks and F1/F2/F3 gates](phases/phase-06-2d-and-gizmos.md)
to canonical examples, tests and screenshot cases. Existing Phase 5 references
are unchanged. The two named T2 references were installed only after explicit
user approval; their exact hashes and capture provenance are recorded
[below](#reference-provenance).
The final-source compiler/unit/native/check gates remain the coordinator's work.

The named T2 helper fixture passed, and both `2d_shapes` and `mesh2d` passed
their native numerical oracles on Metal and GL-immediate. This is not a full
T8 pass: normal comparisons against the installed references, other Phase 6
cases, D3D11 execution and the exact repository gate remain distinct.

## T2 / canonical feature evidence

| Original feature or example | Canonical source / numeric oracle | Supporting tests | Default screenshot case |
|---|---|---|---|
| T2 `2d/2d_shapes`; Mesh2d + ColorMaterial | `examples/2d/2d_shapes.v`: rectangle/circle/ellipse in opaque, mask and blend rows; real phase counts; analytic silhouette interiors/exteriors and linear-color/alpha references | `dev_tools/mesh2d_probe/captures_test.v`, `sprite_render/material_test.v`, `pbr/mesh_material_domain_test.v` | `2d_shapes` |
| T2 `2d/mesh2d`; custom Material2d / specialization | `examples/2d/mesh2d.v`: plain and CHECKERED keys, distinct canonical pipelines, exact uniform slot/size, every checker-cell center and exterior RGB | `dev_tools/mesh2d_probe/captures_test.v`, `sprite_render/material2d_test.v`, `render/phase_test.v` | `mesh2d` |
| Sprite/sheet/atlas/flip/slice/tile; instance and tilemap coverage | Consolidated `examples/2d/sprites.v`: authored atlas/flip/slice/tile visuals plus retained instances, tilemap and actual canonical batch-length assertion | `sprite/sprite_test.v`, `sprite_render/sprite_material_test.v`, `sprite_render/quad_instances_test.v`, `image/atlas_builder_test.v` | `pending/sprites.ron`; reference review pending |
| T6 line bodies and none/bevel/miter/round joints; layer rejection | `examples/gizmos/instanced_gizmos.v`: standalone 2D path, numeric line width/join coverage and hidden-layer rejection after its own native capture | `gizmos_render/geometry_test.v`, `gizmos_render/pipeline_test.v`, `gizmos_render/plugin_test.v` | `pending/instanced_gizmos.ron` (default 2D, no HDR, MSAA off); reference review pending |
| T7 2D barycentric wireframe | Consolidated `sprites.v` includes selected wireframe entities; not a separate approved `wireframe_2d` screenshot | `mesh/wireframe_test.v`, `sprite_render/wireframe_test.v` | Part of `sprites`; independent approval still needed |

These mappings identify coverage sources, not a claim that consolidated scenes
replace every originally named example. In particular `move_sprite`, a dedicated
`wireframe_2d` case, axes and `math/render_primitives` do not gain standalone
approved references from these four configs. Do not infer animation/movement
acceptance from a static atlas scene. No new helper module lives under examples.

## T8 capture and exit contract

All four new configs use **NamedScreenshot only**. They intentionally contain no
`ScreenshotAndExit` or `AppExit`: the examples must reach their own bounded exit
and finish their post-run numeric checks before the harness accepts the process.

| Case | CI event frame (SendEvents counter) | Example-owned capture / exit | Reference required |
|---|---:|---|---|
| `2d_shapes` | 11 | FrameCount 10 capture, >=16 exit; post-run gallery oracle | `examples/ci/reference/2d_shapes.png` |
| `mesh2d` | 11 | FrameCount 10 capture, >=16 exit; post-run UV/color oracle | `examples/ci/reference/mesh2d.png` |
| `sprites` | 12 | FrameCount 12 batch assertion/capture, >=20 exit | `examples/ci/reference/sprites.png` |
| `instanced_gizmos` | 8 | Local counter 8 capture, 12 exit; post-run numeric image oracle | `examples/ci/reference/instanced_gizmos.png` |

The CI counter and FrameCount are separate counters; event frames are selected
before each example's natural exit, not assumed to be identical. Each example
registers `CiTestingPlugin` once after `RenderPlugin`. The existing harness uses
the same deterministic fixed timestep, screenshot discovery, backend tolerances
and reference policy. A nonzero example exit now fails **before PNG comparison
or --update**, even if a PNG was written before a numeric assertion failed.

The `2d_shapes` and `mesh2d` references above have explicit user approval and
are installed. Their normal comparison rerun remains required. The `sprites`
and `instanced_gizmos` references are **still absent**. Their capture recipes
are staged in `examples/ci/pending/`, outside default CI discovery, until a
person independently reviews fresh Metal candidates and explicitly approves
installation. This preserves the existing default gate without claiming these
pending cases passed. `--update` is not approval and has not been run for them.
CI enumerates `examples/ci/*.ron`; move a pending recipe there only together
with its approved reference.

Commands for the coordinator after source/build validation and reference review:

```sh
v run tools/screenshots.vsh 2d_shapes mesh2d
v run tools/screenshots.vsh --backend gl 2d_shapes mesh2d
```

Use the existing Windows runner's D3D11 build flags/DLL setup for the same approved
names; add pending names only after reference review. Run the original Phase 5 cases as regressions too; their tolerances and
reference PNGs are not changed by this patch. Additional environment toggles must
not silently redefine a default reference case.

## Explicit remaining matrix and gates

| Gate / limitation | Remaining evidence |
|---|---|
| F1 feature/unit gate | Compile and run the named T2 examples and focused fixtures on the final integrated source. New source/tests are not a pass result. Consolidated sprite/gizmo scenes do not close missing standalone features by themselves. |
| F2 Metal | Run fresh native cases, let all numeric oracles finish, retain actual results and obtain independent approval of the four candidate images. |
| F2 GL | Run actual GL cases against approved references. Preserve orientation/transfer assertions; do not approve a mirrored or differently encoded image merely because it is repeatable. Record driver and any host present-mode limitation. |
| F2 D3D11 | Requires actual Windows/WARP runner execution; unavailable-platform results must remain explicitly pending. |
| 3D gizmos / HDR / MSAA | Separate native cases below; the four default configs do not represent this environment matrix. |
| F3 | Exact `v run tools/check.vsh` on final integrated source before commit. Formatting, vet and old-source results are not substitutes. |
| Harness nonzero-exit regression | Exercise a run that writes a PNG and then fails: both compare and --update must reject it without copying a reference. This source change was not executed here. |

Keep the 3D/HDR environment matrix outside the narrow default harness rather
than adding per-case environment/build APIs during this fast-track. For example,
after native compilation and current shader generation:

```sh
v -W -o build/instanced_gizmos examples/gizmos/instanced_gizmos.v
VOLERY_GIZMOS_3D=1 VOLERY_PROBE_HDR=0 VOLERY_PROBE_MSAA=1 build/instanced_gizmos build/gizmos-3d-ldr.png
VOLERY_GIZMOS_3D=1 VOLERY_PROBE_HDR=1 VOLERY_PROBE_MSAA=4 build/instanced_gizmos build/gizmos-3d-hdr-msaa4.png
v -W -d volery_gl -o build/instanced_gizmos_gl examples/gizmos/instanced_gizmos.v
VOLERY_GIZMOS_3D=1 VOLERY_PROBE_HDR=1 VOLERY_PROBE_MSAA=4 build/instanced_gizmos_gl build/gizmos-3d-hdr-msaa4-gl.png
```

Recorded 2026-12-01 (Metal, run-time compiled shaders): all eight 2D/3D × LDR/HDR × MSAA 1/4
runs pass; the gate rejects a failing example before comparing or updating
(tasks/archive/01-12-26-phase-06-07-close-out-todo.md, C2).

Extend those explicit native invocations to 2D/3D × LDR/HDR × MSAA1/4 as required,
and exercise the equivalent D3D11 binary on Windows. These are **remaining run
instructions**, not recorded successes or approved references. Backend/fixture
fixes discovered by those cases stay owned by their implementation owners.

## Reference provenance (Phase 6 reference provenance)

Only the following two Metal images were independently reviewed and explicitly
approved by the user, relayed by the integration coordinator on 14 November 2026.
They were copied from the exact approved captures, without running `--update`.
This approval does not cover sprites, gizmos, other references, or the complete
Phase 6 acceptance matrix.

| Reference | SHA256 | Approved capture |
|---|---|---|
| `2d_shapes.png` | `2ce004fe6486d10169d3a4c7ef050419108c5aa425fed15e84db37a75e9f57f8` | `build/screenshots/2d_shapes-metal/screenshot-2d_shapes.png` |
| `mesh2d.png` | `353114d0239abdf0bd49860b236235cdd726094503d0b401bc01330668d2bdcb` | `build/screenshots/mesh2d-metal/screenshot-mesh2d.png` |

Both examples completed their own phase and numerical image assertions before
exiting successfully. The capture batch itself was not green: these references
were then absent, and the separate sprite/gizmo cases exposed other blockers.
A normal comparison run after installation remains required.

Capture source was the integration worktree based on
`189eebefae1579d4f2aee6e58ccda698ca3d4f6d`, including uncommitted integration
changes. Exact example hashes at capture and approval:

```text
a573fbae7c55e8c2db317eeead1743cd284e18ad8cc8ffeb89169d12d243b2c0  examples/2d/2d_shapes.v
9b80d3cdeee431a3a527150652ea333ffb1772a181c5a635e142b8a11f015bce  examples/2d/mesh2d.v
```

The isolated compiler used base
`fe883631f954aac0f078e527e6a33a57c40fb983` plus the reviewed source patch
`4bd7dce10ef7aad73d663b300ae0cc731ff062c9933248b1645bfb70b8c538f0`.
The installed compiler and `.v-version` were unchanged. Capture used the
available focused shader table; exhaustive committed-manifest generation and
the final exact repository check remain separate gates.

Metal and GL-immediate numerical runs passed for both named examples.
These are distinct from approved-reference comparisons. D3D11 execution was
not performed on this host.
