# Phase 6–7 main integration tasks

Plan: [main integration](14-11-26-phase-06-07-main-integration-plan.md).
The original Phase 6–7 task records remain preserved in the source snapshot.

## I0 — preservation and base

- [x] Preserve every tracked/untracked change in a named Git stash and Delta.
- [x] Create an integration branch from the latest fetched main, with no
  changes to the local or remote main branch.
- [x] Record architecture and source provenance.

Verification: Git status is clean before adding this plan; integration HEAD
is `189eebefae1579d4f2aee6e58ccda698ca3d4f6d`.

## I1 — ownership and shared core

- [x] Port automatic ownership, pending-label holds, atomic reclamation, and
  audit while preserving main's ECS/resource changes.
- [x] Retain the standalone-store and explicit handle contracts.
- [x] Run asset/ECS/App lifetime and resource regressions.

Depends on I0. Scope: asset, ECS ownership hooks, minimal App integration.
Initial cold validation passed 26 ECS files and 10 asset/App/new-hook files.
The consolidated parent run
`VJOBS=2 v -nocache -W -cc cc test camera asset` passed all 12 files,
including the complete nine-file asset fixture set and three camera files.
The full repository check remains separate and open below.

## I2 — independent data and algorithms

- [x] Port MikkTSpace/wireframe geometry and atlas building; run their fixtures.
- [x] Port light/cluster/controller and sprite/gizmo CPU APIs without importing
  the old callback renderer.
- [x] Port typed glTF/WorldAsset data and lifecycle with final ownership.

Depends on I0; ownership-dependent tests wait for I1.
Verification: focused `v -W test` commands for each affected module.
`VJOBS=2 v -W test mesh` passed 3/3 files;
`VJOBS=2 v -W test image/atlas_builder_test.v` passed 1/1;
`VJOBS=2 v -W test light` passed 3/3. Their source ports preserve the original
oracle fixtures and provenance. Subsequent cold scene/data validation passed
glTF 6/6, WorldAsset 2/2, glTF scene 5/5 and concrete PBR data 2/2 files
(15 total), plus the non-GPU legacy-spawn example. Transform serialization
retains main's `transform::Transform` path.

The cold consolidated CPU runs passed sprite 2/2, gizmos 2/2 and controller
2/2 files. No CPU data-port claim implies that the newly integrated GPU
adapters have passed.

## I3 — materials and 2D

- [x] Keep generic Phase 5 material APIs and add concrete StandardMaterial
  without duplicate public definitions.
- [x] Integrate sprite, ColorMaterial alpha/UV, generic Material2d specialization,
  instances, tiles, and wireframe with canonical view phases.
- [x] Prove existing custom Phase 5 shaders still compile and render.

Depends on I1–I2. Verification: material/phase tests and bounded 2D readback.

## I4 — physical 3D rendering

- [x] Port packed light/cluster payload and physical material shader semantics.
- [x] Integrate shadow/environment/prepass resources with canonical view lifetime.
- [x] Verify 256th-light, BRDF, furnace, shadow, normal, and depth probes.
  (256th light: CPU `lighting_bounds_test` only; the rest natively, slices 4–6.)

Depends on I3. Preserve pre-exposure and bounded sampler contracts.

## I5 — remaining render integration

- [x] Integrate tone/bloom/AA and image-target policies with existing view targets.
- [x] Integrate canonical GPU teardown hooks, prepared-asset destruction, and
  last-window removal/recreation; resource owners must release before device
  shutdown rather than retaining the old callback renderer's lifecycle.
- [x] Integrate instanced gizmos and standalone light-gizmo bridge.
- [x] Adapt controllers and glTF/Khronos acceptance examples to the shared stack.

Depends on I3–I4. Verification: focused lifecycle tests and native workflows.

## Integration source checkpoint — 14-11-26

The following are **source changes, not acceptance passes**. The sole compiler
slot remains with the physical-lighting/fragment-View ABI checkpoint until its
explicit release. Isolated workers did not run competing compiler/native jobs.

- Canonical 2D adapters now include ColorMaterial texture/mask/UV,
  Material2d schema preparation, sprite mesh/material caches, atlas/flips,
  fragment slicing/tiling, retained instances/tiles and wireframe selection.
  Instance sprites use canonical per-quad culling/sorting/batching, not the
  obsolete indivisible draw type.
- Instanced gizmo bodies use one shared quad; only joints are CPU-tessellated.
  Camera layers, depth/HDR/MSAA and the standalone light-gizmo bridge are
  integrated through canonical hooks. CPU frame capture precedes `Last` clear.
- Canonical teardown now has neutral window-surface callbacks, pre-device
  cleanup hooks, prepared-asset destruction/reprepare, pipeline reset and
  borrowed-image-target ownership. New lifecycle tests are local per-file
  fixtures, not dependent on another `_test.v` file.
- Postprocessing hooks run outside passes, on resolved color, once per batch
  before/after the canonical tone pass. Bloom and display-space FXAA use these
  stages and the existing texture/pipeline caches; no second presenter exists.
- Adjacent batch compatibility includes viewport/output/tone/deband/grading.
  Installed arbitrary post hooks disable cross-camera batching. A new
  `clear:none` batch copies the preceding **scene color**, never its toned
  output. Composition and authored output clears are viewport-scissored.
- Prepared materials retain image asset keys and resolve live views at draw,
  rather than retaining handles invalidated by reload or RTT substitution.
  Sampling the active target is rejected as feedback.
- Complete PBR/standalone environment plugins opt into context-scoped linear
  3D intermediates. Generic-only Phase 5 apps retain their existing defaults.
  Canonical camera tonemapping remains the sole output-tone owner.
- Shadow and environment resource/shader source is integrated, using canonical
  auxiliary mesh snapshots/render assets. Forward receiver wiring, prepasses,
  full StandardMaterial textures/extensions and integrated native proof remain
  active work, not completed checkboxes.
- Fractional depth bias has an additive `constant_f32` override with exact
  cache keys. Material raster overrides preserve mesh/view state; per-entity
  lightmaps partition instance batches and have an explicit mesh-binding edge.

All these source slices require consolidated compiler/unit/shader/native
validation. Formatting and static diff checks are not substitutes.

### Actual consolidated CPU checkpoint

`V_MACOS_V3_NO_FALLBACK=1 VJOBS=2 v -nocache -W -cc cc test render pbr
sprite_render gizmos_render light_gizmos environment_render post_process
anti_alias camera ecs gltf_scene dev_tools/furnace` ran with persistent
`TMPDIR=.cache/integration-tmp/consolidated-cpu-v3`.

Result: **70/83 files passed; 13 failed**, not a green aggregate gate.
The passing set includes all 26 ECS files, all five camera files (including
late-added hidden-parent propagation and cyclic-hierarchy termination), the
standalone light-gizmo bridge, all five glTF scene files (including shared
normal preparation for explicit spawn), live image replacement/removal and
feedback rejection, material raster/required-attribute/lightmap batching,
postprocessing settings/hooks, and independent furnace arithmetic.

The remaining failures exposed new adapter/compiler-boundary issues:
environment raw-pointer slicing and a reserved identifier; optional fixed-array
gizmo segment C generation; shadow/prepass fixture type/pointer/helper-locality
errors; optional-struct comparisons in wireframe tests; missing attachment usage
in the teardown fixture; an option fallback incorrectly referencing `err`; and
sprite flip orientation lost by normalized rectangles. Source corrections are
merged and await cold reruns. Sprite sampling now stores explicit flip axes;
the expected asymmetric UV/border assertions were not relaxed.

The first 64-byte physical checkpoint separately passed 27 Metal and 27
GL-immediate CPU-reference cases, I3 Metal3/GL-immediate3, and the existing
Phase 5 Metal eight-example golden gate with **zero differing pixels and no
reference changes**. This precedes the complete 656-byte material/HDR policy
and does not validate that later source. Default-vsync GL remains the separately
documented host/SDL stall; immediate-mode results are not relabeled as default.

The subsequent complete 656-byte fixed-superset material checkpoint passed
**92 native checks**: Metal physical 18 + material features 28, and the same
46 on **GL immediate presentation**, using MSAA1 and MSAA4. Tolerance remained
four code values; the metallic/roughness fixture reduced illumination to avoid
RGB8 clipping, without a production shader change. These results exercise
materials, not the whole Phase 6–7 exit suite. Shadow/prepass/environment,
sprites/gizmos, postprocessing, RTT/reopen, Khronos and final regression/gate
items below remain independently required.

Compiler ownership transferred back to the I4 owner after the consolidated
run exited, for complete-material shader generation/compile/native proof.
No integration worker commits or pushes have occurred.

### Lead cold adapter rerun

After I4 returned the exclusive compiler slot, the lead ran:

```sh
V_MACOS_V3_NO_FALLBACK=1 VJOBS=2 v -nocache -W -cc cc test \
  sprite_render gizmos_render light_gizmos environment environment_render \
  post_process anti_alias camera ecs gltf_scene dev_tools/furnace \
  dev_tools/tone_probe
```

Result: **54/58 passed**, including all 30 current ECS files in this single
invocation, the stable metadata reentrancy regression, registered-ID insertion,
gizmo adapters, standalone light gizmos, all glTF scene files, postprocessing
and AA, and the repaired sprite sampling/wireframe fixtures.

Four remaining failures are recorded rather than folded into a green gate:
the camera dual-visibility-class fixture and ColorMaterial extraction fail at
runtime; the new tone oracle test used reserved identifier `none`; and the
environment identity quaternion fixture compared signed-zero float bytes.
The last two have narrow source corrections pending cold proof. Camera type
identity/hook emission is being investigated without preregistering test data.

The corrected tone-reference and environment metadata fixtures subsequently
passed an exact two-file cold rerun. Camera/ColorMaterial remain open: emitted
C confirms that bare and qualified generic component arguments produce two
different registry type indices for the same concrete C layout.

The first real shadow draw also exposed a canonical depth-only mapper defect:
Sokol restores a zero color count to one unless the first color format is
explicitly `.none`. The general mapper now sets that format for both absent
fragment state and empty targets. Its new cold test passes, and the native
shadow program reaches capture without Sokol errors. Its lit receiver is still
black, so numerical shadow acceptance correctly fails rather than accepting an
all-black frame while camera type identity is unresolved.

The current full-656 Phase 5 Metal golden gate remains **8/8 build failures,
zero pixel comparisons**, due to missing emitted `Handle[EnvironmentMap]`
layout dependencies in otherwise generic-only applications. Neither unused
constructors nor qualification of the actual component fields repaired the
bounded cold native build. A compiler reproducer/proposed patch is a separate
review artifact; the pinned compiler and `.v-version` have not been changed.
The user authorized building/testing a patched compiler only in an isolated
workspace copy. The first layout-seeding proposal built but still failed the
actual application; it is not an accepted fix. An initial standalone reduction
compiled on the baseline and therefore is not a reproducer. Further proofs use
explicit isolated executables and retain the unchanged installed compiler.

## I6 — integrated acceptance

- [x] Run exact `v run tools/check.vsh` on final source.
- [x] Run Phase 5 shader/material regression captures.
- [x] Run final Phase 6–7 Metal/GL suite on this integration base. (Metal
  done 2026-11-16; macOS GL 4.1 done 2026-12-01/03 in close-out C6 and C7,
  see 01-12-26-phase-06-07-close-out-todo.md; Linux GL and
  D3D11 are in tasks/30-11-26-non-macos-verification-todo.md.)
- [x] Record actual results and retain external D3D11/reference limits.

### Ordered final verification slices

Compiler/native execution is exclusive; source-only work may proceed in
isolated workers while the current owner verifies a slice.

1. [x] Finish I4's complete-material checkpoint: 656-byte UB3, full sixteen-image
   reflection, actual native compilation and numerical material-feature probes.
   The earlier 64-byte results do not satisfy this item.
2. [x] Cold-rerun the thirteen corrected adapter files, all ECS/camera tests
   after registered-ID insertion and immutability changes, plus new owned-uniform,
   resource-validity and CPU tone-reference fixtures.
3. [x] Exercise canonical sprites/material2d/slicing/tiling/atlas/flips,
   retained instances/tiles and 2D/3D wireframe restoration. Confirm actual
   instanced phase batches, not just component creation.
4. [x] Exercise instanced gizmos and standalone light gizmos; shadow kinds,
   filters, masks and caster/receiver controls; raw normal/depth-copy captures;
   HDR environment faces/authored mips and both skybox/transparent plugin orders.
5. [x] Exercise all canonical HDR tone modes and LUTs, grading/camera exposure,
   bloom brightening, measured FXAA edge changes, MSAA off/four, RTT resize and
   removal, and sole-window teardown/reopen with pre-shutdown destruction proof.
6. [x] Run both real Khronos pending-WorldAsset fixtures and both white furnaces,
   plus bounded controller scenes. Interactive controller input remains
   separately identified if no human actually exercises it.
7. [x] Repeat the existing Phase 5 eight-example Metal golden gate on final
   source with zero reference updates; record Metal and GL-immediate separately.
8. [x] Run exact `v run tools/check.vsh` with the full committed manifests and
   all existing checks. Only then prepare the reviewed final per-file source
   diff/hash manifest for the parent if Delta merge alias mapping remains broken.

### Slice results (2026-11-16, macOS M4, Metal, patched compiler, cold builds)

- Slice 2: covered by the exact `tools/check.vsh` run on the integrated asset
  ownership fix (all 764 V files, every test directory cold).
- Slices 3–4 first found four failures, fixed and re-run on final source:
  sprites/instances/tilemaps never drew (sokol rejects gapped attribute
  locations; `render.to_sg` now fills gaps below the highest location),
  `examples/3d/wireframe.v` mixed `WorldAccess` with `Commands`, prepass
  depth-copy/debug and shadow draws errored instead of skipping on a
  not-ready first frame (now skip, as Bevy's nodes do), and the
  authored-mip oracle used a LOD the Apple GPU quantises to 1/64 (roughness
  now 0.125). `sprites.v` now checks pipelines and pixels, including 2D
  wireframe restoration; 3D restoration was checked by inspecting captures.
  Gizmos, all 24 shadow kind/filter/control runs, cascades, six HDR faces and
  both skybox plugin orders pass.
- Slices 5–6: all tone modes and LUTs, exposure, bloom, FXAA/MSAA, RTT
  resize/removal, window reopen, both Khronos fixtures, both furnaces, both
  bounded controller scenes, 9 physical and 14 material-feature cases pass.
  Interactive controller input was not exercised by a human.
- Slice 7: Metal screenshot gate on final source, 12/12 examples (including
  the eight Phase 5 ones), zero differing pixels, no reference updates.
- GL-immediate and D3D11 were not run locally; they stay CI/external work.
- Slice 8: exact `v run tools/check.vsh` on final source, all 764 V files
  passed (tests 41 min, down from 95: `v test <dir>` recursed, so the
  30-minute pkg/shader/build test ran twice; each directory now passes its
  own files).

## I7 — landing

Owned by the parent after source integration and the exact required gate;
the integration worker must not commit or push.

The user explicitly prioritized landing the current implementation checkpoint.
The exact repository checker remains mandatory before committing. Landing this
checkpoint does not mark unrun Phase 6–7 acceptance or external platform gates
complete; their unchecked entries remain follow-up work, not implied passes.

- [x] Review diff and ensure generated binaries/secrets are excluded.
- [x] Fetch and reconcile the current destination without history rewriting.
- [x] Commit with task-prefixed message after required check.
- [x] Push normally to authorized main and verify its remote commit.

Requires I6's exact checker and an honest acceptance record. No Phase 8
implementation before the remaining Phase 6–7 work is finished. (Gate lifted
2026-12-03: Phases 6 and 7 are done on macOS.)
