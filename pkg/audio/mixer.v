module audio

import math
import sync.stdatomic

// The mixing kernel (D21): a fixed voice pool; per voice, linear-
// interpolation resampling at a step of `source rate / output rate ×
// speed` (so speed changes pitch, as rodio's), a played range that may
// loop, per-ear gains ramped linearly over 5 ms whenever they change,
// accumulation into stereo f32 and a final clamp. The same
// `MixerCore.mix` runs offline in tests (`Mixer.render`) and inside the
// SDL3 audio callback (output.v).
//
// Real-time rules: `mix` and everything it calls take no locks, allocate
// nothing, free nothing, log nothing and touch no GC-scanned memory. The
// core and its arrays are C-allocated plain values (`calloc`), and the clip
// samples it reads are `malloc_noscan` blocks kept alive by the main
// thread's voice table until the voice is retired (D7).

// out_channels is the mixer's output layout: interleaved stereo.
pub const out_channels = 2

// ramp_ms is how long a gain change takes (D21, spec §3).
pub const ramp_ms = 5

// Voice is one clip playing on the audio thread. Plain values only.
struct Voice {
mut:
	generation u64
	samples    &f32 = unsafe { nil }
	channels   int
	start      int // played range [start, end) in clip frames
	end        int
	pos        f64 // clip frame being read
	base_step  f64 // source rate / output rate
	step       f64 // base_step × speed
	played     f64 // source frames advanced since the range start (position)
	gain_l     f32 // current ear gains
	gain_r     f32
	target_l   f32
	target_r   f32
	delta_l    f32 // per-frame ramp steps
	delta_r    f32
	ramp       int // frames left in the ramp
	looping    bool
	spatial    bool
	paused     bool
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
	// positions[i] is slot i's `Voice.played` as f64 bits (audio → main,
	// atomic), stored after each callback.
	positions   &u64 = unsafe { nil }
	ramp_frames int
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
		c.positions = &u64(C.calloc(uint(nvoices), sizeof(u64)))
		c.ramp_frames = out_rate * ramp_ms / 1000
		c.scratch = &f32(C.calloc(uint(scratch_frames * out_channels), sizeof(f32)))
		c.commands.buf = &Command(C.calloc(uint(capacity), sizeof(Command)))
		c.commands.cap = u64(capacity)
		if isnil(c.voices) || isnil(c.done) || isnil(c.positions)
			|| isnil(c.scratch) || isnil(c.commands.buf) {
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
		C.free(c.positions)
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
		if cmd.kind == .play {
			v.generation = cmd.generation
			v.samples = cmd.samples
			v.channels = cmd.channels
			v.start = cmd.start
			v.end = cmd.end
			v.pos = f64(cmd.start)
			v.played = 0
			v.base_step = f64(cmd.rate) / f64(c.out_rate)
			v.step = v.base_step * f64(cmd.speed)
			v.gain_l = cmd.gain
			v.gain_r = cmd.gain_r
			v.target_l = cmd.gain
			v.target_r = cmd.gain_r
			v.ramp = 0
			v.looping = cmd.looping
			v.spatial = cmd.spatial
			v.paused = cmd.flag
			v.active = cmd.end > cmd.start
			if !v.active {
				stdatomic.store_u64(unsafe { &c.done[cmd.slot] }, cmd.generation)
			}
			continue
		}
		if !v.active || v.generation != cmd.generation {
			continue
		}
		match cmd.kind {
			.play {}
			.stop {
				v.active = false
				stdatomic.store_u64(unsafe { &c.positions[cmd.slot] }, 0)
				stdatomic.store_u64(unsafe { &c.done[cmd.slot] }, cmd.generation)
			}
			.set_gain {
				v.target_l = cmd.gain
				v.target_r = cmd.gain_r
				n := if c.ramp_frames > 0 { c.ramp_frames } else { 1 }
				v.delta_l = (v.target_l - v.gain_l) / f32(n)
				v.delta_r = (v.target_r - v.gain_r) / f32(n)
				v.ramp = n
			}
			.set_speed {
				v.step = v.base_step * f64(cmd.speed)
			}
			.pause {
				v.paused = cmd.flag
			}
			.seek {
				p := if cmd.value > 0 { cmd.value } else { 0 }
				v.played = p
				len := f64(v.end - v.start)
				v.pos = f64(v.start) + if v.looping { math.fmod(p, len) } else { p }
				stdatomic.store_u64(unsafe { &c.positions[cmd.slot] }, math.f64_bits(p))
			}
		}
	}
}

// mix applies pending commands, then writes `frames` stereo frames to
// `out` (`frames * 2` f32): the sum of every active, unpaused voice,
// clamped to [-1, 1]. A voice that reaches the end of its range (unless
// looping) is retired in the same call. A paused voice neither sounds nor
// advances.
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
		if !v.active || v.paused {
			continue
		}
		s := v.samples
		start := v.start
		end := v.end
		fend := f64(end)
		len := f64(end - start)
		mut pos := v.pos
		mut gl := v.gain_l
		mut gr := v.gain_r
		mut ramp := v.ramp
		mut done := false
		mut f := 0
		for f < frames {
			if pos >= fend {
				if !v.looping {
					done = true
					break
				}
				pos = f64(start) + math.fmod(pos - f64(start), len)
			}
			i := int(pos)
			mut j := i + 1
			if j >= end {
				j = if v.looping { start } else { i }
			}
			t := f32(pos - f64(i))
			if ramp > 0 {
				ramp--
				if ramp == 0 {
					gl = v.target_l
					gr = v.target_r
				} else {
					gl += v.delta_l
					gr += v.delta_r
				}
			}
			unsafe {
				if v.channels == 1 {
					a := s[i]
					x := a + (s[j] - a) * t
					out[2 * f] += x * gl
					out[2 * f + 1] += x * gr
				} else {
					l0 := s[2 * i]
					r0 := s[2 * i + 1]
					l := l0 + (s[2 * j] - l0) * t
					r := r0 + (s[2 * j + 1] - r0) * t
					if v.spatial {
						// Downmixed by summing, as rodio 0.22.2's `ChannelVolume`
						// does (Bevy's behaviour; decided 2026-12-02, D21).
						x := l + r
						out[2 * f] += x * gl
						out[2 * f + 1] += x * gr
					} else {
						out[2 * f] += l * gl
						out[2 * f + 1] += r * gr
					}
				}
			}
			pos += v.step
			f++
		}
		if !done && !v.looping && pos >= fend {
			done = true
		}
		v.played += f64(f) * v.step
		v.pos = pos
		v.gain_l = gl
		v.gain_r = gr
		v.ramp = ramp
		stdatomic.store_u64(unsafe { &c.positions[slot] }, math.f64_bits(v.played))
		if done {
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
