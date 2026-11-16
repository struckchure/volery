// Volery's single entry point to sokol_gfx.h. vlib's `sokol` and `gg`
// modules compile their own, older sokol_gfx into the same C translation
// unit; mixing the two would pair our V declarations with the wrong struct
// layouts, so the build stops here instead.
#ifndef VOLERY_SOKOL_H
#define VOLERY_SOKOL_H

#if defined(SOKOL_GFX_INCLUDED)
#error "volery.internal.sokol_gfx: sokol_gfx.h is already included, probably by vlib's sokol or gg module. Volery cannot be linked together with vlib sokol/gg."
#endif

#include "sokol_log.h"
#include "sokol_gfx.h"

#endif
