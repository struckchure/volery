// volery_wuffs.c: image decoding through Wuffs' C API (vendor/wuffs,
// release/c/wuffs-v0.4.c, compiled into this file with only the decoders
// Volery uses). Built by tools/deps.vsh; see volery_wuffs.h.
#include <stdlib.h>

#include "volery_wuffs.h"

#define WUFFS_IMPLEMENTATION
#define WUFFS_CONFIG__STATIC_FUNCTIONS
#define WUFFS_CONFIG__MODULES
#define WUFFS_CONFIG__MODULE__BASE
#define WUFFS_CONFIG__MODULE__ADLER32
#define WUFFS_CONFIG__MODULE__CRC32
#define WUFFS_CONFIG__MODULE__DEFLATE
#define WUFFS_CONFIG__MODULE__ZLIB
#define WUFFS_CONFIG__MODULE__PNG
#define WUFFS_CONFIG__MODULE__JPEG
#define WUFFS_CONFIG__MODULE__BMP
#define WUFFS_CONFIG__MODULE__TARGA
#define WUFFS_CONFIG__MODULE__QOI
#include "release/c/wuffs-v0.4.c"

// Images above this many bytes of RGBA8 are refused (16384 x 16384).
#define VOLERY_WUFFS_MAX_BYTES ((uint64_t)16384 * 16384 * 4)

static volery_wuffs_image fail(const char* msg) {
	volery_wuffs_image r = {0, 0, NULL, msg};
	return r;
}

static wuffs_base__image_decoder* alloc_decoder(int format) {
	switch (format) {
		case VOLERY_WUFFS_PNG:
			return wuffs_png__decoder__alloc_as__wuffs_base__image_decoder();
		case VOLERY_WUFFS_JPEG:
			return wuffs_jpeg__decoder__alloc_as__wuffs_base__image_decoder();
		case VOLERY_WUFFS_BMP:
			return wuffs_bmp__decoder__alloc_as__wuffs_base__image_decoder();
		case VOLERY_WUFFS_TGA:
			return wuffs_targa__decoder__alloc_as__wuffs_base__image_decoder();
		case VOLERY_WUFFS_QOI:
			return wuffs_qoi__decoder__alloc_as__wuffs_base__image_decoder();
	}
	return NULL;
}

volery_wuffs_image volery_wuffs_decode(int format, const uint8_t* data, size_t len) {
	wuffs_base__image_decoder* dec = alloc_decoder(format);
	if (!dec) {
		return fail(format < VOLERY_WUFFS_PNG || format > VOLERY_WUFFS_QOI ? "unknown format" : "out of memory");
	}
	// Wuffs reads but never writes the source; the cast only fits its API.
	wuffs_base__io_buffer src = wuffs_base__ptr_u8__reader((uint8_t*)data, len, true);
	wuffs_base__image_config ic;
	wuffs_base__status st = wuffs_base__image_decoder__decode_image_config(dec, &ic, &src);
	if (!wuffs_base__status__is_ok(&st)) {
		free(dec);
		return fail(wuffs_base__status__message(&st));
	}
	uint32_t w = wuffs_base__pixel_config__width(&ic.pixcfg);
	uint32_t h = wuffs_base__pixel_config__height(&ic.pixcfg);
	uint64_t n = (uint64_t)w * h * 4;
	if (n == 0 || n > VOLERY_WUFFS_MAX_BYTES) {
		free(dec);
		return fail(n == 0 ? "empty image" : "image too large");
	}
	wuffs_base__pixel_config__set(&ic.pixcfg, WUFFS_BASE__PIXEL_FORMAT__RGBA_NONPREMUL,
		WUFFS_BASE__PIXEL_SUBSAMPLING__NONE, w, h);
	uint64_t wb_len = wuffs_base__image_decoder__workbuf_len(dec).max_incl;
	uint8_t* pixels = malloc((size_t)n);
	uint8_t* wb = wb_len ? malloc((size_t)wb_len) : NULL;
	if (!pixels || (wb_len && !wb)) {
		free(pixels);
		free(wb);
		free(dec);
		return fail("out of memory");
	}
	wuffs_base__pixel_buffer pb;
	st = wuffs_base__pixel_buffer__set_from_slice(&pb, &ic.pixcfg, wuffs_base__make_slice_u8(pixels, (size_t)n));
	if (wuffs_base__status__is_ok(&st)) {
		st = wuffs_base__image_decoder__decode_frame(dec, &pb, &src, WUFFS_BASE__PIXEL_BLEND__SRC,
			wuffs_base__make_slice_u8(wb, (size_t)wb_len), NULL);
	}
	free(wb);
	free(dec);
	if (!wuffs_base__status__is_ok(&st)) {
		free(pixels);
		return fail(wuffs_base__status__message(&st));
	}
	volery_wuffs_image r = {w, h, pixels, NULL};
	return r;
}

void volery_wuffs_free(uint8_t* rgba) {
	free(rgba);
}
