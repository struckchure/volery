// volery_stb_vorbis.c: Ogg Vorbis decoding through stb_vorbis (vendor/stb,
// stb_vorbis.c compiled into this file unmodified, memory API only). Built
// by tools/deps.vsh; see volery_stb_vorbis.h.
#include <limits.h>
#include <stdlib.h>

#include "volery_stb_vorbis.h"

#define STB_VORBIS_NO_STDIO
#define STB_VORBIS_NO_PUSHDATA_API
#include "stb_vorbis.c"

static volery_vorbis_pcm fail(int32_t error, const char* msg) {
	volery_vorbis_pcm r = {NULL, 0, 0, 0, error, msg};
	return r;
}

static const char* error_message(int e) {
	switch (e) {
		case VORBIS_outofmem: return "out of memory";
		case VORBIS_feature_not_supported: return "unsupported Vorbis feature (floor 0)";
		case VORBIS_too_many_channels: return "too many channels";
		case VORBIS_unexpected_eof: return "unexpected end of data";
		case VORBIS_invalid_setup: return "invalid Vorbis setup header";
		case VORBIS_invalid_stream: return "invalid Vorbis stream";
		case VORBIS_missing_capture_pattern: return "not an Ogg stream";
		case VORBIS_invalid_stream_structure_version: return "invalid Ogg stream version";
		case VORBIS_continued_packet_flag_invalid: return "invalid Ogg continued-packet flag";
		case VORBIS_incorrect_stream_serial_number: return "incorrect Ogg stream serial number";
		case VORBIS_invalid_first_page: return "invalid first Ogg page";
		case VORBIS_bad_packet_type: return "bad Vorbis packet type";
		case VORBIS_cant_find_last_page: return "cannot find last Ogg page";
		case VORBIS_ogg_skeleton_not_supported: return "Ogg skeleton streams are not supported";
		case VORBIS_invalid_granule_pos: return "invalid Ogg granule position";
	}
	return "invalid Ogg Vorbis data";
}

volery_vorbis_pcm volery_vorbis_decode(const uint8_t* data, size_t len, uint64_t max_samples) {
	if (data == NULL || len == 0) {
		return fail(-1, "no data");
	}
	if (len > INT_MAX) {
		return fail(-1, "input too large");
	}
	int err = 0;
	stb_vorbis* v = stb_vorbis_open_memory(data, (int)len, &err, NULL);
	if (v == NULL) {
		return fail(err, error_message(err));
	}
	stb_vorbis_info info = stb_vorbis_get_info(v);
	if (info.channels < 1 || info.sample_rate < 1) {
		stb_vorbis_close(v);
		return fail(-1, "invalid channel count or sample rate");
	}
	uint64_t ch = (uint64_t)info.channels;
	// The length from the last page's granule position is only a hint:
	// decode until the decoder stops, growing the buffer as needed.
	uint64_t cap = stb_vorbis_stream_length_in_samples(v);
	if (cap == 0 || cap > max_samples / ch) {
		cap = 4096;
	}
	if (cap > max_samples / ch) {
		cap = max_samples / ch;
	}
	if (cap == 0) {
		stb_vorbis_close(v);
		return fail(-1, "stream exceeds the sample limit");
	}
	float* buf = malloc((size_t)(cap * ch * sizeof(float)));
	if (buf == NULL) {
		stb_vorbis_close(v);
		return fail(VORBIS_outofmem, "out of memory");
	}
	uint64_t frames = 0;
	for (;;) {
		if (frames == cap) {
			if (cap >= max_samples / ch) {
				free(buf);
				stb_vorbis_close(v);
				return fail(-1, "stream exceeds the sample limit");
			}
			uint64_t next = cap * 2;
			if (next > max_samples / ch) {
				next = max_samples / ch;
			}
			float* grown = realloc(buf, (size_t)(next * ch * sizeof(float)));
			if (grown == NULL) {
				free(buf);
				stb_vorbis_close(v);
				return fail(VORBIS_outofmem, "out of memory");
			}
			buf = grown;
			cap = next;
		}
		uint64_t room = (cap - frames) * ch;
		if (room > INT_MAX) {
			room = (INT_MAX / ch) * ch;
		}
		int got = stb_vorbis_get_samples_float_interleaved(v, info.channels, buf + frames * ch, (int)room);
		if (got <= 0) {
			break;
		}
		frames += (uint64_t)got;
	}
	int last = stb_vorbis_get_error(v);
	stb_vorbis_close(v);
	if (frames == 0) {
		free(buf);
		return fail(last ? last : -1, last ? error_message(last) : "no audio frames");
	}
	volery_vorbis_pcm r = {buf, frames, (uint32_t)info.channels, info.sample_rate, 0, NULL};
	return r;
}

void volery_vorbis_free(float* samples) {
	free(samples);
}
