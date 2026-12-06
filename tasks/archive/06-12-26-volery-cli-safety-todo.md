# Volery CLI review follow-up: tasks

Plan: [06-12-26-volery-cli-safety-plan.md](06-12-26-volery-cli-safety-plan.md).

- [x] **CLI23:** Keep the selected engine first and preserve checked-out submodules.
  A real V build chose the vendored module over a global one. A Git
  fixture kept its local submodule commit, initialized a missing sibling
  after resolving the mismatch, and scaffolded nested submodules.
- [x] **CLI24:** Isolate build profiles and clean iOS device artifacts.
  Built both desktop profiles, reused the release artifact, and tested
  iOS simulator and device cleanup paths in a fixture.
- [x] **CLI25:** Serve existing web files outside a checkout; keep doctor read-only.
  Tested serving and shutdown with Veb, and used a vvm fixture to confirm
  doctor never installed V and made no calls in a dry run.
