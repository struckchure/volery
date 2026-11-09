// Memory features used by ECS storage (D7) and the maths types (D20).

@[aligned: 16]
struct Vec3A {
	x f32
	y f32
	z f32
}

@[aligned: 16]
struct Vec4 {
	x f32
	y f32
	z f32
	w f32
}

struct Vec3 {
	x f32
	y f32
	z f32
}

fn test_int_is_64_bit() {
	// `int` is 8 bytes on the pinned V (and `isize` is deprecated). Storage
	// and C-facing code uses explicit u32 / i32 wherever size matters.
	assert sizeof(int) == 8
	assert sizeof(i32) == 4
}

fn test_aligned_struct_size_and_address() {
	assert sizeof(Vec3) == 12
	assert sizeof(Vec3A) == 16
	assert sizeof(Vec4) == 16
	arr := []Vec3A{len: 7}
	for i in 0 .. arr.len {
		assert u64(voidptr(&arr[i])) % 16 == 0
	}
	h := &Vec4{1, 2, 3, 4}
	assert u64(voidptr(h)) % 16 == 0
}

fn test_malloc_noscan_roundtrip() {
	n := 1024
	unsafe {
		p := &Vec3(malloc_noscan(n * int(sizeof(Vec3))))
		for i in 0 .. n {
			p[i] = Vec3{f32(i), 0, 0}
		}
		gc_collect()
		mut sum := f32(0)
		for i in 0 .. n {
			sum += p[i].x
		}
		assert sum == f32(n * (n - 1) / 2)
		free(p)
	}
}

struct Named {
	s string
}

fn test_scanned_memory_keeps_strings_alive() {
	// Reference-holding components live in scanned memory (D7). A string
	// whose only reference sits in a malloc'd (scanned) block survives GC.
	// Uses a struct wrapper: indexing a `&string` pointer generates invalid C
	// on the pinned V (see README).
	n := 256
	unsafe {
		p := &Named(malloc(n * int(sizeof(Named))))
		for i in 0 .. n {
			p[i] = Named{'name-${i}'}
		}
		for _ in 0 .. 3 {
			_ := []u8{len: 1 << 20}
			gc_collect()
		}
		for i in 0 .. n {
			assert p[i].s == 'name-${i}'
		}
		free(p)
	}
}
