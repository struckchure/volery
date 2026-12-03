// volery_dr_wav.c: WAV decoding through dr_wav (vendor/dr_libs, dr_wav.h
// compiled into this file unmodified, memory API only). Built by
// tools/deps.vsh; see volery_dr_wav.h.
#include <stdlib.h>

#include "volery_dr_wav.h"

#define DR_WAV_NO_STDIO
#define DR_WAV_IMPLEMENTATION
#include "dr_wav.h"

static volery_wav_pcm fail(int32_t error, const char* msg) {
	volery_wav_pcm r = {NULL, 0, 0, 0, error, msg};
	return r;
}

volery_wav_pcm volery_wav_decode(const uint8_t* data, size_t len, uint64_t max_samples) {
	if (data == NULL || len == 0) {
		return fail(-1, "no data");
	}
	drwav wav;
	if (!drwav_init_memory(&wav, data, len, NULL)) {
		return fail(DRWAV_INVALID_FILE, "not a supported WAV stream");
	}
	uint64_t ch = wav.channels;
	if (ch < 1 || wav.sampleRate < 1) {
		drwav_uninit(&wav);
		return fail(-1, "invalid channel count or sample rate");
	}
	uint64_t frames = wav.totalPCMFrameCount;
	if (frames == 0) {
		drwav_uninit(&wav);
		return fail(-1, "no audio frames");
	}
	if (frames > max_samples / ch) {
		drwav_uninit(&wav);
		return fail(-1, "stream exceeds the sample limit");
	}
	float* buf = malloc((size_t)(frames * ch * sizeof(float)));
	if (buf == NULL) {
		drwav_uninit(&wav);
		return fail(DRWAV_OUT_OF_MEMORY, "out of memory");
	}
	// A data chunk cut short reads fewer frames than its header claims.
	uint64_t got = drwav_read_pcm_frames_f32(&wav, frames, buf);
	uint32_t rate = wav.sampleRate;
	drwav_uninit(&wav);
	if (got == 0) {
		free(buf);
		return fail(-1, "no audio frames");
	}
	volery_wav_pcm r = {buf, got, (uint32_t)ch, rate, 0, NULL};
	return r;
}

void volery_wav_free(float* samples) {
	free(samples);
}
