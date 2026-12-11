// Declarations of the glue functions the volery_sokol_<backend> translation
// units define (glue_*, readback_*, native_*, timer_*). The generated C of a
// program includes this header instead of the glue sources, so the glue is
// compiled once, as its own object. A backend defines only its own
// readback function; the stubs of the other backends' glue abort when called.
#ifndef VOLERY_SOKOL_GLUE_H
#define VOLERY_SOKOL_GLUE_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include "volery_sokol.h"

// glue_metal.m, glue_metal_stub.c
const void* volery_mtl_device(void);
void* volery_mtl_surface_create(void* layer);
void volery_mtl_surface_resize(void* handle, int width, int height);
const void* volery_mtl_surface_next_drawable(void* handle);
const void* volery_mtl_surface_depth_texture(void* handle);
void volery_mtl_surface_destroy(void* handle);
void* volery_mtl_pool_push(void);
void volery_mtl_pool_pop(void* pool);
void volery_mtl_shutdown(void);
void volery_mtl_bench_frame_wait(void);
void volery_mtl_bench_track_gpu(void);
uint64_t volery_mtl_bench_gpu(uint64_t* frames);

// glue_d3d11.c, glue_d3d11_stub.c
bool volery_d3d11_device_create(void);
void* volery_d3d11_surface_create(void* hwnd, int width, int height);
bool volery_d3d11_used_warp(void);
const void* volery_d3d11_device(void);
const void* volery_d3d11_device_context(void);
const void* volery_d3d11_surface_render_view(void* s);
const void* volery_d3d11_surface_depth_stencil_view(void* s);
bool volery_d3d11_surface_resize(void* handle, int width, int height);
bool volery_d3d11_surface_present(void* handle, int interval);
void volery_d3d11_surface_destroy(void* handle);
void volery_d3d11_shutdown(void);

// readback_metal.m, readback_gl.c, readback_d3d11.c
bool volery_mtl_read_image(const void* texture, int width, int height, unsigned char* out);
bool volery_gl_read_image(uint32_t texture, uint32_t target, int width, int height, unsigned char* out);
bool volery_d3d11_read_image(const void* texture, int width, int height, unsigned char* out);

// native_metal.m, native_stub.c
int volery_native_features(void);
bool volery_native_submit(void (*f)(void* cmd, void* user), void* user, bool wait);
const void* volery_native_buffer(sg_buffer buf);
const void* volery_native_image(sg_image img);
void volery_native_release(void* obj);
void* volery_native_library(const char* msl, char** err);
void* volery_native_compute_pipeline(void* lib, const char* entry, char** err);
void* volery_native_new_buffer(size_t size, const void* data);
void* volery_native_buffer_contents(void* buf);
void volery_native_dispatch(void* cmd, void* pipeline, void** buffers, int n, int gx, int gy, int gz,
                            int tx, int ty, int tz);
void volery_native_copy_buffer(void* cmd, const void* src, void* dst, size_t size);
void* volery_native_mesh_pipeline(void* object_lib, const char* object_entry, void* mesh_lib,
                                  const char* mesh_entry, void* frag_lib, const char* frag_entry,
                                  int color_format, int depth_format, int samples, int payload_bytes,
                                  int max_mesh_groups, char** err);
bool volery_native_draw_mesh(void* pipeline, const void* bytes, int len, int gx, int gy, int gz,
                             int object_threads, int mesh_threads);
void* volery_native_blas(const float* positions, int vertex_count, const uint32_t* indices, int index_count,
                         char** err);
void* volery_native_tlas(void** blas, const float* transforms, const uint32_t* user_ids, const uint8_t* masks,
                         int count, char** err);
void volery_native_dispatch_tlas(void* cmd, void* pipeline, void** buffers, int n, void* tlas, int tlas_index,
                                 int gx, int gy, int gz, int tx, int ty, int tz);
bool volery_native_dispatch_in_pass(void* pipeline, void** buffers, int nbuf, void** textures, int ntex,
                                    int sampler_index, const void* bytes, int bytes_len, int bytes_index,
                                    void* tlas, int tlas_index, int gx, int gy, int gz, int tx, int ty, int tz);

// native_metal.m, timer_gl.c, timer_d3d11.c, timer_stub.c
void* volery_timer_create(int slots);
void volery_timer_destroy(void* timer);
int volery_timer_spans(void);
uint64_t volery_timer_now(void* timer);
void volery_timer_frame_begin(void* timer, int frame);
void volery_timer_frame_end(void* timer, int frame);
bool volery_timer_mark(void* timer, int slot, const void* after, bool hold);
void volery_timer_flush_held(void);
int volery_timer_read(void* timer, int slot, int frame, uint64_t* ns);

#endif
