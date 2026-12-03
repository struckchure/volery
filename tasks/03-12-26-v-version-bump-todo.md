# V version bump: todo

Plan: [03-12-26-v-version-bump-plan.md](03-12-26-v-version-bump-plan.md).

- [x] VB1: Pin `8f7ab54` (vlang/v master, 2026-12-03). Stock build from the `f4a0789` bootstrap: 15 s. vlang/v#33209 is on `dev`, not in this pin.
- [x] VB2: Each fix left out in turn, on `8f7ab54`:
  - A needed: without it `examples/2d/sprites.v` fails at C compilation (`unknown type name 'volery__pkg__asset__Handle_pbr__StandardMaterial'`).
  - B not needed: without it `3d_scene` and `sprites` build. Without A and B, `3d_scene` fails, so A covers what B fixed.
  - C needed: without it the 12-link chain passes V's 10 GiB limit (stock: 10 links 0.9 GB, 12 over the limit).
  - D needed: without it 20 links take 2.5 GB and 24 pass the limit. Full patch: 40 links, 0.43 s, 0.15 GB.
- [x] VB3: `tools/compiler-patches/8f7ab541-generic-fixes.patch` (A, C, D; B dropped); pin, manifest, toolchain hashes and PATCHES.md updated.
- [x] VB3b: Test batching. V gained `v test` batching between the pins (up to 32 test files of a folder built as one program; `VTEST_BATCH_SIZE`, `VTEST_NO_BATCH`). Batched compile time grows faster than the files: 4 `pkg/ui/layout` fixture files take 52 s batched (137 s with stock `8f7ab54`, 158 s with B restored) against about 4 s each alone, and the folder's 28 files stalled the check for 44+ minutes. Not a dropped hunk: stock V and the full patch do the same. `tools/check.vsh` sets `VTEST_NO_BATCH=1` unless it is set, so each test file builds alone as before; `pkg/ui/layout` then passes 28/28 in 32 s.
- [x] VB3c: Rebased on `f2d0539` (Phases 9–10). Found on `main`, not from the bump: `tools/check.vsh` ran `deps.vsh` without `--dr-wav`, so `internal/dr_wav` failed on a fresh checkout (missing `volery_dr_wav.o`). Added `--dr-wav` to that call.
- [x] VB4: `v run tools/check.vsh` green on `f2d0539` + the bump (2026-12-03, bootstrap stock `8f7ab54`): all checks passed, 1107 V files; tests 25.5 min. Peak memory footprint of example builds, old (`f4a0789` + patch) against new (`8f7ab54` + patch): `2d/sprites` 3.17 → 3.04 GB, `3d/3d_scene` 2.69 → 2.56 GB, `ui/button` 2.54 → 2.40 GB, `3d/wireframe` 2.68 → 2.56 GB (4–5% less each; times not comparable, other builds were running).
- [x] VB5: Commit and push (`VB1`).
- [x] VB6: Pin moved to `49692e6` (vlang/v master, the user's local V, 2026-12-03). The six commits after `8f7ab54` touch only `.github/`, so the patch content, its SHA-256 and the patched-source hashes are unchanged; the patch is renamed `49692e6f-generic-fixes.patch`. `v run tools/check.vsh` green on the new pin (2026-12-03): all checks passed, 1107 V files; tests 27 min.
