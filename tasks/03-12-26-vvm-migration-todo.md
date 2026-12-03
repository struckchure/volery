# vvm migration: todo

Plan: [03-12-26-vvm-migration-plan.md](03-12-26-vvm-migration-plan.md).

- [x] VM1: vvm `vc [os] <commit>` line in `.v-version` pins the C snapshot; recorded in `state.json`, so changing it rebuilds. Parsing tested; Volery's lines land with VM8.
- [x] VM2: vvm `--strict` for `which` and `install`: fail on unsaved edits. Tested on Volery's vvm V: an edit to `vlib/os/os.v` fails `which --strict` and lists the file.
- [x] VM3: vvm `patch save --into <file>`: rewrites the last patch as the full diff from the commit before it, then rebuilds. Tested: a second edit folded into a one-patch project; `install --force` from the pinned commit applies the folded patch and runs.
- [x] VM4: vvm on Windows, green in vvm CI (`windows-latest`): V 0.5.1 builds with `make.bat --local` (`makev.bat` on newer V), its vc snapshot and the vlang/tccbin bundle from its time (today's fails to build it); `vvm run`, `which --strict`, the Git Bash shim (paths as `/c/...`) and the PowerShell shim, `activate` and `deactivate` pass.
- [x] VM5: vvm v0.2.0 released (github.com/struckchure/vvm/releases/tag/v0.2.0): five binaries + `SHA256SUMS`; `install.sh` installs and checks one. vvm CI tests Linux, macOS and Windows on every push; macOS jobs use Intel runners (arm64 ones dropped queued jobs after 15 minutes), and the macOS arm64 binary is cross-compiled there (`v -arch arm64`).
- [x] VM6: Patch moved to `.v-patches/`; committed with VM7–VM10 instead of the interim `tools/toolchain` vvm support, which VM9 deletes.
- [x] VM7: `tools/check.vsh` gets its compiler from `vvm which --strict` (37 ms) and re-runs itself under it; `check_version` and the `version` step removed.
- [x] VM8: CI uses the pinned vvm release (`VVM_VERSION: v0.2.0`) in all three jobs, caching `~/.vvm/projects`; vc pins moved to `.v-version` (`vc linux`, `vc windows`). Run 47203453486: Install vvm, Cache the pinned V and Build the pinned V pass in all three jobs (Linux with `vc linux`, Windows with `vc windows`). Its two failures are outside the compiler: SPIRV-Tools' CMakeLists on Windows (`tools/deps.vsh`), and the GL 4.3 run under Xvfb on Linux after the spike builds; left for the non-macOS verification todo.
- [x] VM9: Deleted `tools/toolchain/`, `tools/bootstrap_v.vsh`, `.v-toolchain.json`; `.cache/` stays ignored for the benchmark programs.
- [x] VM10: Docs: README step 2 (vvm), PATCHES.md (how it is applied, changing it with `vvm patch save --into`), docs/v-toolchain.md removed, AGENTS.md, examples/README.md, open plans.
- [ ] VM11: Full check green on macOS under vvm (2026-12-03: all checks passed, 1112 V files, 52 min); CI green on Linux and Windows; commit and push.
