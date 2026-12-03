# V version bump (2026-12-03)

Move the V pin from `f4a0789` (2026-11-17) to a recent vlang/v master
commit, and keep only the parts of our compiler patch that master still
needs. Todo: [03-12-26-v-version-bump-todo.md](03-12-26-v-version-bump-todo.md).

## New pin

`8f7ab54152dca5646c4cea73aab14c1272e90712`, vlang/v master on 2026-12-03
(1,673 commits after `f4a0789`). It was the newest master commit when the
work started, the patch rebases onto it with offsets only, and Volery builds
with it (VB2–VB4).

The user's chaining fix (vlang/v#33209, fixes C and D) was merged into V's
`dev` branch on 2026-12-02, not into `master`, so this pin does not contain
it. A later bump can drop C and D once master has it.

## Method

For each fix, build `8f7ab54` with the fix left out of the patch and run the
case it exists for:

| Fix | Case |
|---|---|
| A, B | `examples/3d/3d_scene.v`, `examples/2d/sprites.v` (cross-module generic type names) |
| C, D | the `method_chain.v` repro at 12, 20, 24 and 40 links |

Keep a fix only if leaving it out breaks its case. Then run the full check
with the reduced patch.

## Tasks

- **VB1** Pick the pin; build stock V at it.
- **VB2** Test each fix by leaving it out.
- **VB3** Rebase the kept hunks; new patch file `8f7ab541-generic-fixes.patch`;
  update `.v-version`, `.v-toolchain.json`, `tools/toolchain/toolchain.v`,
  PATCHES.md.
- **VB4** `v run tools/check.vsh` green with the new pin (bootstrap: stock
  `8f7ab54`); peak memory of a few heavy example builds, old against new.
- **VB5** Commit and push.

## Test batching

V `8f7ab54` builds up to 32 test files of one folder into a single test
program (`v test` batching, added upstream between the two pins). For
Volery's large generated fixtures that is far slower than building each
file: compile time grows faster than the files' size, and `pkg/ui/layout`
(28 files, 70k lines) stalled the check. It happens with stock V too, so no
patch hunk causes it. `tools/check.vsh` turns batching off
(`VTEST_NO_BATCH=1`, unless already set), which is how tests ran on the
earlier pin.

## After this lands

Everyone's bootstrap V (`~/v`) must be at `8f7ab54`: `tools/check.vsh` and
the toolchain resolver reject any other base. CI builds V from `.v-version`
itself, but still bootstraps from the old vc snapshots (`VC_COMMIT`,
`WIN_VC_COMMIT`); if those can no longer build the new pin, CI will say so.
