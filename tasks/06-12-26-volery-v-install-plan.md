# Install Volery with V

Tasks: [06-12-26-volery-v-install-todo.md](06-12-26-volery-v-install-todo.md).

Use V's Git URL installer and installed module directories instead of a
second cache. `volery deps` discovers the installed engine without a game
checkout. Dependencies stay in that installation's `vendor/bin/` and
reuse the existing build tool. Keep the vendored workflow working.

The installed engine still needs the patched compiler; vvm owns that
compiler and the CLI must run dependency tools against the engine pin.
Validate module naming on the current V pin before changing layout rules.

`v install --git` refuses this repository without `v.mod`. A root manifest
changed in-checkout module identities and caused type errors and a V3
compiler panic. Adding module-boundary markers instead prevented the
examples from finding the engine in a normal checkout. Do not ship either
layout. Until this can be fixed without breaking engine development, use a
regular checkout in `VMODULES` or select it with `VOLERY_ROOT`.

Handle loose desktop files using that engine and its compiler, including the
two-file starter. Scaffold sources before cloning or preparing dependencies
so the game is recoverable if setup fails.
