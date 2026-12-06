# V cache: native dependency and declaration regressions

- [x] **BC1:** Assert object, header and flag invalidation, and an unchanged
  cache hit, against pinned V and the private header fix.
- [x] **BC2:** Reduce the missing C declarations to a standalone native
  type by value, and verify the explicit-header control. Do not promote
  transitive implementation headers blindly.
- [x] **BC3:** Check the real starter with the private compiler and record
  the next blocker. Explicit Sokol declarations get past `builtin`;
  aligned-local lowering fails in cached `camera` C. No cold binary,
  so no starter edit timings. The reduced case is in the probe report.
