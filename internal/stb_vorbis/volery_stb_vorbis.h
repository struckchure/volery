// volery_stb_vorbis.h: the one call volery.internal.stb_vorbis makes into
// stb_vorbis (vendor/stb, unmodified). Implemented in volery_stb_vorbis.c,
// which tools/deps.vsh compiles with -O2 into vendor/bin/stb/.
#ifndef VOLERY_STB_VORBIS_H
#define VOLERY_STB_VORBIS_H

#include <stddef.h>
#include <stdint.h>

// volery_vorbis_pcm is a fully decoded Ogg Vorbis stream: `frames * channels`
// interleaved f32 samples, nominally in [-1, 1]. On failure `samples` is NULL,
// `error` is stb_vorbis's error code (or -1 for a Volery limit) and `message`
// is a static string.
typedef struct volery_vorbis_pcm {
	float* samples;
	uint64_t frames;
	uint32_t channels;
	uint32_t sample_rate;
	int32_t error;
	const char* message;
} volery_vorbis_pcm;

// volery_vorbis_decode decodes `len` bytes at `data`. It refuses streams of
// more than `max_samples` interleaved samples. Free `samples` with
// volery_vorbis_free. Thread-safe: every call has its own decoder.
volery_vorbis_pcm volery_vorbis_decode(const uint8_t* data, size_t len, uint64_t max_samples);

void volery_vorbis_free(float* samples);

#endif
