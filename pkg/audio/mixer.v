module audio

import sync.stdatomic

// The mixing kernel (D21): a fixed voice pool, linear-interpolation
// resampling at each voice's fixed speed, fixed gain, accumulation into
// stereo f32 and a final clamp. The same `MixerCore.mix` runs offline in
// tests (`Mixer.render`) and inside the SDL3 audio callback (output.v).
//
// Real-time rules: `mix` and everything it calls take no locks, allocate
// nothing, free nothing, log nothing and touch no GC-scanned memory. The
// core and its arrays are C-allocated plain values (`calloc`), and the clip
// samples it reads are `malloc_noscan` blocks kept alive by the main
// thread's voice table until the voice is retired (D7).

// out_channels is the mixer's output layout: interleaved stereo.
pub const out_channels = 2

// Voice is one clip playing on the audio thread. Plain values only.
struct Voice {
mut:
	generation u64
	samples    &f32 = unsafe { nil }
	frames     int
	channels   int
	pos        f64
	step       f64
	gain       f32
	active     bool
}

// MixerCore is the audio thread's state, allocated with C `calloc` and
// freed explicitly by `Mixer.shutdown`. The main thread only writes the
// command ring's head and reads `done`; everything else belongs to
// whichever thread runs `mix`.
struct MixerCore {
mut:
	voices   &Voice = unsafe { nil }
	nvoices  int
	out_rate int
	commands Ring
	// done[i] is the generation of the last voice retired on slot i
	// (audio → main, atomic).
	done &u64 = unsafe { nil }
	// scratch holds one callback chunk: scratch_frames stereo frames.
	scratch        &f32 = unsafe { nil }
	scratch_frames int
}

// new_core allocates a core with `nvoices` voices, a ring of `capacity`
// commands and a `scratch_frames`-frame callback chunk; nil when out of
// memory.
fn new_core(nvoices int, capacity int, out_rate int, scratch_frames int) &MixerCore {
	unsafe {
		mut c := &MixerCore(C.calloc(1, sizeof(MixerCore)))
		if isnil(c) {
			return nil
		}
		c.nvoices = nvoices
		c.out_rate = out_rate
		c.scratch_frames = scratch_frames
		c.voices = &Voice(C.calloc(uint(nvoices), sizeof(Voice)))
		c.done = &u64(C.calloc(uint(nvoices), sizeof(u64)))
		c.scratch = &f32(C.calloc(uint(scratch_frames * out_channels), sizeof(f32)))
		c.commands.buf = &Command(C.calloc(uint(capacity), sizeof(Command)))
		c.commands.cap = u64(capacity)
		if isnil(c.voices) || isnil(c.done) || isnil(c.scratch) || isnil(c.commands.buf) {
			free_core(c)
			return nil
		}
		return c
	}
}

// free_core frees a core; only once no thread can run `mix` on it.
fn free_core(c &MixerCore) {
	if isnil(c) {
		return
	}
	unsafe {
		C.free(c.voices)
		C.free(c.done)
		C.free(c.scratch)
		C.free(c.commands.buf)
		C.free(c)
	}
}

// apply_commands drains the command ring (bounded by its capacity).
@[direct_array_access]
fn (mut c MixerCore) apply_commands() {
	mut cmd := Command{}
	for c.commands.pop(mut cmd) {
		if cmd.slot < 0 || cmd.slot >= c.nvoices {
			continue
		}
		mut v := unsafe { &c.voices[cmd.slot] }
		match cmd.kind {
			.play {
				v.generation = cmd.generation
				v.samples = cmd.samples
				v.frames = cmd.frames
				v.channels = cmd.channels
				v.pos = 0
				v.step = f64(cmd.rate) / f64(c.out_rate) * f64(cmd.speed)
				v.gain = cmd.gain
				v.active = cmd.frames > 0
				if !v.active {
					stdatomic.store_u64(unsafe { &c.done[cmd.slot] }, cmd.generation)
				}
			}
			.stop {
				if v.active && v.generation == cmd.generation {
					v.active = false
					stdatomic.store_u64(unsafe { &c.done[cmd.slot] }, cmd.generation)
				}
			}
		}
	}
}

// mix applies pending commands, then writes `frames` stereo frames to
// `out` (`frames * 2` f32): the sum of every active voice, clamped to
// [-1, 1]. A voice that reaches its end is retired in the same call.
@[direct_array_access]
fn (mut c MixerCore) mix(out &f32, frames int) {
	c.apply_commands()
	n := frames * out_channels
	for i in 0 .. n {
		unsafe {
			out[i] = 0
		}
	}
	for slot in 0 .. c.nvoices {
		mut v := unsafe { &c.voices[slot] }
		if !v.active {
			continue
		}
		s := v.samples
		last := v.frames - 1
		end := f64(v.frames)
		mut pos := v.pos
		for f in 0 .. frames {
			if pos >= end {
				break
			}
			i := int(pos)
			j := if i < last { i + 1 } else { i }
			t := f32(pos - f64(i))
			unsafe {
				if v.channels == 1 {
					a := s[i]
					x := (a + (s[j] - a) * t) * v.gain
					out[2 * f] += x
					out[2 * f + 1] += x
				} else {
					l0 := s[2 * i]
					r0 := s[2 * i + 1]
					out[2 * f] += (l0 + (s[2 * j] - l0) * t) * v.gain
					out[2 * f + 1] += (r0 + (s[2 * j + 1] - r0) * t) * v.gain
				}
			}
			pos += v.step
		}
		v.pos = pos
		if pos >= end {
			v.active = false
			stdatomic.store_u64(unsafe { &c.done[slot] }, v.generation)
		}
	}
	for i in 0 .. n {
		unsafe {
			x := out[i]
			if x > 1 {
				out[i] = 1
			} else if x < -1 {
				out[i] = -1
			}
		}
	}
}
