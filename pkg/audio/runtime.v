module audio

import math
import sync.stdatomic
import volery.internal.stb_vorbis

// The main thread's side of the mixer: voice-slot ownership, the PCM roots
// of every voice that may still be read, the pending-stop ledger and
// readback. Every method here runs on the main thread only.

// MixerConfig sizes a mixer; `AudioPlugin` passes its fields through.
@[params]
pub struct MixerConfig {
pub:
	voices           int = 32
	command_capacity int = 256
	sample_rate      int = 48000
	// Frames rendered per chunk inside the device callback (D21 asks the
	// device for 512–1024-frame callbacks; bigger demands are split).
	chunk_frames int = 1024
}

// VoiceId names one playback: a slot and the generation it was started
// with. Generations never repeat within a mixer, so a stale id cannot touch
// a recycled slot.
pub struct VoiceId {
pub:
	slot       int = -1
	generation u64
}

// is_valid reports whether the id names a playback (not the zero value).
pub fn (id VoiceId) is_valid() bool {
	return id.generation != 0
}

// Retired is a voice the audio side has let go of, through reaching its
// end or a Stop. Its samples are no longer read; the slot is free again.
pub struct Retired {
pub:
	voice VoiceId
	owner u64
	// stopped is true when a Stop had been requested for it.
	stopped bool
	// position is where it was, in seconds of its clip from the start of
	// its range (0 after a Stop, as rodio's).
	position f64
}

// PlayRejection is why `Mixer.play` did not start a voice.
pub enum PlayRejection {
	closed      // the mixer was shut down
	no_output   // no audio device could be opened
	voices_full // every voice slot is playing or awaiting retirement
	queue_full  // the command ring is full this frame
	invalid     // bad clip, speed or gain
}

// PlayError is a rejected `Mixer.play`.
pub struct PlayError {
	Error
pub:
	reason PlayRejection
	detail string
}

// msg returns a description of the rejection.
pub fn (e PlayError) msg() string {
	return match e.reason {
		.closed { 'audio: the mixer is shut down' }
		.no_output { 'audio: no audio output${e.detail}' }
		.voices_full { 'audio: all voices are in use' }
		.queue_full { 'audio: the command queue is full' }
		.invalid { 'audio: ${e.detail}' }
	}
}

struct Slot {
mut:
	in_use     bool
	generation u64
	// samples is the root that keeps the voice's clip alive until the
	// audio side has retired it (D7); nil when the slot is free.
	samples &f32 = unsafe { nil }
	// stream and encoded are a streamed clip's decoder (C memory, closed
	// at retirement) and the encoded bytes it reads (rooted here).
	stream         &stb_vorbis.Stream = unsafe { nil }
	encoded        []u8
	owner          u64
	rate           int
	stop_requested bool
	stop_queued    bool
}

// PlayOptions are a voice's starting state (`Mixer.play_with`).
@[params]
pub struct PlayOptions {
pub:
	// volume is the sound's linear volume; gain_l and gain_r are the ear
	// gains of the left and right output channels (1 unless spatial). The
	// output gain is their product.
	volume f32 = 1
	gain_l f32 = 1
	gain_r f32 = 1
	// speed scales pitch and tempo (1 = original).
	speed f32 = 1
	// start and end bound the played range in clip frames; end 0 = the
	// clip's end.
	start int
	end   int
	// looping repeats the range until stopped.
	looping bool
	// spatial averages a stereo clip to mono before the ear gains.
	spatial bool
	paused  bool
}

// OutputState is where a mixer's output is.
pub enum OutputState {
	manual         // no device: `render` drives the mixer (tests, offline)
	device_pending // a device is wanted but not opened yet (opens at first play)
	playing        // a device callback drives the mixer
	disabled       // no device could be opened; output stays off
	shut_down
}

// Mixer is the main-thread handle to the mixing kernel and its output.
@[heap]
pub struct Mixer {
pub:
	config MixerConfig
mut:
	core            &MixerCore = unsafe { nil }
	slots           []Slot
	next_generation u64 = 1
	pending_stops   []int
	state           OutputState
	device          voidptr // &sdl3.AudioStream while playing (output.v)
	subsystem       bool    // the SDL audio subsystem was initialised by us
	warned_disabled bool
}

// Mixer.new returns a mixer driven by `render` (no device).
pub fn Mixer.new(config MixerConfig) !&Mixer {
	if config.voices < 1 || config.voices > 4096 {
		return error('audio: voices must be 1–4096, not ${config.voices}')
	}
	if config.command_capacity < 2 || config.command_capacity > 1 << 20 {
		return error('audio: command_capacity must be 2–1048576, not ${config.command_capacity}')
	}
	if config.sample_rate < 8000 || config.sample_rate > max_sample_rate {
		return error('audio: output sample rate ${config.sample_rate} Hz is out of range')
	}
	if config.chunk_frames < 64 || config.chunk_frames > 16384 {
		return error('audio: chunk_frames must be 64–16384, not ${config.chunk_frames}')
	}
	core := new_core(config.voices, config.command_capacity, config.sample_rate, config.chunk_frames)
	if isnil(core) {
		return error('audio: out of memory')
	}
	return &Mixer{
		config: config
		core:   core
		slots:  []Slot{len: config.voices}
		state:  .manual
	}
}

// output_state returns where the mixer's output is.
pub fn (m &Mixer) output_state() OutputState {
	return m.state
}

// is_shut_down reports whether `shutdown` has run.
pub fn (m &Mixer) is_shut_down() bool {
	return m.state == .shut_down
}

// play starts `src` at linear `gain` and `speed` (1 = original pitch and
// tempo), returning its voice. `owner` is returned with its retirement
// (the ECS layer passes the entity). It never blocks: when every slot is
// taken or the ring is full, the play is rejected.
pub fn (mut m Mixer) play(src &AudioSource, gain f32, speed f32, owner u64) !VoiceId {
	return m.play_with(src, owner, volume: gain, speed: speed)
}

// play_with starts `src` with the given starting state (see `play`).
pub fn (mut m Mixer) play_with(src &AudioSource, owner u64, o PlayOptions) !VoiceId {
	match m.state {
		.shut_down {
			return PlayError{
				reason: .closed
			}
		}
		.disabled {
			return PlayError{
				reason: .no_output
			}
		}
		.device_pending {
			m.open_device() or {
				return PlayError{
					reason: .no_output
					detail: ': ${err.msg()}'
				}
			}
		}
		else {}
	}
	if (isnil(src.samples) && !src.is_streamed()) || src.frames < 1 || src.channels < 1
		|| src.channels > 2
		|| src.sample_rate < 1 {
		return PlayError{
			reason: .invalid
			detail: 'invalid clip'
		}
	}
	if !valid_speed(o.speed) {
		return PlayError{
			reason: .invalid
			detail: 'speed ${o.speed} is not in (0, 256]'
		}
	}
	end := if o.end <= 0 || o.end > src.frames { src.frames } else { o.end }
	start := if o.start < 0 {
		0
	} else if o.start > end {
		end
	} else {
		o.start
	}
	mut slot := -1
	for i, s in m.slots {
		if !s.in_use {
			slot = i
			break
		}
	}
	if slot < 0 {
		return PlayError{
			reason: .voices_full
		}
	}
	// A streamed clip gets its own decoder, opened here (it allocates) and
	// read by the audio side; a window of 4096 frames is decoded at a time.
	mut stream := &stb_vorbis.Stream(unsafe { nil })
	if src.is_streamed() {
		stream = stb_vorbis.Stream.open(src.encoded.data, src.encoded.len, 4096) or {
			return PlayError{
				reason: .invalid
				detail: 'streamed clip: ${err.msg()}'
			}
		}
	}
	generation := m.next_generation
	// The slot is retired: the audio side no longer writes its position.
	stdatomic.store_u64(unsafe { &m.core.positions[slot] }, 0)
	ok := m.core.commands.push(Command{
		kind:       .play
		slot:       slot
		generation: generation
		samples:    src.samples
		stream:     stream
		frames:     src.frames
		channels:   src.channels
		rate:       src.sample_rate
		gain:       clean_gain(o.gain_l)
		gain_r:     clean_gain(o.gain_r)
		value:      f64(clean_gain(o.volume))
		speed:      o.speed
		start:      start
		end:        end
		looping:    o.looping
		spatial:    o.spatial
		flag:       o.paused
	})
	if !ok {
		if !isnil(stream) {
			stream.close()
		}
		return PlayError{
			reason: .queue_full
		}
	}
	m.next_generation++
	m.slots[slot] = Slot{
		in_use:     true
		generation: generation
		samples:    src.samples
		stream:     stream
		encoded:    src.encoded
		owner:      owner
		rate:       src.sample_rate
	}
	return VoiceId{slot, generation}
}

fn valid_speed(speed f32) bool {
	return speed > 0 && !math.is_inf(f64(speed), 0) && speed <= 256
}

fn clean_gain(g f32) f32 {
	return if g > 0 && !math.is_inf(f64(g), 0) { g } else { f32(0) }
}

// live returns the slot of `id` while it may still play: taken by that
// generation and not being stopped.
fn (m &Mixer) live(id VoiceId) ?int {
	if m.state == .shut_down || id.slot < 0 || id.slot >= m.slots.len {
		return none
	}
	s := m.slots[id.slot]
	if !s.in_use || s.generation != id.generation || s.stop_requested {
		return none
	}
	return id.slot
}

// send pushes a control command for a live voice. It returns false only
// when the ring is full (the caller retries on a later frame); a stale or
// stopping voice needs nothing and returns true.
fn (mut m Mixer) send(id VoiceId, c Command) bool {
	slot := m.live(id) or { return true }
	return m.core.commands.push(Command{
		...c
		slot:       slot
		generation: id.generation
	})
}

// set_volume changes a voice's volume. The audio side applies it as a step
// at the voice's next 5 ms poll (`volume_poll_ms`), as rodio's `Player`.
// False when the command queue is full.
pub fn (mut m Mixer) set_volume(id VoiceId, volume f32) bool {
	return m.send(id, Command{
		kind: .set_volume
		gain: clean_gain(volume)
	})
}

// set_ear_gains changes a voice's left and right ear gains. The audio side
// applies them as a step at the voice's next 10 ms poll
// (`spatial_poll_ms`), as rodio's `SpatialPlayer`. False when the command
// queue is full.
pub fn (mut m Mixer) set_ear_gains(id VoiceId, gain_l f32, gain_r f32) bool {
	return m.send(id, Command{
		kind:   .set_ears
		gain:   clean_gain(gain_l)
		gain_r: clean_gain(gain_r)
	})
}

// set_speed changes a voice's speed (pitch and tempo) from the next
// callback; an invalid speed is ignored. False when the queue is full.
pub fn (mut m Mixer) set_speed(id VoiceId, speed f32) bool {
	if !valid_speed(speed) {
		return true
	}
	return m.send(id, Command{
		kind:  .set_speed
		speed: speed
	})
}

// set_paused pauses or resumes a voice. False when the queue is full.
pub fn (mut m Mixer) set_paused(id VoiceId, paused bool) bool {
	return m.send(id, Command{
		kind: .pause
		flag: paused
	})
}

// seek moves a voice to `secs` seconds from the start of its range (past
// the end: a non-looping voice ends; a looping one wraps). False when the
// queue is full.
pub fn (mut m Mixer) seek(id VoiceId, secs f64) bool {
	slot := m.live(id) or { return true }
	frames := if secs > 0 { secs * f64(m.slots[slot].rate) } else { 0 }
	if !m.send(id, Command{
		kind:  .seek
		value: frames
	})
	{
		return false
	}
	// Read back at once; the callback confirms it.
	stdatomic.store_u64(unsafe { &m.core.positions[slot] }, math.f64_bits(frames))
	return true
}

// position returns how far a voice has played, in seconds of its clip
// from the start of its range (loops keep counting, as rodio's), read back
// from the audio side after its last callback. 0 for a voice that is not
// playing.
pub fn (m &Mixer) position(id VoiceId) f64 {
	if m.state == .shut_down || id.slot < 0 || id.slot >= m.slots.len {
		return 0
	}
	s := m.slots[id.slot]
	if !s.in_use || s.generation != id.generation || s.rate < 1 {
		return 0
	}
	return m.slot_position(id.slot)
}

fn (m &Mixer) slot_position(slot int) f64 {
	bits := stdatomic.load_u64(unsafe { &m.core.positions[slot] })
	return math.f64_from_bits(bits) / f64(m.slots[slot].rate)
}

// stop stops a voice. It is never lost: when the ring is full, the stop
// waits in a ledger that `poll` retries, and the slot stays taken until
// the audio side acknowledges. Stale or repeated ids do nothing.
pub fn (mut m Mixer) stop(id VoiceId) {
	if m.state == .shut_down || id.slot < 0 || id.slot >= m.slots.len {
		return
	}
	mut s := &m.slots[id.slot]
	if !s.in_use || s.generation != id.generation || s.stop_requested {
		return
	}
	s.stop_requested = true
	if m.pending_stops.len == 0 && m.push_stop(id.slot) {
		s.stop_queued = true
	} else {
		m.pending_stops << id.slot
	}
}

fn (mut m Mixer) push_stop(slot int) bool {
	return m.core.commands.push(Command{
		kind:       .stop
		slot:       slot
		generation: m.slots[slot].generation
	})
}

// pending_stop_count is the number of stops waiting for ring space.
pub fn (m &Mixer) pending_stop_count() int {
	return m.pending_stops.len
}

// active_voices counts slots not yet retired.
pub fn (m &Mixer) active_voices() int {
	mut n := 0
	for s in m.slots {
		if s.in_use {
			n++
		}
	}
	return n
}

// is_retired reports whether `id` no longer plays (finished, stopped, or
// never started in this mixer).
pub fn (m &Mixer) is_retired(id VoiceId) bool {
	if id.slot < 0 || id.slot >= m.slots.len {
		return true
	}
	s := m.slots[id.slot]
	return !s.in_use || s.generation != id.generation
}

// poll retries ledgered stops, then retires every voice the audio side has
// finished with, dropping its sample root and freeing its slot.
pub fn (mut m Mixer) poll() []Retired {
	if m.state == .shut_down {
		return []
	}
	mut out := []Retired{}
	for i in 0 .. m.slots.len {
		s := m.slots[i]
		if s.in_use && stdatomic.load_u64(unsafe { &m.core.done[i] }) == s.generation {
			out << Retired{
				voice:    VoiceId{i, s.generation}
				owner:    s.owner
				stopped:  s.stop_requested
				position: if s.rate > 0 { m.slot_position(i) } else { 0 }
			}
			// Retired: the audio side reads the stream no more.
			if !isnil(s.stream) {
				mut st := s.stream
				st.close()
			}
			m.slots[i] = Slot{}
		}
	}
	mut left := []int{}
	for slot in m.pending_stops {
		s := m.slots[slot]
		if !s.in_use || !s.stop_requested || s.stop_queued {
			continue
		}
		if left.len == 0 && m.push_stop(slot) {
			m.slots[slot].stop_queued = true
		} else {
			left << slot
		}
	}
	m.pending_stops = left
	return out
}

// render runs the kernel on this thread into `out` (interleaved stereo,
// `out.len / 2` frames), as the device callback would. Only for a mixer
// without a device (`output_state() == .manual`).
pub fn (mut m Mixer) render(mut out []f32) {
	if m.state != .manual {
		return
	}
	m.core.mix(out.data, out.len / out_channels)
}

// shutdown stops output and waits until no callback can run, retires every
// voice, then frees the kernel's memory. Later calls do nothing; the mixer
// cannot be reopened.
pub fn (mut m Mixer) shutdown() {
	if m.state == .shut_down {
		return
	}
	m.close_device()
	m.state = .shut_down
	for i in 0 .. m.slots.len {
		if !isnil(m.slots[i].stream) {
			mut st := m.slots[i].stream
			st.close()
		}
		m.slots[i] = Slot{}
	}
	m.pending_stops.clear()
	free_core(m.core)
	m.core = unsafe { nil }
}
