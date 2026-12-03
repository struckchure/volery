# Todo: Phase 3 — ECS parity and scheduling

Spec: [docs/phases/phase-03-ecs-parity-and-scheduling.md](../../docs/phases/phase-03-ecs-parity-and-scheduling.md) · Plan: [13-11-26-phase-03-ecs-parity-and-scheduling-plan.md](13-11-26-phase-03-ecs-parity-and-scheduling-plan.md)

- [x] **T1 — tasks.** Accept: pools with persistent workers, `scope` helps while waiting, `par_for` batches, worker index, main-thread queue, `Task[T].poll`, single-threaded mode, `TaskPoolPlugin`. Verify: `v -W test tasks/`.
- [x] **T2 — executor.** Accept: non-conflicting systems run in parallel; ordering, sync points and exclusive systems honoured; `par_iter`; ambiguity report; `-d volery_access_check`. Verify: `v -W test ecs/ app/`.
- [x] **T3 — run conditions.** Accept: `run_if`, combinators, `distributive_run_if`, weak edges, `chain_ignore_deferred`, `FallbackErrorHandler`.
- [x] **T4 — system extras.** Accept: pipes and `In`, one-shot systems, `run_system_cached`, `Deferred`, custom commands, stepping.
- [x] **T5 — hooks, required, immutable, removal detection, `Name`.**
- [x] **T6 — observers and events.**
- [x] **T7 — entity access, cloning, remote reservation.**
- [x] **T8 — relationships and hierarchy.**
- [x] **T9 — query extras.**
- [x] **T10 — state.**
- [x] **T11 — transform.**
- [x] **T12 — time-ecs and diagnostic.**
- [x] **T13 — acceptance examples.**
- [x] **T14 — stress test, benchmarks, deferred tests, report.**
