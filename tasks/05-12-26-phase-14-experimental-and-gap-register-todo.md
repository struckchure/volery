# Todo: Phase 14 — Experimental and gap register

Written 2026-12-05. [Plan and decisions](05-12-26-phase-14-experimental-and-gap-register-plan.md).
Spec: [phase-14-experimental-and-gap-register.md](../docs/phases/phase-14-experimental-and-gap-register.md).
Tick each item here, in the spec's task list (§5) and in the roadmap's Progress in the same commit.
Items still waiting on scope decisions are marked (proposed).

- [ ] **T14a — Native-API escape hatch.** `pkg/render/native` over sokol's Metal getters;
  pre-frame command buffer, in-pass encoder access with state-cache reset, raw handles,
  MSL compilation with extensions. Tests: feature probe, handle round-trip, pre-frame ordering.
- [ ] **T14b — GPU timestamps.** Whole-frame on Metal (marker command buffers), per span on
  GL 4.3 and D3D11; `elapsed_gpu` diagnostics; Tracy GPU zones. Test: frame GPU time recorded.
- [ ] **T14c — Freestanding builds.** `ecs`, `math`, `app` with `-freestanding`;
  `examples/no_std/library`. Test: focused freestanding build script and host run.
- [ ] **T14d — AAC/MP4.** `pkg/audio` MP4 demuxer and AAC-LC decoder. Test: `afconvert`
  fixtures against `afconvert` decodes; malformed input.
- [ ] **T14e — Mesh shaders.** Task/mesh GLSL → MSL, mesh pipelines, `mesh_shader_intro`.
- [ ] **T14f — Ray-tracing scene.** BLAS/TLAS, ray queries in GLSL → MSL. Test: ray-query hits.
- [ ] **T14g — Solari pathtracer.** `solari/pathtracer`, `3d/solari` in pathtracer mode.
- [ ] **T14h — Solari realtime** (proposed: defer).
- [ ] **T14i — Meshlets** (proposed: defer).
- [ ] **T14j — DLSS / DLSS-RR** (proposed: drop).
- [ ] **T14k — WebGPU on the web** (proposed: defer until Phase 12's web build lands).
- [ ] **T14z — Report.** Phase report, gap register and roadmap updated; plan and todo archived.
