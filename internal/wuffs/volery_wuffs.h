// volery_wuffs.h: the one call volery.internal.wuffs makes into Wuffs
// (vendor/wuffs). Implemented in volery_wuffs.c, which tools/deps.vsh
// compiles with -O2 into vendor/bin/wuffs/.
#ifndef VOLERY_WUFFS_H
#define VOLERY_WUFFS_H

#include <stddef.h>
#include <stdint.h>

// Formats, as volery.internal.wuffs.Format.
#define VOLERY_WUFFS_PNG 1
#define VOLERY_WUFFS_JPEG 2
#define VOLERY_WUFFS_BMP 3
#define VOLERY_WUFFS_TGA 4
#define VOLERY_WUFFS_QOI 5

// volery_wuffs_image is a decoded image: `width * height` RGBA8 pixels,
// not premultiplied, rows top to bottom. On failure `rgba` is NULL and
// `error` is a static message.
typedef struct volery_wuffs_image {
	uint32_t width;
	uint32_t height;
	uint8_t* rgba;
	const char* error;
} volery_wuffs_image;

// volery_wuffs_decode decodes the first frame of `len` bytes at `data`.
// Free `rgba` with volery_wuffs_free.
volery_wuffs_image volery_wuffs_decode(int format, const uint8_t* data, size_t len);

void volery_wuffs_free(uint8_t* rgba);

#endif
