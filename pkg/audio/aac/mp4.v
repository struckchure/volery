module aac

import encoding.binary

// MP4 / M4A (ISO base media file format) demuxing: the first track whose
// sample entry is `mp4a` with an MPEG-4 audio decoder config. Fragmented
// files (`moof`) are not supported.

struct Mp4Sample {
	offset int
	size   int
}

struct Mp4Track {
mut:
	config          Config
	samples         []Mp4Sample
	media_timescale u32
	movie_timescale u32
	edit_media_time i64 = -1 // first edit's media start (priming), -1 without an edit list
	edit_duration   u64
	// Apple's gapless info (`iTunSMPB` in moov/udta/meta/ilst), used when
	// there is no edit list: priming frames and valid length; -1 without.
	smpb_priming i64 = -1
	smpb_length  i64 = -1
}

struct Mp4Box {
	typ   string
	start int // payload start
	end   int
}

// is_mp4 reports whether `data` starts like an ISO BMFF file.
pub fn is_mp4(data []u8) bool {
	return data.len >= 12 && data[4..8].bytestr() in ['ftyp', 'moov', 'mdat', 'free', 'wide']
}

fn mp4_boxes(data []u8, start int, end int) ![]Mp4Box {
	mut out := []Mp4Box{}
	mut p := start
	for p + 8 <= end {
		mut size := u64(binary.big_endian_u32_at(data, p))
		typ := data[p + 4..p + 8].bytestr()
		mut header := 8
		if size == 1 {
			if p + 16 > end {
				return error('aac: truncated MP4 box')
			}
			size = binary.big_endian_u64_at(data, p + 8)
			header = 16
		} else if size == 0 {
			size = u64(end - p)
		}
		if size < u64(header) || u64(p) + size > u64(end) {
			return error('aac: MP4 box `${typ}` overruns its parent')
		}
		out << Mp4Box{typ, p + header, p + int(size)}
		p += int(size)
	}
	return out
}

fn find_box(boxes []Mp4Box, typ string) ?Mp4Box {
	for b in boxes {
		if b.typ == typ {
			return b
		}
	}
	return none
}

fn parse_mp4(data []u8) !Mp4Track {
	top := mp4_boxes(data, 0, data.len)!
	moov := find_box(top, 'moov') or { return error('aac: MP4 file has no moov box') }
	moov_boxes := mp4_boxes(data, moov.start, moov.end)!
	mut movie_timescale := u32(0)
	if mvhd := find_box(moov_boxes, 'mvhd') {
		movie_timescale = timescale_of(data, mvhd)!
	}
	for b in moov_boxes {
		if b.typ != 'trak' {
			continue
		}
		mut t := parse_trak(data, b) or { continue }
		t.movie_timescale = movie_timescale
		if udta := find_box(moov_boxes, 'udta') {
			t.smpb_priming, t.smpb_length = itunes_smpb(data, udta)
		}
		return t
	}
	return error('aac: no AAC audio track in the MP4 file')
}

fn need(_ []u8, b Mp4Box, n int) ! {
	if b.end - b.start < n {
		return error('aac: MP4 box `${b.typ}` is too short')
	}
}

// timescale_of reads the timescale of an `mvhd` or `mdhd` full box.
fn timescale_of(data []u8, b Mp4Box) !u32 {
	need(data, b, 24)!
	version := data[b.start]
	off := if version == 1 { b.start + 4 + 16 } else { b.start + 4 + 8 }
	need(data, b, off - b.start + 4)!
	return binary.big_endian_u32_at(data, off)
}

fn parse_trak(data []u8, trak Mp4Box) !Mp4Track {
	boxes := mp4_boxes(data, trak.start, trak.end)!
	mdia := find_box(boxes, 'mdia') or { return error('no mdia') }
	mdia_boxes := mp4_boxes(data, mdia.start, mdia.end)!
	hdlr := find_box(mdia_boxes, 'hdlr') or { return error('no hdlr') }
	need(data, hdlr, 12)!
	if data[hdlr.start + 8..hdlr.start + 12].bytestr() != 'soun' {
		return error('not audio')
	}
	mut t := Mp4Track{}
	if mdhd := find_box(mdia_boxes, 'mdhd') {
		t.media_timescale = timescale_of(data, mdhd)!
	}
	minf := find_box(mdia_boxes, 'minf') or { return error('no minf') }
	stbl := find_box(mp4_boxes(data, minf.start, minf.end)!, 'stbl') or {
		return error('no stbl')
	}
	stbl_boxes := mp4_boxes(data, stbl.start, stbl.end)!
	stsd := find_box(stbl_boxes, 'stsd') or { return error('no stsd') }
	t.config = parse_stsd(data, stsd)!
	t.samples = sample_table(data, stbl_boxes)!
	if edts := find_box(boxes, 'edts') {
		if elst := find_box(mp4_boxes(data, edts.start, edts.end)!, 'elst') {
			need(data, elst, 8)!
			version := data[elst.start]
			count := binary.big_endian_u32_at(data, elst.start + 4)
			p := elst.start + 8
			// The first edit with a media time (an empty edit has -1).
			for i in 0 .. int(count) {
				e := p + i * (if version == 1 { 20 } else { 12 })
				if e + (if version == 1 { 20 } else { 12 }) > elst.end {
					break
				}
				dur, mt := if version == 1 {
					binary.big_endian_u64_at(data, e), i64(binary.big_endian_u64_at(data, e + 8))
				} else {
					u64(binary.big_endian_u32_at(data, e)), i64(i32(binary.big_endian_u32_at(data,
						e + 4)))
				}
				if mt >= 0 {
					t.edit_media_time = mt
					t.edit_duration = dur
					break
				}
			}
		}
	}
	return t
}

// parse_stsd reads the `mp4a` sample entry's AudioSpecificConfig.
fn parse_stsd(data []u8, stsd Mp4Box) !Config {
	need(data, stsd, 8)!
	entries := mp4_boxes(data, stsd.start + 8, stsd.end)!
	for e in entries {
		if e.typ != 'mp4a' {
			continue
		}
		if e.end - e.start < 28 {
			return error('aac: short mp4a entry')
		}
		// SampleEntry (8) + AudioSampleEntry (20); QuickTime sound
		// descriptions version 1 and 2 add 16 and 36 bytes.
		version := binary.big_endian_u16_at(data, e.start + 8)
		extra := match version {
			1 { 16 }
			2 { 36 }
			else { 0 }
		}
		children := mp4_boxes(data, e.start + 28 + extra, e.end)!
		esds := find_box(children, 'esds') or { return error('aac: mp4a entry without esds') }
		return parse_esds(data[esds.start..esds.end])!
	}
	return error('aac: track has no mp4a sample entry')
}

// parse_esds walks the ES_Descriptor down to the DecoderSpecificInfo.
fn parse_esds(b []u8) !Config {
	mut p := 4 // full box version and flags
	for p < b.len {
		tag := b[p]
		p++
		mut len := 0
		for _ in 0 .. 4 {
			if p >= b.len {
				return error('aac: truncated esds')
			}
			c := b[p]
			p++
			len = (len << 7) | int(c & 0x7f)
			if c & 0x80 == 0 {
				break
			}
		}
		match tag {
			0x03 { // ES_Descriptor: ES_ID, flags, optional fields, then children
				if p + 3 > b.len {
					return error('aac: truncated ES descriptor')
				}
				flags := b[p + 2]
				p += 3
				if flags & 0x80 != 0 {
					p += 2
				}
				if flags & 0x40 != 0 && p < b.len {
					p += 1 + int(b[p])
				}
				if flags & 0x20 != 0 {
					p += 2
				}
			}
			0x04 { // DecoderConfigDescriptor: 13 bytes, then DecoderSpecificInfo
				if p >= b.len || b[p] != 0x40 {
					return error('aac: the MP4 track is not MPEG-4 audio')
				}
				p += 13
			}
			0x05 {
				if p + len > b.len {
					return error('aac: truncated decoder specific info')
				}
				return parse_asc(b[p..p + len])!
			}
			else {
				p += len
			}
		}
	}
	return error('aac: esds has no decoder specific info')
}

// sample_table lists every sample's position from stsz, stsc and stco/co64.
fn sample_table(data []u8, stbl []Mp4Box) ![]Mp4Sample {
	stsz := find_box(stbl, 'stsz') or { return error('aac: no stsz') }
	stsc := find_box(stbl, 'stsc') or { return error('aac: no stsc') }
	need(data, stsz, 12)!
	need(data, stsc, 8)!
	fixed := binary.big_endian_u32_at(data, stsz.start + 4)
	count := int(binary.big_endian_u32_at(data, stsz.start + 8))
	if fixed == 0 {
		need(data, stsz, 12 + count * 4)!
	}
	mut chunks := []u64{}
	if stco := find_box(stbl, 'stco') {
		need(data, stco, 8)!
		n := int(binary.big_endian_u32_at(data, stco.start + 4))
		need(data, stco, 8 + n * 4)!
		for i in 0 .. n {
			chunks << u64(binary.big_endian_u32_at(data, stco.start + 8 + i * 4))
		}
	} else if co64 := find_box(stbl, 'co64') {
		need(data, co64, 8)!
		n := int(binary.big_endian_u32_at(data, co64.start + 4))
		need(data, co64, 8 + n * 8)!
		for i in 0 .. n {
			chunks << binary.big_endian_u64_at(data, co64.start + 8 + i * 8)
		}
	} else {
		return error('aac: no chunk offsets')
	}
	entries := int(binary.big_endian_u32_at(data, stsc.start + 4))
	need(data, stsc, 8 + entries * 12)!
	mut out := []Mp4Sample{cap: count}
	mut sample := 0
	for e in 0 .. entries {
		first := int(binary.big_endian_u32_at(data, stsc.start + 8 + e * 12)) - 1
		per := int(binary.big_endian_u32_at(data, stsc.start + 12 + e * 12))
		last := if e + 1 < entries {
			int(binary.big_endian_u32_at(data, stsc.start + 8 + (e + 1) * 12)) - 1
		} else {
			chunks.len
		}
		for c in first .. imin(last, chunks.len) {
			mut off := chunks[c]
			for _ in 0 .. per {
				if sample >= count {
					break
				}
				size := if fixed != 0 {
					int(fixed)
				} else {
					int(binary.big_endian_u32_at(data, stsz.start + 12 + sample * 4))
				}
				if off + u64(size) > u64(data.len) {
					return error('aac: sample ${sample} lies outside the file')
				}
				out << Mp4Sample{int(off), size}
				off += u64(size)
				sample++
			}
		}
	}
	return out
}

// itunes_smpb reads Apple's `iTunSMPB` gapless tag: " 00000000 PPPPPPPP
// RRRRRRRR LLLLLLLLLLLLLLLL ...", hex priming, padding and valid length in
// frames. Returns -1, -1 when it is missing or malformed.
fn itunes_smpb(data []u8, udta Mp4Box) (i64, i64) {
	meta := find_box(mp4_boxes(data, udta.start, udta.end) or { return -1, -1 }, 'meta') or {
		return -1, -1
	}
	if meta.end - meta.start < 4 {
		return -1, -1
	}
	ilst := find_box(mp4_boxes(data, meta.start + 4, meta.end) or { return -1, -1 }, 'ilst') or {
		return -1, -1
	}
	for item in mp4_boxes(data, ilst.start, ilst.end) or { return -1, -1 } {
		if item.typ != '----' {
			continue
		}
		parts := mp4_boxes(data, item.start, item.end) or { continue }
		name := find_box(parts, 'name') or { continue }
		if name.end - name.start < 4 || data[name.start + 4..name.end].bytestr() != 'iTunSMPB' {
			continue
		}
		value := find_box(parts, 'data') or { continue }
		if value.end - value.start < 8 {
			continue
		}
		fields := data[value.start + 8..value.end].bytestr().fields()
		if fields.len < 4 {
			continue
		}
		priming := i64(('0x' + fields[1]).parse_int(0, 64) or { continue })
		length := i64(('0x' + fields[3]).parse_int(0, 64) or { continue })
		return priming, length
	}
	return -1, -1
}
