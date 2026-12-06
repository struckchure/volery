# V cache: aligned-local probe

The small test passed normal compilation and failed the pinned
native bridge with both a missing `alloca` declaration and an extra
dereference. A private compiler built from the same pinned source
passes all three paths: normal, bridge cold, and bridge warm. The
script checks 16-byte alignment, a mutating receiver, a by-value
receiver, and the result of the overloaded operator. The warm test
requires `cgen (cached)`, and bridge tests disable retry.

```sh
sh tools/probe_v_aligned_cache.sh /absolute/path/to/private/v
sh tools/probe_v_native_cache.sh /absolute/path/to/private/v
```

## Private source changes

- In `vlib/v/gen/c/cleanc.v`, `expected_expr_actual_type` uses the
  recorded indirect value type for identifiers that codegen already
  implicitly dereferences. This describes the expression after
  emission, not the underlying storage pointer.
- In `vlib/v/gen/c/fn.v`, `receiver_ident_storage_is_pointer` also
  checks the emitted value instead of the backing storage when that
  same implicit dereference applies.
- The aligned allocation sites in `stmt.v` use a generated
  `V3_ALIGNED_ALLOCA` macro. TCC uses its declared `alloca`, and Clang
  or GCC uses `__builtin_alloca` even when they are compiling a unit
  emitted for the TCC bridge. The allocation and alignment arithmetic
  are unchanged.

The private compiler also contains the previous native-source
dependency-manifest fix. The cold-graph exception is opted into only
for the full scratch starter; the small regressions do not need it.
No changes to the shared compiler, `.v-patches`, CLI or engine.

To repeat the private change, use the three source locations above.
In the first two functions, insert the following immediately after
confirming that the node is an identifier and before the existing
type/storage lookup:

```v
// expected_expr_actual_type
if g.local_storage_needs_implicit_deref(node.value) {
    if value_type := g.local_indirect_value_type(node.value) {
        return value_type
    }
}
// receiver_ident_storage_is_pointer
if g.local_storage_needs_implicit_deref(node.value) {
    if value_type := g.local_indirect_value_type(node.value) {
        return value_type is types.Pointer
    }
}
```

In the C preamble define `V3_ALIGNED_ALLOCA(n)` to `alloca(n)` in
the existing `__TINYC__` guard and `__builtin_alloca(n)` in an
`#elif defined(__clang__) || defined(__GNUC__)` branch. Use the macro
in both aligned stack allocation sites. This is an experiment, not a
patch proposed for upstream: the existing V unit test for the old
`alloca` spelling would need updating, and other targets need testing.

## Full starter: another cached-code failure

The scratch build with explicit Sokol declarations and the private
aligned-local changes compiled the previously failing `camera` unit.
It then stopped in the cached `tinyexr` unit: the generated C retains
`tinyexr__take_error`, which calls `FreeEXRErrorMessage`. The native
header and library are disabled in this build (`volery_exr` is not
defined). That helper is only called from the enabled feature paths
in the V source. This is a different problem from aligned storage:
the cached C path emits a function that relies on a disabled native
feature.

The cold attempt took 77.35 s and peaked at 3.18 GB. V reported
33.47 s in monomorphization. Retry was disabled and no binary was
produced, so there are no Metal launch or title/component edit
measurements for the cached build. Do not enable the bridge in Volery
or work around this by enabling EXR in the starter.

## Next direction: speed up specialization without the cache

The pinned compiler built the same scratch starter normally with
`VJOBS=1 v -nocache -v -show-timings -o build/normal src`. It took
**47.50 s** wall time, **31.47 s** in specialization, and peaked at
**3.83 GB**. The binary ran on Metal and exited successfully after
eight scripted frames.

In V's verbose trace, the first specialization pass took 21.70 s
and the second round of that pass took 9.80 s. The second round's
logged scan and generic-method selection were only 0.155 s and
0.113 s; the end-of-round checkpoint comes after
`drain_pending_generic_fn_specs`. This narrows the next measurement
to draining the queued specializations: split batch setup/copying,
specialization body transforms, and publication before deciding what
to optimize. The checkpoint is elapsed time for the whole round,
not a direct timing of the drain function. No optimization to the
normal compile path was made.
