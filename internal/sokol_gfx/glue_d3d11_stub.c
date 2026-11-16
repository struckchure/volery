// Stand-ins for glue_d3d11.c in builds without the D3D11 backend, so code
// that handles every surface kind still links. Reaching one is a bug.
#include <stdio.h>
#include <stdlib.h>
#include <stdbool.h>

static void volery_d3d11_unavailable(const char* fn) {
    fprintf(stderr, "volery.internal.sokol_gfx: %s called, but this build has no D3D11 backend\n", fn);
    abort();
}

bool volery_d3d11_setup(void* hwnd, int w, int h) { (void)hwnd; (void)w; (void)h; volery_d3d11_unavailable("d3d11_setup"); return false; }
bool volery_d3d11_used_warp(void) { volery_d3d11_unavailable("d3d11_used_warp"); return false; }
const void* volery_d3d11_device(void) { volery_d3d11_unavailable("d3d11_device"); return 0; }
const void* volery_d3d11_device_context(void) { volery_d3d11_unavailable("d3d11_device_context"); return 0; }
const void* volery_d3d11_render_view(void) { volery_d3d11_unavailable("d3d11_render_view"); return 0; }
const void* volery_d3d11_depth_stencil_view(void) { volery_d3d11_unavailable("d3d11_depth_stencil_view"); return 0; }
bool volery_d3d11_resize(int w, int h) { (void)w; (void)h; volery_d3d11_unavailable("d3d11_resize"); return false; }
bool volery_d3d11_present(void) { volery_d3d11_unavailable("d3d11_present"); return false; }
void volery_d3d11_shutdown(void) { volery_d3d11_unavailable("d3d11_shutdown"); }
