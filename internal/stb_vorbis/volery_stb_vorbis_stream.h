// volery_stb_vorbis_stream.h: the part of stb_vorbis's public API (vendor/stb,
// unmodified) that streaming playback calls, declared as in stb_vorbis.c's
// header section. The functions are in the same object as
// volery_stb_vorbis.c (stb_vorbis.c is compiled whole there).
#ifndef VOLERY_STB_VORBIS_STREAM_H
#define VOLERY_STB_VORBIS_STREAM_H

typedef struct stb_vorbis stb_vorbis;

typedef struct {
	unsigned int sample_rate;
	int channels;
	unsigned int setup_memory_required;
	unsigned int setup_temp_memory_required;
	unsigned int temp_memory_required;
	int max_frame_size;
} volery_stb_vorbis_info;

typedef struct {
	char *alloc_buffer;
	int alloc_buffer_length_in_bytes;
} volery_stb_vorbis_alloc;

// Declared with Volery's names for the two structs: their layout is
// stb_vorbis_info's and stb_vorbis_alloc's.
extern volery_stb_vorbis_info stb_vorbis_get_info(stb_vorbis *f);
extern stb_vorbis *stb_vorbis_open_memory(const unsigned char *data, int len, int *error,
	const volery_stb_vorbis_alloc *alloc_buffer);
extern unsigned int stb_vorbis_stream_length_in_samples(stb_vorbis *f);
extern int stb_vorbis_seek(stb_vorbis *f, unsigned int sample_number);
extern int stb_vorbis_seek_start(stb_vorbis *f);
extern int stb_vorbis_get_samples_float_interleaved(stb_vorbis *f, int channels, float *buffer,
	int num_floats);
extern void stb_vorbis_close(stb_vorbis *f);

#endif
