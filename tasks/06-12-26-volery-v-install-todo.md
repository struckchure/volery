# Install Volery with V: tasks

Plan: [06-12-26-volery-v-install-plan.md](06-12-26-volery-v-install-plan.md).

- [ ] **CLI16:** Make the engine installable by Git URL. Blocked on V module
  identities; `v install --git` requires `v.mod`, but adding one breaks
  in-checkout builds. The experiments were not shipped.
- [x] **CLI17:** Discover the checkout, prepare shared dependencies with the
  existing tools, build loose files and document the checkout-based flow.
  Focused V tests passed. `volery doctor` and the two-file starter worked
  from an unrelated directory using `VMODULES`; the Metal smoke test
  captured a frame and exited after 20 frames. Tested `new .` with a
  local Git source and with a failed clone that left both starter files.
