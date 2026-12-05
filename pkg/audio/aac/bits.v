// volery.pkg.audio.aac: an AAC-LC decoder with ADTS and MP4 (ISO BMFF)
// demuxing, for `volery.pkg.audio`'s `aac` and `mp4` loaders (Bevy's
// `aac` and `mp4` features, which go through symphonia; Phase 14 T14d).
// Same scope as symphonia's decoder: AAC Low Complexity, mono and stereo
// (one SCE or CPE), 1024-sample frames. HE-AAC streams decode their AAC-LC
// core (SBR and PS are ignored). Written from ISO/IEC 14496-3; the data
// tables (tables.v) are symphonia's, under the MPL-2.0.
module aac

// BitReader reads big-endian bit fields (MSB first), as AAC bitstreams are
// written.
struct BitReader {
	data []u8
mut:
	pos int // in bits
}

fn (r &BitReader) left() int {
	return r.data.len * 8 - r.pos
}

// bits reads `n` bits (0..32) as an unsigned value.
fn (mut r BitReader) bits(n int) !u32 {
	if n == 0 {
		return 0
	}
	if r.pos + n > r.data.len * 8 {
		return error('aac: unexpected end of data')
	}
	mut v := u32(0)
	mut left := n
	for left > 0 {
		byte_i := r.pos >> 3
		bit_off := r.pos & 7
		avail := 8 - bit_off
		take := if left < avail { left } else { avail }
		chunk := (u32(r.data[byte_i]) >> u32(avail - take)) & ((u32(1) << u32(take)) - 1)
		v = (v << u32(take)) | chunk
		r.pos += take
		left -= take
	}
	return v
}

fn (mut r BitReader) bit() !bool {
	return r.bits(1)! == 1
}

fn (mut r BitReader) skip(n int) ! {
	if r.pos + n > r.data.len * 8 {
		return error('aac: unexpected end of data')
	}
	r.pos += n
}

fn (mut r BitReader) byte_align() {
	r.pos = (r.pos + 7) & ~7
}
