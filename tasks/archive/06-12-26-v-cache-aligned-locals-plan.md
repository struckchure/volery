# V cached builds: aligned locals

Use a private copy of the pinned V with the tested dependency-manifest
fix. Keep the shared V pin, CLI and engine unchanged. Use an isolated
cache and one heavyweight build at a time.

1. Fix aligned locals in generated C without losing alignment or changing
   the value type in V. Verify the small case cold and warm with retry
   disabled, and rerun the native-input invalidation probe.
2. Retry the stock starter scene on Metal using the explicit-header
   scratch bindings from the previous probe. If it builds, check the
   title edit and new component, runtime output, reuse, time and memory.
3. If a different compiler bug blocks the starter, record it and profile
   the normal specialization pass rather than broadening the cache patch.

See the [probe and results](../06-12-26-v-cache-aligned-locals-report.md).
