// The one translation unit that compiles sokol's implementation. The
// backend macro (SOKOL_DUMMY_BACKEND, SOKOL_METAL, ...) comes from #flag in
// sokol_gfx.c.v. The vendored headers are used unmodified (D3, D14).
#define SOKOL_IMPL
#include "sokol_log.h"
#include "sokol_gfx.h"
