# Volery CLI review follow-up: tasks

Plan: [06-12-26-volery-cli-review-plan.md](06-12-26-volery-cli-review-plan.md).

- [x] **CLI9:** Safe cleanup and source-keyed artifacts. Focused tests cover
  unsafe source stems, same-name programs, targeted cleanup, and the keystore.
- [x] **CLI10:** Foreground input and Windows process-tree cleanup. A macOS PTY
  fixture read a line and a separate run timed out with exit 124. The Windows
  binary cross-compiled; native Job Object verification is still owed.
- [x] **CLI11:** Honest Android launch status and supported hosts. On the
  arm64 emulator, a fixture exiting 0 passed, a fixture exiting 7 logged
  its status and failed, and a third run timed out with exit 124. Fake ADB
  covered native crash, unconfirmed exit and lost connection; the Windows
  host guard is covered by a focused test.
- [x] **CLI12:** Precompile supplied shader keys without starting a game.
  Built `clear_color` with `--shader-keys-only`, checked that the shader cache
  was packaged and no recording run occurred, and captured a WebGL2 frame.
