# Screenshot cases awaiting reference review

These capture configurations are not in `examples/ci/*.ron` auto-discovery:
their Metal reference images have not been reviewed or approved. They must not
make the existing default screenshot gate fail merely because no reference
exists, nor may a generated image silently become its own approved reference.

Run the corresponding example with `CI_TESTING_CONFIG` pointing at this file
to capture a candidate. After explicit review, install the approved PNG under
`examples/ci/reference/`, move its configuration to `examples/ci/`, and run the
normal comparison harness. Phase 6 T8 remains incomplete until those cases and
the remaining acceptance matrix are verified.
