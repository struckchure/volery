// volery_dr_wav.h: the one call volery.internal.dr_wav makes into dr_wav
// (vendor/dr_libs, unmodified). Implemented in volery_dr_wav.c, which
// tools/deps.vsh compiles with -O2 into vendor/bin/dr_libs/.
#ifndef VOLERY_DR_WAV_H
#define VOLERY_DR_WAV_H

#include <stddef.h>
#include <stdint.h>

// volery_wav_pcm is a fully decoded WAV stream: `frames * channels`
// interleaved f32 samples, nominally in [-1, 1]. On failure `samples` is
// NULL, `error` is dr_wav's result code (or -1 for a Volery limit) and
// `message` is a static string.
typedef struct volery_wav_pcm {
	float* samples;
	uint64_t frames;
	uint32_t channels;
	uint32_t sample_rate;
	int32_t error;
	const char* message;
} volery_wav_pcm;

// volery_wav_decode decodes `len` bytes at `data` (RIFF, RIFX, RF64 or
// Wave64; PCM, IEEE float, A-law, µ-law, ADPCM). It refuses streams of
// more than `max_samples` interleaved samples. Free `samples` with
// volery_wav_free. Thread-safe: every call has its own decoder.
volery_wav_pcm volery_wav_decode(const uint8_t* data, size_t len, uint64_t max_samples);

void volery_wav_free(float* samples);

#endif
