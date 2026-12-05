// Volery's build of tinyexr (vendor/tinyexr): the implementation with
// stb's zlib (vendor/stb) instead of the bundled miniz, no OpenMP and no
// threads. Compiled by `v run tools/deps.vsh --exr` into
// vendor/bin/tinyexr/<first 8 of commit>/libtinyexr.a.
#define STB_IMAGE_IMPLEMENTATION
#define STBI_ONLY_PNG
#define STBI_NO_STDIO
#include "stb_image.h"
#define STB_IMAGE_WRITE_IMPLEMENTATION
#define STBI_WRITE_NO_STDIO
#include "stb_image_write.h"

#define TINYEXR_USE_MINIZ 0
#define TINYEXR_USE_STB_ZLIB 1
#define TINYEXR_USE_OPENMP 0
#define TINYEXR_USE_THREAD 0
#define TINYEXR_IMPLEMENTATION
#include "tinyexr.h"
