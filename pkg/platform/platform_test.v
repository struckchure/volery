module platform

import os
import time

// --- dirs ---------------------------------------------------------------------

// Bevy crates/bevy_platform/src/dirs/linux.rs:34 `empty_is_not_absolute`.
// preferences_dir() depends on is_absolute_path() returning none for empty
// paths. Bevy compiles the test on Linux only; the function is portable here.
fn test_empty_is_not_absolute() {
	assert is_absolute_path('') == none
}

fn test_relative_is_not_absolute() {
	assert is_absolute_path('config') == none
	assert is_absolute_path('./config') == none
	$if !windows {
		assert is_absolute_path('/etc/xdg')? == '/etc/xdg'
	}
}

fn test_preferences_dir_per_os() {
	$if macos {
		assert preferences_dir()? == os.join_path(home_dir()?, 'Library', 'Preferences')
	} $else $if linux {
		// Bevy's rule: $XDG_CONFIG_HOME when absolute, else ~/.config.
		xdg := os.getenv('XDG_CONFIG_HOME')
		expected := if xdg.starts_with('/') {
			xdg
		} else {
			os.join_path(home_dir()?, '.config')
		}
		assert preferences_dir()? == expected
	} $else $if windows {
		if dir := preferences_dir() {
			assert dir.len > 0
		}
	}
}

// --- Instant ------------------------------------------------------------------

fn test_instant_is_monotonic() {
	a := instant_now()
	b := instant_now()
	assert !(b < a)
	assert b.duration_since(a) >= 0
}

fn test_instant_differences_saturate() {
	a := instant_from_nanos(1_000)
	b := instant_from_nanos(3_500)
	assert b.duration_since(a) == time.Duration(2_500)
	assert a.duration_since(b) == time.Duration(0)
	assert a.checked_duration_since(b) == none
	assert b.checked_duration_since(a)? == time.Duration(2_500)
	assert a.saturating_duration_since(b) == time.Duration(0)
}

fn test_instant_add_sub() {
	a := instant_from_nanos(1_000)
	assert a.add(time.Duration(500)).nanos() == 1_500
	assert a.sub(time.Duration(500)).nanos() == 500
	assert a.add(time.Duration(-200)).nanos() == 800
	assert a.sub(time.Duration(-200)).nanos() == 1_200
	assert a.checked_sub(time.Duration(1_001)) == none
	assert instant_from_nanos(max_u64).checked_add(time.Duration(1)) == none
	assert a.checked_add(time.Duration(min_i64)) == none
	assert a < a.add(time.Duration(1))
	assert a == instant_from_nanos(1_000)
}

fn test_instant_elapsed() {
	a := instant_now()
	time.sleep(2 * time.millisecond)
	assert a.elapsed() >= 2 * time.millisecond
}

// --- hashing --------------------------------------------------------------------

// Reference values from xxHash's `xxhsum -H1` (XXH64, seed 0).
fn test_fixed_hash_matches_xxh64_reference() {
	assert fixed_hash([]u8{}) == u64(0xef46db3751d8e999)
	assert fixed_hash_string('a') == u64(0xd24ec4f1a98c6e5b)
	assert fixed_hash_string('abc') == u64(0x44bc2cf5ad770999)
	// 39 bytes: one 32-byte stripe, then 8-byte and tail paths.
	assert fixed_hash_string('Nobody inspects the spammish repetition') == u64(0xfbcea83c8a378bf1)
	mut b100 := []u8{len: 100}
	for i in 0 .. 100 {
		b100[i] = u8(i)
	}
	assert fixed_hash(b100) == u64(0x6ac1e58032166597)
	// 37 bytes: stripe, then the 4-byte and 1-byte tail paths.
	assert fixed_hash(b100[..37]) == u64(0xd93fa2dfee5c24c9)
}

enum Kind {
	a
	b
}

struct Inner {
	kind Kind
	tags []string
}

struct Key {
mut:
	name  string
	n     int
	f     f32
	inner Inner
	arr   [3]u16
}

fn test_hash_value_is_stable_and_structural() {
	k1 := Key{'x', 3, 1.5, Inner{.b, ['p', 'q']}, [u16(1), 2, 3]!}
	k2 := Key{'x', 3, 1.5, Inner{.b, ['p', 'q']}, [u16(1), 2, 3]!}
	assert hash_value(k1) == hash_value(k2)
	assert hash_value(k1) != hash_value(Key{
		...k1
		n: 4
	})
	assert hash_value(k1) != hash_value(Key{
		...k1
		inner: Inner{.a, ['p', 'q']}
	})
	// Length prefixes keep ['ab', 'c'] and ['a', 'bc'] apart.
	assert hash_value(['ab', 'c']) != hash_value(['a', 'bc'])
	// The byte stream is defined, so the value is pinned.
	assert hash_value(u32(7)) == fixed_hash([u8(7), 0, 0, 0, 0, 0, 0, 0])
	assert hash_value('abc') == fixed_hash([u8(3), 0, 0, 0, 0, 0, 0, 0, `a`, `b`, `c`])
	assert hash_value(f32(0.0)) != hash_value(f32(-0.0))
}

fn test_hashed() {
	mut h := hashed(Key{
		name: 'a'
	})
	assert h.hash() == hash_value(Key{
		name: 'a'
	})
	assert h.value.name == 'a'
	other := hashed(Key{
		name: 'a'
	})
	assert h == other
	h.mutate(fn (mut k Key) {
		k.n = 9
	})
	assert h.value.n == 9
	assert h.hash() == hash_value(h.value)
	assert h != other
}
