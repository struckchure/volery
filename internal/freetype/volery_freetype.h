/* volery_freetype.h: the part of FreeType Volery's text stack uses, flattened
 * into plain structs so the V binding (freetype.c.v) needs no FreeType
 * struct layouts. Built into libfreetype.a by tools/deps.vsh. */
#ifndef VOLERY_FREETYPE_H
#define VOLERY_FREETYPE_H

#include <stdint.h>

typedef struct volery_ft_face_info {
	int32_t num_faces;
	int32_t num_glyphs;
	int32_t units_per_em;
	int32_t ascender;  /* font units */
	int32_t descender; /* font units, negative below the baseline */
	int32_t height;    /* font units, line spacing */
	int32_t underline_position;
	int32_t underline_thickness;
	int32_t strikeout_position; /* OS/2; 0 when absent */
	int32_t strikeout_size;     /* OS/2; 0 when absent */
	int32_t weight;             /* OS/2 usWeightClass; 400 when absent */
	int32_t width;              /* OS/2 usWidthClass (1..9); 5 when absent */
	int32_t italic;
	int32_t scalable;
	int32_t color; /* has colour glyphs (COLR/CBDT/sbix) */
	int32_t num_axes;
	const char* family; /* valid while the face lives */
	const char* style;
} volery_ft_face_info;

typedef struct volery_ft_axis {
	uint32_t tag;
	float minimum;
	float def;
	float maximum;
} volery_ft_axis;

typedef struct volery_ft_glyph {
	int32_t width;  /* pixels */
	int32_t rows;
	int32_t pitch;  /* bytes per row; negative means bottom-up */
	int32_t left;   /* bearing from the pen, pixels */
	int32_t top;    /* bearing above the baseline, pixels */
	int32_t bgra;   /* 1: buffer is premultiplied BGRA (colour), 0: 8-bit coverage */
	const uint8_t* buffer; /* valid until the next call on the face */
	float advance_x; /* pixels */
} volery_ft_glyph;

/* Returns a library handle, or NULL. One library per thread: FreeType
 * libraries and their faces are not thread-safe. */
void* volery_ft_library_new(void);
void volery_ft_library_free(void* lib);

/* Opens face `index` of `data`, which must outlive the face (FreeType reads
 * it in place). Returns NULL and sets *error (a FreeType error code). */
void* volery_ft_face_new(void* lib, const uint8_t* data, int64_t len, int32_t index, int32_t* error);
void volery_ft_face_free(void* face);
void volery_ft_face_info_get(void* face, volery_ft_face_info* out);
uint32_t volery_ft_glyph_index(void* face, uint32_t codepoint);

/* Variable fonts: fills up to `cap` axes, returns the number of axes. */
int32_t volery_ft_axes(void* face, volery_ft_axis* out, int32_t cap);
/* Sets design coordinates, one per axis in axis order (n == 0 resets). */
int32_t volery_ft_set_variations(void* face, const float* coords, int32_t n);

/* Rasterises `glyph` at `size_px` pixels per em, anti-aliased, unhinted
 * (hinting 0) or with light hinting (1). Returns a FreeType error code. */
int32_t volery_ft_render(void* face, uint32_t glyph, float size_px, int32_t hinting, volery_ft_glyph* out);

#endif
