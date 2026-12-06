module audio

import sync.stdatomic
import volery.internal.stb_vorbis

// Main → audio commands: a lock-free single-producer, single-consumer ring
// of plain values (D21). The main thread is the only producer; whichever
// thread runs `MixerCore.mix` is the only consumer. Commands carry plain
// values and raw sample pointers only, never handles, strings or closures.

enum CommandKind as u8 {
	play
	stop
	set_volume // gain: the volume, applied at the voice's next 5 ms poll
	set_ears   // gain (left ear) and gain_r, applied at the next 10 ms poll
	set_speed  // speed
	pause      // flag: paused or playing
	seek       // value: source frames from the range start
}

struct Command {
mut:
	kind       CommandKind
	slot       int
	generation u64
	samples    &f32 = unsafe { nil }
	// stream is a streamed clip's decoder (`samples` is nil then).
	stream   &stb_vorbis.Stream = unsafe { nil }
	frames   int
	channels int
	rate     int
	gain     f32 // left ear (or both, unless spatial), or the volume
	gain_r   f32
	speed    f32
	start    int // first frame of the played range
	end      int // one past its last frame
	value    f64 // seek target; the volume for play
	looping  bool
	spatial  bool // downmix to mono before the ear gains
	flag     bool
}

// Ring is the command ring. `head` is written only by the producer, `tail`
// only by the consumer; each reads the other's index atomically, and the
// atomic store of an index publishes the slot written before it.
struct Ring {
mut:
	buf  &Command = unsafe { nil }
	cap  u64
	head u64
	tail u64
}

// push appends `c`; false when the ring is full (producer only).
@[direct_array_access]
fn (mut r Ring) push(c Command) bool {
	h := r.head
	if h - stdatomic.load_u64(&r.tail) >= r.cap {
		return false
	}
	unsafe {
		r.buf[h % r.cap] = c
	}
	stdatomic.store_u64(&r.head, h + 1)
	return true
}

// pop takes the oldest command into `c`; false when empty (consumer only).
@[direct_array_access]
fn (mut r Ring) pop(mut c Command) bool {
	t := r.tail
	if t == stdatomic.load_u64(&r.head) {
		return false
	}
	unsafe {
		c = r.buf[t % r.cap]
	}
	stdatomic.store_u64(&r.tail, t + 1)
	return true
}

// free_space is how many more commands fit (producer only).
fn (r &Ring) free_space() int {
	return int(r.cap - (r.head - stdatomic.load_u64(&r.tail)))
}
