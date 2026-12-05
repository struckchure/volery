module aac

// sample_rates are the sampling frequencies by sampling_frequency_index.
const sample_rates = [96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, 11025,
	8000, 7350]!

// tns_max_bands_long and tns_max_bands_short limit TNS for AAC-LC by
// sampling_frequency_index (ISO/IEC 14496-3, table 4.156).
const tns_max_bands_long = [31, 31, 34, 40, 42, 51, 46, 46, 42, 42, 42, 39, 39]!
const tns_max_bands_short = [9, 9, 10, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14]!

// Config is a stream's AudioSpecificConfig (or ADTS header) as far as an
// AAC-LC decoder needs it.
pub struct Config {
pub:
	object_type int // 2 = AAC LC
	sample_rate int // of the AAC core (HE-AAC's SBR doubles it; not decoded)
	sr_index    int
	channels    int
}

// sr_index_for returns the sampling_frequency_index whose band tables fit
// `rate` (ISO/IEC 14496-3, table 4.82 ranges).
fn sr_index_for(rate int) int {
	limits := [92017, 75132, 55426, 46009, 37566, 27713, 23004, 18783, 13856, 11502, 9391]
	for i, l in limits {
		if rate >= l {
			return i
		}
	}
	return 11
}

// parse_asc parses an AudioSpecificConfig (from an MP4 `esds` box).
pub fn parse_asc(data []u8) !Config {
	mut r := BitReader{
		data: data
	}
	mut aot := read_object_type(mut r)!
	sr_index, rate := read_sample_rate(mut r)!
	channels := int(r.bits(4)!)
	if aot == 5 || aot == 29 {
		// HE-AAC (SBR, PS): the core is AAC-LC at the base rate; skip the
		// extension rate and read the core's object type.
		read_sample_rate(mut r)!
		aot = read_object_type(mut r)!
	}
	if aot != 2 {
		return error('aac: audio object type ${aot} is not supported (AAC-LC only)')
	}
	// GASpecificConfig
	if r.bit()! {
		return error('aac: 960-sample frames are not supported')
	}
	if r.bit()! {
		r.skip(14)! // core coder delay
	}
	return Config{
		object_type: aot
		sample_rate: rate
		sr_index:    sr_index
		channels:    channels
	}
}

fn read_object_type(mut r BitReader) !int {
	aot := int(r.bits(5)!)
	return if aot == 31 { 32 + int(r.bits(6)!) } else { aot }
}

fn read_sample_rate(mut r BitReader) !(int, int) {
	idx := int(r.bits(4)!)
	if idx == 15 {
		rate := int(r.bits(24)!)
		return sr_index_for(rate), rate
	}
	if idx >= sample_rates.len {
		return error('aac: reserved sampling frequency index ${idx}')
	}
	return idx, sample_rates[idx]
}

// AdtsFrame is one ADTS frame's raw data block.
struct AdtsFrame {
	config Config
	data   []u8
}

// adts_frames splits an ADTS stream into its frames' raw data blocks.
fn adts_frames(data []u8) ![]AdtsFrame {
	mut out := []AdtsFrame{}
	mut pos := 0
	// Skip an ID3v2 tag in front of the stream.
	if data.len >= 10 && data[0] == `I` && data[1] == `D` && data[2] == `3` {
		size := (int(data[6] & 0x7f) << 21) | (int(data[7] & 0x7f) << 14) | (int(data[8] & 0x7f) << 7) | int(data[9] & 0x7f)
		pos = 10 + size
	}
	for pos + 7 <= data.len {
		mut r := BitReader{
			data: data[pos..]
		}
		if r.bits(12)! != 0xfff {
			return error('aac: lost ADTS sync at byte ${pos}')
		}
		r.skip(3)! // ID, layer
		protection_absent := r.bit()!
		profile := int(r.bits(2)!)
		sr_index := int(r.bits(4)!)
		r.skip(1)!
		channels := int(r.bits(3)!)
		r.skip(4)!
		frame_len := int(r.bits(13)!)
		r.skip(11)!
		blocks := int(r.bits(2)!) + 1
		header := if protection_absent { 7 } else { 9 }
		if frame_len < header || pos + frame_len > data.len {
			return error('aac: truncated ADTS frame at byte ${pos}')
		}
		if blocks != 1 {
			return error('aac: ADTS frames with ${blocks} raw data blocks are not supported')
		}
		if sr_index >= sample_rates.len {
			return error('aac: reserved sampling frequency index ${sr_index}')
		}
		if profile + 1 != 2 {
			return error('aac: ADTS profile ${profile} is not AAC-LC')
		}
		out << AdtsFrame{
			config: Config{
				object_type: profile + 1
				sample_rate: sample_rates[sr_index]
				sr_index:    sr_index
				channels:    channels
			}
			data:   data[pos + header..pos + frame_len]
		}
		pos += frame_len
	}
	if out.len == 0 {
		return error('aac: no ADTS frames')
	}
	return out
}

// is_adts reports whether `data` starts like an ADTS stream (possibly
// after an ID3v2 tag).
pub fn is_adts(data []u8) bool {
	mut p := 0
	if data.len >= 10 && data[0] == `I` && data[1] == `D` && data[2] == `3` {
		p = 10 + ((int(data[6] & 0x7f) << 21) | (int(data[7] & 0x7f) << 14) | (int(data[8] & 0x7f) << 7) | int(data[9] & 0x7f))
	}
	return p + 2 <= data.len && data[p] == 0xff && data[p + 1] & 0xf6 == 0xf0
}

// band_offsets returns the long and short scalefactor band offset tables
// for a sampling_frequency_index.
fn band_offsets(sr_index int) ([]u16, []u16) {
	return match sr_index {
		0, 1 { swb_offset_96k_long[..], swb_offset_64k_short[..] }
		2 { swb_offset_64k_long[..], swb_offset_64k_short[..] }
		3, 4 { swb_offset_48k_long[..], swb_offset_48k_short[..] }
		5 { swb_offset_32k_long[..], swb_offset_48k_short[..] }
		6, 7 { swb_offset_24k_long[..], swb_offset_24k_short[..] }
		8, 9, 10 { swb_offset_16k_long[..], swb_offset_16k_short[..] }
		else { swb_offset_8k_long[..], swb_offset_8k_short[..] }
	}
}
