# volery.pkg.platform

The parts of `bevy_platform` (Bevy 0.20, `crates/bevy_platform`) that later phases need. Spec: [Phase 1](../../docs/phases/phase-01-foundation-libraries.md) §3.9.

```sh
V_MACOS_V3_NO_FALLBACK=1 v -W test platform
```

| File | What |
|---|---|
| `instant.v` | `Instant`: monotonic time in nanoseconds (Bevy re-exports `std::time::Instant`) |
| `dirs.v` | `preferences_dir()` (Bevy's `dirs::preferences_dir`) |
| `hash.v` | `fixed_hash`, `hash_value[T]`, `Hashed[T]` (Bevy's `FixedHasher`, `fixed_hash_one`, `Hashed<V>`) |

## Parity notes and divergences

- **`Instant`** reads vlib's `time.sys_mono_now()`: `clock_gettime(CLOCK_MONOTONIC)` on Linux, `mach_absolute_time` on macOS, `QueryPerformanceCounter` on Windows. The C calls are inside vlib, so this module stays pure V (roadmap Principle 7).
  - Durations are vlib's `time.Duration` (i64 nanoseconds), as in `volery.pkg.time`.
  - `instant_now()` is `Instant::now()`. Differences saturate at zero, as Rust's `duration_since` and `elapsed` have since Rust 1.60; `checked_duration_since` gives none instead.
  - `add` and `sub` panic on overflow, as Rust's `Instant ± Duration` do; `checked_add` and `checked_sub` give none. `<` and `==` compare.
  - `instant_from_nanos` builds one from a raw reading, for tests and for clocks fed from another thread.
- **`preferences_dir() ?string`** follows Bevy's per-OS rules:
  - Linux: `$XDG_CONFIG_HOME` if absolute, else `~/.config`. Relative and empty values are ignored, as the XDG spec requires.
  - macOS: `~/Library/Preferences`.
  - Windows: LocalAppData. Bevy calls `SHGetKnownFolderPath(FOLDERID_LocalAppData)`; Volery reads `%LOCALAPPDATA%`, which Windows sets to the same folder. This avoids a Windows C binding; it differs only if a user overrides the variable.
  - Other systems: none.
- **Fixed hashing: xxHash64, not foldhash.** Bevy's `FixedHasher` is foldhash with a fixed seed over Rust's `Hash` byte stream. Neither can be reproduced in V, so Bevy's hash values are not matched; only their stability matters.
  - `fixed_hash(bytes)` is XXH64 with seed 0, a published algorithm (xxHash's `doc/xxhash_spec.md`). The tests pin its output against the reference implementation (`xxhsum -H1`). The value is the same in every run, on every machine and compiler, and does not depend on vlib's map hash, which may change between V versions.
  - `hash_value[T](v)` is `fixed_hash_one`: it hashes a byte stream defined per type by compile-time reflection, standing in for `#[derive(Hash)]`. Integers and enums are 8 little-endian bytes; floats are their IEEE bits, so 0.0 and -0.0 differ; strings and dynamic arrays are length-prefixed; structs are their fields in order. Maps, references, interfaces and sum types do not compile.
  - `Hashed[T]` holds a value and its hash. Read the value through `.value` (Bevy's `Deref`). `mutate(fn (mut v T))` changes it and recomputes the hash. `==` compares the hashes first, then the values.
- **Not provided:**
  - `PassHash` and `NoOpHash`: V maps choose their own hasher.
  - The `HashMap` / `HashSet` newtypes: V's `map` keeps insertion order, so iteration is deterministic without a fixed seed.
  - `sync` / `cell` shims, `cfg` macros, `AlignedVec` (a Phase 4 rendering concern).

## Tests

`platform_test.v`:
- Bevy's one test, `empty_is_not_absolute` (`dirs/linux.rs:34`).
- Our own tests for the XDG rule, the per-OS directory, `Instant` arithmetic and saturation, the XXH64 reference vectors, structural hashing, and `Hashed`.
