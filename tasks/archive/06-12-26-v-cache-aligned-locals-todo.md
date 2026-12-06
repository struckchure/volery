# V cached builds: aligned locals

- [x] **BA1:** Reproduce and fix the aligned-local issue in private V;
  assert correct output, alignment, cache hits and native invalidation.
- [x] **BA2:** Tried the clean starter build. `camera` passed; cached
  `tinyexr` C references a disabled native feature and prevents a cold
  binary. No edited cached builds were attempted.
- [x] **BA3:** Profiled the ordinary pinned build, verified Metal startup
  and exit, and recorded the specialization round to measure next.
  No rollout.
