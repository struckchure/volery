module audio

// The SPSC command ring across two threads: order, wrap-around and
// saturation.

struct RingBox {
mut:
	r Ring
}

fn consume(mut b RingBox, total u64) u64 {
	mut want := u64(1)
	mut cmd := Command{}
	mut errors := u64(0)
	for want <= total {
		if b.r.pop(mut cmd) {
			if cmd.generation != want || cmd.slot != int(want % 7) {
				errors++
			}
			want++
		}
	}
	return errors
}

fn test_ring_two_threads_wrap_in_order() {
	cap := 8
	mut b := &RingBox{
		r: Ring{
			buf: unsafe { &Command(C.calloc(uint(cap), sizeof(Command))) }
			cap: u64(cap)
		}
	}
	defer {
		unsafe { C.free(b.r.buf) }
	}
	total := u64(200_000)
	t := spawn consume(mut b, total)
	mut full := 0
	mut next := u64(1)
	for next <= total {
		if b.r.push(Command{
			kind:       .stop
			slot:       int(next % 7)
			generation: next
		})
		{
			next++
		} else {
			full++
		}
	}
	errors := t.wait()
	assert errors == 0
	assert b.r.head == total && b.r.tail == total
	// The producer met a full ring at least once with only 8 slots.
	assert full > 0
}

fn test_ring_full_and_empty() {
	mut r := Ring{
		buf: unsafe { &Command(C.calloc(2, sizeof(Command))) }
		cap: 2
	}
	defer {
		unsafe { C.free(r.buf) }
	}
	mut c := Command{}
	assert !r.pop(mut c)
	assert r.push(Command{ generation: 1 })
	assert r.push(Command{ generation: 2 })
	assert !r.push(Command{ generation: 3 })
	assert r.free_space() == 0
	assert r.pop(mut c) && c.generation == 1
	assert r.push(Command{ generation: 3 })
	assert r.pop(mut c) && c.generation == 2
	assert r.pop(mut c) && c.generation == 3
	assert !r.pop(mut c)
	assert r.free_space() == 2
}
