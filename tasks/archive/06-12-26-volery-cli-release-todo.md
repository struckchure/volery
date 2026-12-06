# Volery CLI releases: tasks

Plan: [06-12-26-volery-cli-release-plan.md](06-12-26-volery-cli-release-plan.md).

- [x] **CLI13 — Release pin.** Embed release identity and use its commit in
  `volery new` unless the user overrides the engine source or revision.
  Focused tests passed; a locally stamped binary printed the commit and
  selected it by default in a scaffolding dry run.
- [x] **CLI14 — Release workflow.** Assemble matching native binaries,
  source snapshot and checksums. Validate the workflow and a local package;
  document download, preview, and tag-based publication.
  `actionlint` passed. A local release bundle verified its checksums and
  contained the template and V patches. The unpacked CLI created a game
  pinned to the archived commit after the fixture's default branch advanced.
  The hosted matrix and GitHub publication were not run.
