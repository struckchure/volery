# volery.pkg.utils

The parts of `bevy_utils` (Bevy 0.20, `crates/bevy_utils`) that later phases need. Spec: [Phase 1](../../docs/phases/phase-01-foundation-libraries.md) §3.9.

```sh
V_MACOS_V3_NO_FALLBACK=1 v -W test utils
```

## API

- **`once(key string) bool`:** true the first time a key is seen in the process, false afterwards. It replaces Bevy's `once!(expr)` macro (`once.rs`), which keeps a static flag per call site.
  - Pass the call site, `if utils.once(@FILE_LINE) { … }`, or any other stable key.
  - A mutex protects the key set, so any thread may call it. `reset_once()` clears the set, for tests.
- **`AtomicIdCounter[T]` and `AtomicId[T]`:** Bevy's `define_atomic_id!` (`atomic_id.rs`).
  - `new_id()` returns process-unique, increasing, non-zero `u32` ids from any thread, starting at 1, through a `sync.stdatomic` fetch-add. It panics when the u32 range is exhausted, as Bevy does.
  - `T` is a marker type, so each id kind is its own type: `const buffer_ids = utils.new_atomic_id_counter[BufferIdMarker]()`, then `buffer_ids.new_id()`.

## Divergences

- **Module-level state without `__global`.** The `once` registry is a module `const` holding a reference, mutated under its mutex. `__global` would need `-enable-globals` in every program that imports the module.
- **Each id type has an explicit counter value**, where Bevy's macro generates a hidden static per type. A V generic cannot own a per-instantiation static.
- **Not provided:**
  - `default()`: V has field defaults.
  - `OnDrop`: use `defer`.
  - `Parallel<T>`: per-worker arrays indexed by worker (roadmap D12).
  - `BufferedChannel`, `BloomFilter`, `PreHashMap`, `TypeIdMap`: added with the phases that use them.
  - `DebugName`.

## Tests

`utils_test.v`: Bevy has no tests for these.
- `once` fires once per key, once per call site, and once across 8 threads × 10,000 calls.
- Ids start at 1 and increase, counters are independent, and 8 threads × 5,000 ids are unique and cover 1..40,000 exactly.
