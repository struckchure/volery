# Phase 6–7 integration onto current main

## Objective

Land the preserved Phase 6–7 work without replacing the completed Phase 5
renderer, material system, shader variants, or examples already on `main`.
This integration is part of the requested landing, not Phase 8.

## Preserved inputs

- Old base: `e16766122bf1b5a87c7af8b8c71de2c73f9f6a88`.
- Complete tracked and untracked work: Git stash
  `2c84601e11bf900dd8f815c5a76b572683789b6b`.
- Frozen QA source: related thread `ksQQpN4aIbOpSvmdGLyUDMRygpLOACrn8ZIBxBBSUy8gb-RGPrCoirF__Fw2`,
  Delta frontier `d20bbb2a-e278-4515-8623-be612ec30a32.2883778`.
- Integration base: `origin/main` at
  `189eebefae1579d4f2aee6e58ccda698ca3d4f6d`.
- Working branch: `integrate/phase-06-07-on-main`.

The stash is a preservation point, not a patch to apply wholesale. Its third
parent contains files that were untracked on the old base. Existing QA
captures validate that old implementation only.

## Canonical architecture

1. Keep Phase 5's `RenderContext`, `ExtractedView`, view targets, render-asset
   preparation, pipeline cache, tracked passes, and phase scheduling.
2. Keep `material` schemas, `pbr.MaterialPlugin`, shader composition/variant
   manifests, and the complete Sokol binding surface.
3. Port tested Phase 6–7 algorithms and asset/data APIs first. Integrate their
   rendering through the canonical phases and view hooks, with one device,
   frame submission, and resource-lifetime owner.
4. Preserve existing Phase 5 shader/material examples as regressions.
5. Do not duplicate `MeshMaterial3d`, device initialization, or presentation.
   Do not suppress existing checks to make the new work compile.

## Ordered slices

See the matching todo file for acceptance and verification of each slice.

- I0: Preserve old work and establish the current-main integration branch.
- I1: Port D11 ownership and its ECS integration without reverting main fixes.
- I2: Port independent geometry, atlas, light, controller, and glTF data work.
- I3: Add concrete materials and 2D extraction to existing material/phases.
- I4: Integrate PBR lighting, shadows, environment, and prepasses.
- I5: Integrate postprocessing, render targets, gizmos, and remaining examples.
- I6: Run old and new regressions, full repository check, and native suites.
- I7: Commit and land with a normal non-force update after rechecking main.

## Validation and landing rules

Focused tests follow each thin slice. Compiler jobs are coordinated to avoid
duplicate expensive builds. Run the exact `v run tools/check.vsh` command on
the integrated source before any commit. The old 150-case Metal/GL result is
not evidence for this new integration.

The user has authorized landing this change on `main`. Fetch before landing;
preserve any further remote changes and never force-push. Report the verified
destination commit, checks actually run, and any external acceptance limits.
D3D11 runtime and independently approved screenshot references remain open
until genuinely exercised; do not relabel candidate captures as approval.
