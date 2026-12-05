module aac

import math

// Syntactic elements of a raw_data_block (ISO/IEC 14496-3, table 4.85).
const id_sce = 0
const id_cpe = 1
const id_cce = 2
const id_lfe = 3
const id_dse = 4
const id_pce = 5
const id_fil = 6
const id_end = 7

// Decoder decodes AAC-LC raw data blocks, one 1024-sample frame each.
pub struct Decoder {
pub:
	config Config
mut:
	channels  int
	swb_long  []u16
	swb_short []u16
	ch        [2]Channel
	ics       [2]Ics
	ms_used   [8][64]bool
	seed      u32 = 0x1f2e3d4c
}

// Decoder.new makes a decoder for a stream's configuration. Streams of more
// than two channels are not supported.
pub fn Decoder.new(c Config) !&Decoder {
	if c.channels > 2 {
		return error('aac: ${c.channels}-channel streams are not supported (mono and stereo only)')
	}
	if c.sr_index < 0 || c.sr_index >= sample_rates.len {
		return error('aac: sampling frequency index ${c.sr_index} out of range')
	}
	long, short := band_offsets(c.sr_index)
	return &Decoder{
		config:    c
		channels:  c.channels
		swb_long:  long
		swb_short: short
	}
}

// channel_count is the output's channel count; streams that leave it to a
// program config element take it from their first frame.
pub fn (d &Decoder) channel_count() int {
	return d.channels
}

// decode_frame decodes one raw data block and returns 1024 interleaved
// frames as f32 in [-1, 1].
pub fn (mut d Decoder) decode_frame(data []u8) ![]f32 {
	mut r := BitReader{
		data: data
	}
	mut pcm := [][]f32{}
	for {
		id := int(r.bits(3)!)
		match id {
			id_sce, id_lfe {
				r.skip(4)!
				if pcm.len >= 2 {
					return error('aac: more than two channels')
				}
				d.decode_sce(mut r, pcm.len)!
				mut out := []f32{len: 1024}
				d.ch[pcm.len].synthesize(&d.ics[pcm.len], mut out)
				pcm << out
			}
			id_cpe {
				r.skip(4)!
				if pcm.len > 0 {
					return error('aac: more than two channels')
				}
				d.decode_cpe(mut r)!
				for c in 0 .. 2 {
					mut out := []f32{len: 1024}
					d.ch[c].synthesize(&d.ics[c], mut out)
					pcm << out
				}
			}
			id_dse {
				r.skip(4)!
				align := r.bit()!
				mut count := int(r.bits(8)!)
				if count == 255 {
					count += int(r.bits(8)!)
				}
				if align {
					r.byte_align()
				}
				r.skip(count * 8)!
			}
			id_fil {
				mut count := int(r.bits(4)!)
				if count == 15 {
					count += int(r.bits(8)!) - 1
				}
				r.skip(count * 8)! // extension payloads (SBR, DRC) are not decoded
			}
			id_end {
				break
			}
			id_cce {
				return error('aac: coupling channel elements are not supported')
			}
			else {
				return error('aac: program config elements in raw data blocks are not supported')
			}
		}
	}
	if pcm.len == 0 {
		return error('aac: frame has no audio channels')
	}
	if d.channels == 0 {
		d.channels = pcm.len
	}
	if pcm.len != d.channels {
		return error('aac: frame has ${pcm.len} channels, the stream ${d.channels}')
	}
	mut out := []f32{len: 1024 * pcm.len}
	for i in 0 .. 1024 {
		for c in 0 .. pcm.len {
			out[i * pcm.len + c] = pcm[c][i] / 32768.0
		}
	}
	return out
}

fn (mut d Decoder) decode_sce(mut r BitReader, c int) ! {
	mut ics := &d.ics[c]
	d.read_ics(mut r, mut ics, false)!
	if ics.tns_present {
		d.apply_tns(mut ics)
	}
}

fn (mut d Decoder) decode_cpe(mut r BitReader) ! {
	common := r.bit()!
	mut left := &d.ics[0]
	mut right := &d.ics[1]
	mut ms_mask := 0
	if common {
		read_ics_info(mut r, mut left.info)!
		right.info = left.info
		ms_mask = int(r.bits(2)!)
		if ms_mask == 3 {
			return error('aac: reserved ms_mask_present 3')
		}
		for g in 0 .. left.info.num_groups {
			for s in 0 .. left.info.max_sfb {
				d.ms_used[g][s] = if ms_mask == 1 { r.bit()! } else { ms_mask == 2 }
			}
		}
	}
	d.read_ics(mut r, mut left, common)!
	d.read_ics(mut r, mut right, common)!
	if common {
		d.stereo_tools(mut left, mut right, ms_mask)
	}
	if left.tns_present {
		d.apply_tns(mut left)
	}
	if right.tns_present {
		d.apply_tns(mut right)
	}
}

// stereo_tools applies mid/side and intensity stereo to a channel pair.
fn (d &Decoder) stereo_tools(mut left Ics, mut right Ics, ms_mask int) {
	short := left.info.short()
	swb := if short { d.swb_short } else { d.swb_long }
	mut win := 0
	for g in 0 .. left.info.num_groups {
		for s in 0 .. left.info.max_sfb {
			start := int(swb[s])
			end := int(swb[s + 1])
			rcb := int(right.cb[g][s])
			lcb := int(left.cb[g][s])
			for wi in 0 .. left.info.group_len[g] {
				base := if short { (win + wi) * 128 } else { 0 }
				if rcb == intensity_hcb || rcb == intensity_hcb2 {
					mut scale := f32(math.pow(0.5, 0.25 * f64(right.sf[g][s])))
					if rcb == intensity_hcb2 {
						scale = -scale
					}
					if ms_mask == 1 && d.ms_used[g][s] {
						scale = -scale
					}
					for k in start .. end {
						right.spec[base + k] = left.spec[base + k] * scale
					}
				} else if ms_mask != 0 && d.ms_used[g][s] && lcb != noise_hcb && rcb != noise_hcb {
					for k in start .. end {
						m := left.spec[base + k]
						sd := right.spec[base + k]
						left.spec[base + k] = m + sd
						right.spec[base + k] = m - sd
					}
				}
			}
		}
		win += left.info.group_len[g]
	}
}

// Decoded is a whole decoded stream: interleaved f32 frames.
pub struct Decoded {
pub:
	channels    int
	sample_rate int
	samples     []f32
}

// decode_adts decodes a whole ADTS (`.aac`) stream. ADTS carries no
// encoder delay, so the output starts with the encoder's priming samples.
pub fn decode_adts(data []u8) !Decoded {
	frames := adts_frames(data)!
	mut d := Decoder.new(frames[0].config)!
	mut samples := []f32{cap: frames.len * 1024 * 2}
	for f in frames {
		samples << d.decode_frame(f.data)!
	}
	return Decoded{
		channels:    d.channels
		sample_rate: d.config.sample_rate
		samples:     samples
	}
}

// decode_mp4 decodes the first AAC audio track of an MP4 / M4A file,
// trimmed of the encoder's priming and padding by its edit list, or by
// Apple's `iTunSMPB` tag when it has none.
pub fn decode_mp4(data []u8) !Decoded {
	t := parse_mp4(data)!
	mut d := Decoder.new(t.config)!
	mut samples := []f32{cap: t.samples.len * 1024 * 2}
	for s in t.samples {
		samples << d.decode_frame(data[s.offset..s.offset + s.size])!
	}
	ch := d.channels
	total := samples.len / ch
	mut first := 0
	mut count := total
	if t.edit_media_time >= 0 && t.media_timescale > 0 {
		rate := f64(d.config.sample_rate) / f64(t.media_timescale)
		first = imin(int(f64(t.edit_media_time) * rate), total)
		if t.edit_duration > 0 && t.movie_timescale > 0 {
			count = int(f64(t.edit_duration) * f64(d.config.sample_rate) / f64(t.movie_timescale) + 0.5)
		} else {
			count = total - first
		}
		count = imin(count, total - first)
	} else if t.smpb_priming >= 0 && t.smpb_length > 0 {
		first = imin(int(t.smpb_priming), total)
		count = imin(int(t.smpb_length), total - first)
	}
	return Decoded{
		channels:    ch
		sample_rate: d.config.sample_rate
		samples:     samples[first * ch..(first + count) * ch].clone()
	}
}
