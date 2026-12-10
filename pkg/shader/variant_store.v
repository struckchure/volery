module shader

import crypto.sha256
import os
import rand

// VariantCacheKey identifies a compiled variant, independently of the S1
// manifest key. compiler_version must identify the complete compiler toolchain
// and its output-affecting options, not a machine-specific binary path.
// Identity fields are private: external writers must use new so definitions
// are canonical and source_hash always hashes the exact composed source.
pub struct VariantCacheKey {
	module           string
	defs             string
	dialect          Dialect
	source_hash      string
	compiler_version string
}

// VariantCacheKey.new hashes the exact composed source (including imports and
// dialect-specific preprocessing). Defs use the same sorted, last-name-wins
// semantics as variant_key; definition types and values remain significant.
pub fn VariantCacheKey.new(module string, defs []ShaderDefVal, dialect Dialect, composed_source string, compiler_version string) VariantCacheKey {
	return VariantCacheKey{
		module:           module
		defs:             defs_string(defs)
		dialect:          dialect
		source_hash:      sha256.hexhash(composed_source)
		compiler_version: compiler_version
	}
}

// id is a filesystem-safe digest of an unambiguous, versioned identity. It is
// deliberately separate from ShaderVariant.key, which remains the S1 key.
fn (k VariantCacheKey) id() string {
	mut w := FieldWriter{}
	w.cache_key(k)
	return sha256.hexhash('volery-variant-cache-2\n' + w.out.str())
}

// VariantStore is an optional persistent cache of complete compiled variants.
// It neither composes nor compiles shaders. Build-time and future runtime
// writers use the same put/get contract; S1's VariantTable remains unchanged.
// Opening a store does not create or read anything.
pub struct VariantStore {
	dir string
}

// VariantStore.on_disk opens a cache directory without performing I/O.
pub fn VariantStore.on_disk(dir string) VariantStore {
	return VariantStore{
		dir: dir
	}
}

// 2: storage-image access formats and compute workgroup sizes (Phase 11 T11l).
// 3: entries are written by variant_codec.v, not as JSON.
const variant_cache_format = 3

// The payload checksum detects damaged entries even when they decode.
// This is integrity checking for a disposable local cache, not authentication.
struct StoredVariant {
	format   int
	identity VariantCacheKey
	checksum string
	payload  string
}

fn (s &VariantStore) path(key VariantCacheKey) string {
	return os.join_path(s.dir, key.id() + '.variant')
}

// get returns none for absent, stale, unsupported, unreadable or corrupt
// entries. A different source hash or compiler version is simply another key.
// Misses are never memoized: a later put (even from another store) is visible.
pub fn (s &VariantStore) get(key VariantCacheKey) ?ShaderVariant {
	text := os.read_file(s.path(key)) or { return none }
	entry := decode_stored(text) or { return none }
	if entry.format != variant_cache_format || entry.identity != key
		|| entry.checksum != sha256.hexhash(entry.payload) {
		return none
	}
	variant := decode_variant(entry.payload) or { return none }
	validate_cached_variant(key, variant) or { return none }
	return variant
}

// put stores a complete variant. Invalid input and write failures are errors
// for the writer, unlike get's normal cache misses. Readers only see a complete
// payload on platforms with replacing rename; any interrupted fallback copy
// on other platforms is rejected as a miss by the checksum/decoder.
pub fn (s &VariantStore) put(key VariantCacheKey, variant ShaderVariant) ! {
	validate_cached_variant(key, variant)!
	payload := encode_variant(variant)
	entry := StoredVariant{
		format:   variant_cache_format
		identity: key
		checksum: sha256.hexhash(payload)
		payload:  payload
	}
	os.mkdir_all(s.dir)!
	path := s.path(key)
	tmp := path + '.${rand.uuid_v4()}.tmp'
	defer {
		os.rm(tmp) or {}
	}
	os.write_file(tmp, encode_stored(entry))!
	os.mv(tmp, path)!
}

fn validate_cached_variant(key VariantCacheKey, variant ShaderVariant) ! {
	if key.module == '' || key.source_hash == '' || key.compiler_version == '' {
		return error('shader cache: module, source hash and compiler version must be nonempty')
	}
	if variant.module != key.module || variant.defs != key.defs || variant.dialect != key.dialect {
		return error('shader cache: variant identity does not match cache key')
	}
	if variant.key != variant_key_from_canonical_defs(key.module, key.defs) {
		return error('shader cache: variant manifest key does not match cache key')
	}
	if variant.vertex.is_empty() && variant.fragment.is_empty() && variant.compute.is_empty() {
		return error('shader cache: variant has no stage source')
	}
	check_slots(&variant)!
}
