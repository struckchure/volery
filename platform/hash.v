module platform

import math.bits

// Hashing that gives the same value for the same input in every run, on
// every machine and compiler (Bevy's `FixedHasher`, hash.rs:18-23). Bevy
// uses foldhash with a fixed seed over Rust's `Hash` byte stream; neither
// can be reproduced in V, so Volery uses xxHash64 (XXH64, seed 0), a
// published algorithm with reference test vectors, over a byte stream
// defined below. Values differ from Bevy's; only their stability matters.

const xxh_p1 = u64(0x9E3779B185EBCA87)
const xxh_p2 = u64(0xC2B2AE3D27D4EB4F)
const xxh_p3 = u64(0x165667B19E3779F9)
const xxh_p4 = u64(0x85EBCA77C2B2AE63)
const xxh_p5 = u64(0x27D4EB2F165667C5)

// fixed_hash returns the XXH64 hash (seed 0) of `data`.
pub fn fixed_hash(data []u8) u64 {
	return xxh64(data, 0)
}

// fixed_hash_string returns the XXH64 hash (seed 0) of the string's bytes.
pub fn fixed_hash_string(s string) u64 {
	return xxh64(s.bytes(), 0)
}

// xxh64 is XXH64 as specified in xxHash's doc/xxhash_spec.md.
fn xxh64(data []u8, seed u64) u64 {
	n := data.len
	mut i := 0
	mut h := u64(0)
	if n >= 32 {
		mut v1 := seed + xxh_p1 + xxh_p2
		mut v2 := seed + xxh_p2
		mut v3 := seed
		mut v4 := seed - xxh_p1
		for i + 32 <= n {
			v1 = xxh_round(v1, read_u64_le(data, i))
			v2 = xxh_round(v2, read_u64_le(data, i + 8))
			v3 = xxh_round(v3, read_u64_le(data, i + 16))
			v4 = xxh_round(v4, read_u64_le(data, i + 24))
			i += 32
		}
		h = bits.rotate_left_64(v1, 1) + bits.rotate_left_64(v2, 7) + bits.rotate_left_64(v3,
			12) + bits.rotate_left_64(v4, 18)
		h = xxh_merge(h, v1)
		h = xxh_merge(h, v2)
		h = xxh_merge(h, v3)
		h = xxh_merge(h, v4)
	} else {
		h = seed + xxh_p5
	}
	h += u64(n)
	for i + 8 <= n {
		h ^= xxh_round(0, read_u64_le(data, i))
		h = bits.rotate_left_64(h, 27) * xxh_p1 + xxh_p4
		i += 8
	}
	if i + 4 <= n {
		h ^= u64(read_u32_le(data, i)) * xxh_p1
		h = bits.rotate_left_64(h, 23) * xxh_p2 + xxh_p3
		i += 4
	}
	for i < n {
		h ^= u64(data[i]) * xxh_p5
		h = bits.rotate_left_64(h, 11) * xxh_p1
		i++
	}
	h ^= h >> 33
	h *= xxh_p2
	h ^= h >> 29
	h *= xxh_p3
	h ^= h >> 32
	return h
}

fn xxh_round(acc u64, input u64) u64 {
	return bits.rotate_left_64(acc + input * xxh_p2, 31) * xxh_p1
}

fn xxh_merge(acc u64, val u64) u64 {
	return (acc ^ xxh_round(0, val)) * xxh_p1 + xxh_p4
}

fn read_u64_le(b []u8, i int) u64 {
	return u64(b[i]) | (u64(b[i + 1]) << 8) | (u64(b[i + 2]) << 16) | (u64(b[i + 3]) << 24) | (u64(b[i + 4]) << 32) | (u64(b[i + 5]) << 40) | (u64(b[i + 6]) << 48) | (u64(b[i + 7]) << 56)
}

fn read_u32_le(b []u8, i int) u32 {
	return u32(b[i]) | (u32(b[i + 1]) << 8) | (u32(b[i + 2]) << 16) | (u32(b[i + 3]) << 24)
}

// hash_value returns the fixed hash of `v` (Bevy's `fixed_hash_one`, the
// role Rust's `#[derive(Hash)]` plays). The byte stream is defined by
// type, through compile-time reflection:
// - integers and enums: 8 bytes, little-endian, sign-extended
// - f32 / f64: their IEEE bits as 8 bytes (so 0.0 and -0.0 differ)
// - bool: one byte; string: its length (8 bytes) then its bytes
// - dynamic arrays: the length then each element; fixed arrays: each element
// - structs: each field in declaration order
// Other types (maps, references, interfaces, sum types) do not compile.
pub fn hash_value[T](v T) u64 {
	mut h := ValueHasher{}
	h.write(v)
	return xxh64(h.buf, 0)
}

struct ValueHasher {
mut:
	buf []u8
}

fn (mut h ValueHasher) put_u64(x u64) {
	for k in 0 .. 8 {
		h.buf << u8(x >> (8 * k))
	}
}

fn (mut h ValueHasher) write[T](v T) {
	$if T is string {
		h.put_u64(u64(v.len))
		h.buf << v.bytes()
	} $else $if T is bool {
		h.buf << u8(v)
	} $else $if T is $int {
		h.put_u64(u64(i64(v)))
	} $else $if T is f32 {
		h.put_u64(u64(bits.f32_bits(v)))
	} $else $if T is f64 {
		h.put_u64(bits.f64_bits(v))
	} $else $if T is $enum {
		h.put_u64(u64(i64(v)))
	} $else $if T is $array_dynamic {
		h.put_u64(u64(v.len))
		for e in v {
			h.write(e)
		}
	} $else $if T is $array_fixed {
		for e in v {
			h.write(e)
		}
	} $else $if T is $struct {
		$for f in T.fields {
			h.write(v.$(f.name))
		}
	} $else {
		$compile_error('hash_value: supported types are numbers, bool, string, enums, arrays and structs of them')
	}
}

// Hashed is a value with its precomputed fixed hash (Bevy's `Hashed<V>`,
// hash.rs:44), so maps and caches keyed by large values hash them once.
// The value is read through `.value` (Bevy's `Deref`); change it with
// `mutate`, which recomputes the hash.
pub struct Hashed[T] {
	hash u64
pub:
	value T
}

// hashed wraps `v` with its hash (`Hashed::new`).
pub fn hashed[T](v T) Hashed[T] {
	return Hashed[T]{
		hash:  hash_value(v)
		value: v
	}
}

// hash returns the precomputed hash.
pub fn (h Hashed[T]) hash() u64 {
	return h.hash
}

// mutate changes the value through `f` and recomputes the hash.
pub fn (mut h Hashed[T]) mutate(f fn (mut v T)) {
	mut v := h.value
	f(mut v)
	h = hashed(v)
}

// == compares the hashes first, then the values (Bevy's `PartialEq`).
pub fn (a Hashed[T]) == (b Hashed[T]) bool {
	return a.hash == b.hash && a.value == b.value
}
