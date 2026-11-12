// volery.pkg.platform: the parts of `bevy_platform` later phases need
// (crates/bevy_platform): a monotonic `Instant`, `preferences_dir`, and
// hashing that gives the same value in every run (`fixed_hash`,
// `hash_value`, `Hashed[T]`). Bevy's collections, sync shims and cfg
// macros have V equivalents built in and are not reproduced. Parity notes
// are in README.md.
module platform
