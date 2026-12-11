// Stand-ins for glue_metal.m in builds without the Metal backend, so code
// that handles every surface kind still links. Reaching one is a bug: the
// window side only hands out Metal surfaces in Metal builds.
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

static void volery_mtl_unavailable(const char* fn) {
    fprintf(stderr, "volery.internal.sokol_gfx: %s called, but this build has no Metal backend\n", fn);
    abort();
}

const void* volery_mtl_device(void) { volery_mtl_unavailable("metal_device"); return 0; }
void* volery_mtl_surface_create(void* layer) { (void)layer; volery_mtl_unavailable("metal_surface_create"); return 0; }
void volery_mtl_surface_resize(void* s, int w, int h) { (void)s; (void)w; (void)h; volery_mtl_unavailable("metal_surface_resize"); }
const void* volery_mtl_surface_next_drawable(void* s) { (void)s; volery_mtl_unavailable("metal_surface_next_drawable"); return 0; }
const void* volery_mtl_surface_depth_texture(void* s) { (void)s; volery_mtl_unavailable("metal_surface_depth_texture"); return 0; }
void volery_mtl_surface_destroy(void* s) { (void)s; volery_mtl_unavailable("metal_surface_destroy"); }
void* volery_mtl_pool_push(void) { volery_mtl_unavailable("metal_pool_push"); return 0; }
void volery_mtl_pool_pop(void* p) { (void)p; volery_mtl_unavailable("metal_pool_pop"); }
void volery_mtl_shutdown(void) { volery_mtl_unavailable("metal_shutdown"); }
void volery_mtl_bench_frame_wait(void) { volery_mtl_unavailable("metal_bench_frame_wait"); }
void volery_mtl_bench_track_gpu(void) { volery_mtl_unavailable("metal_bench_track_gpu"); }
uint64_t volery_mtl_bench_gpu(uint64_t* frames) { (void)frames; volery_mtl_unavailable("metal_bench_gpu"); return 0; }
