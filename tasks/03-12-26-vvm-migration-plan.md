# Migrate the V toolchain to vvm (2026-12-03)

Build Volery's V with [vvm](https://github.com/struckchure/vvm) everywhere,
locally and in CI, and delete Volery's own compiler bootstrap
(`tools/toolchain`, `tools/bootstrap_v.vsh`, `.v-toolchain.json`,
`.cache/toolchains`). Todo: [03-12-26-vvm-migration-todo.md](03-12-26-vvm-migration-todo.md).

## Decisions

- **Windows:** vvm gains Windows support, so one bootstrap serves macOS,
  Linux and Windows. Volery keeps no fallback.
- **Verification:** the patch files in `.v-patches/` are the record. vvm
  records their sha256 when it builds, and a build that no longer matches
  `.v-version` and `.v-patches/` is out of date. Volery drops the hashes
  hardcoded in `tools/toolchain/toolchain.v` and `.v-toolchain.json`; a
  patch change is a reviewed code change like any other.
- **vvm in CI:** prebuilt vvm binaries from a release workflow in the vvm
  repo. Volery pins the vvm version it downloads.

## Where things stand

Done before this plan, uncommitted in Volery: the patch moved to
`.v-patches/49692e6f-generic-fixes.patch`; `tools/toolchain` accepts a vvm
build of the approved base and patch (`vvm_build`); README, PATCHES.md and
docs/v-toolchain.md describe vvm. These land in VM6 and are then
simplified by VM7.

## vvm work (repo `struckchure/vvm`)

- **VM1 C snapshot pin.** A `vc <commit>` line in `.v-version` pins the
  vlang/vc snapshot `make local=1` bootstraps from. CI needs it: the
  newest snapshot stopped compiling on x86-64 glibc after Volery's pin
  (`VC_COMMIT` in ci.yml), and Windows uses a different one
  (`WIN_VC_COMMIT`). It takes an optional OS (`vc windows <commit>`).
  Without a line, vvm keeps choosing the snapshot generated from the pinned
  commit, or the newest one before it.
- **VM2 Strict mode for scripts.** `vvm which --strict` (and `vvm install
  --strict`) fail when V's sources have unsaved edits, so a check never
  runs on a hand-edited compiler.
- **VM3 Single cumulative patch.** `vvm patch save --into <file>` folds new
  edits into an existing patch, rewriting it as the full diff from the
  pinned commit, so Volery keeps one patch file.
- **VM4 Windows.** `makev.bat` bootstrap with the pinned `v_win.c`
  snapshot, `.exe` names, a stale-lock check without `kill`, a `v.cmd` shim
  and PowerShell/`cmd` setup in `vvm shellenv`. Tested in vvm's CI on
  `windows-latest`, since there is no local Windows machine.
- **VM5 Release workflow.** A GitHub Actions workflow in vvm that runs
  vvm's tests on macOS, Linux and Windows, and on a `v*` tag publishes
  binaries for macos-arm64, macos-x86_64, linux-x86_64, linux-arm64 and
  windows-x86_64 with sha256 sums. Plus an `install.sh` that fetches one.

## Volery work

- **VM6** Commit the patch move and the vvm support already written.
- **VM7 Check script.** `tools/check.vsh` gets its compiler from
  `vvm which --strict`, re-runs itself under that V when it was started
  with another, and fails when vvm fails. `check_version` goes; vvm
  compares the build with `.v-version` and `.v-patches/`.
- **VM8 CI.** In all three jobs of `.github/workflows/ci.yml`, replace the V
  steps (read the pin, cache, clone V and vc, `make`/`makev.bat`, add to
  PATH, `bootstrap_v.vsh`) with: download the pinned vvm release and check
  its sha256, cache `~/.vvm/projects`, `vvm install`, and
  `VOLERY_V=$(vvm which --strict)`. `VC_COMMIT` and `WIN_VC_COMMIT` move
  into `.v-version`.
- **VM9 Delete the old bootstrap.** `tools/toolchain/`,
  `tools/bootstrap_v.vsh`, `.v-toolchain.json`, the `.cache/toolchains`
  ignore entries.
- **VM10 Docs.** README step 2 (vvm only), PATCHES.md ("How it is applied",
  "Changing it" via `vvm src` and `vvm patch save --into`), delete
  `docs/v-toolchain.md`, the version-pin line in AGENTS.md.
- **VM11** `v run tools/check.vsh` green under vvm on macOS; CI green on
  Linux and Windows; commit and push.

## Order

VM1–VM3 first, then VM6–VM7 locally on macOS. VM4 and VM5 before VM8, since
CI needs released binaries and Windows support. VM9–VM11 last.
