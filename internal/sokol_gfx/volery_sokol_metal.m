// One translation unit of volery.internal.sokol_gfx: sokol's implementation
// and the glue that reads its internals, for Metal (macOS, iOS); Objective-C with ARC.
// sokol_gfx.c.v links the object V builds from this file (volery_sokol_glue.h
// declares the functions).
#include "volery_sokol.c"
#include "glue_metal.m"
#include "readback_metal.m"
#include "native_metal.m"
#include "glue_d3d11_stub.c"
