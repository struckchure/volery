# V cache: native dependency and declaration regressions

Keep the project pin and CLI unchanged. Use an isolated V copy and cache
on macOS, one compiler build at a time. Keep V's memory guard enabled.

1. Turn the stale native-header case into a repeatable assertion: a warm
   build must reuse specialization, while a changed object, nested header
   or C flag must produce the new value.
2. Reduce the Sokol failure to the shape of C declaration that is lost
   when V splits generated C. Fix that rule in the private compiler,
   not individual generated symbols. Compare against explicitly
   providing a declaration header as a control; no automatic promotion
   of C implementation headers without an ownership contract. If this
   reveals a broader cache or linkage issue, document the reproducer
   before expanding scope.
3. Try the real starter cold, then with a title edit and new ECS type.
   Report a speedup only if the binaries run and V's trace confirms
   reuse. Compare wall time and peak memory with the earlier baseline.

See the [probe and results](../06-12-26-v-native-cache-probe.md).
