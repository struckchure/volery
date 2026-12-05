// Native-API escape hatch on backends without one (dummy, GL, GLES3,
// D3D11): no features, and every entry point reports failure, so callers
// check `native_features` and fall back.
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

int volery_native_features(void) { return 0; }

bool volery_native_submit(void (*f)(void*, void*), void* user, bool wait) {
    (void)f; (void)user; (void)wait;
    return false;
}

const void* volery_native_buffer(sg_buffer buf) { (void)buf; return NULL; }
const void* volery_native_image(sg_image img) { (void)img; return NULL; }
void volery_native_release(void* obj) { (void)obj; }

void* volery_native_library(const char* msl, char** err) {
    (void)msl;
    *err = NULL;
    return NULL;
}

void* volery_native_compute_pipeline(void* lib, const char* entry, char** err) {
    (void)lib; (void)entry;
    *err = NULL;
    return NULL;
}

void* volery_native_new_buffer(size_t size, const void* data) { (void)size; (void)data; return NULL; }
void* volery_native_buffer_contents(void* buf) { (void)buf; return NULL; }

void volery_native_dispatch(void* cmd, void* pipeline, void** buffers, int n, int gx, int gy, int gz,
                            int tx, int ty, int tz) {
    (void)cmd; (void)pipeline; (void)buffers; (void)n; (void)gx; (void)gy; (void)gz;
    (void)tx; (void)ty; (void)tz;
}

void volery_native_copy_buffer(void* cmd, const void* src, void* dst, size_t size) {
    (void)cmd; (void)src; (void)dst; (void)size;
}

void* volery_native_mesh_pipeline(void* object_lib, const char* object_entry, void* mesh_lib,
                                  const char* mesh_entry, void* frag_lib, const char* frag_entry,
                                  int color_format, int depth_format, int samples, int payload_bytes,
                                  int max_mesh_groups, char** err) {
    (void)object_lib; (void)object_entry; (void)mesh_lib; (void)mesh_entry; (void)frag_lib;
    (void)frag_entry; (void)color_format; (void)depth_format; (void)samples; (void)payload_bytes;
    (void)max_mesh_groups;
    *err = NULL;
    return NULL;
}

bool volery_native_draw_mesh(void* pipeline, const void* bytes, int len, int gx, int gy, int gz,
                             int object_threads, int mesh_threads) {
    (void)pipeline; (void)bytes; (void)len; (void)gx; (void)gy; (void)gz; (void)object_threads;
    (void)mesh_threads;
    return false;
}

void* volery_native_blas(const float* positions, int vertex_count, const uint32_t* indices, int index_count,
                         char** err) {
    (void)positions; (void)vertex_count; (void)indices; (void)index_count;
    *err = NULL;
    return NULL;
}

void* volery_native_tlas(void** blas, const float* transforms, const uint32_t* user_ids, const uint8_t* masks,
                         int count, char** err) {
    (void)blas; (void)transforms; (void)user_ids; (void)masks; (void)count;
    *err = NULL;
    return NULL;
}

void volery_native_dispatch_tlas(void* cmd, void* pipeline, void** buffers, int n, void* tlas, int tlas_index,
                                 int gx, int gy, int gz, int tx, int ty, int tz) {
    (void)cmd; (void)pipeline; (void)buffers; (void)n; (void)tlas; (void)tlas_index;
    (void)gx; (void)gy; (void)gz; (void)tx; (void)ty; (void)tz;
}

bool volery_native_dispatch_in_pass(void* pipeline, void** buffers, int nbuf, void** textures, int ntex,
                                    int sampler_index, const void* bytes, int bytes_len, int bytes_index,
                                    void* tlas, int tlas_index, int gx, int gy, int gz, int tx, int ty, int tz) {
    (void)pipeline; (void)buffers; (void)nbuf; (void)textures; (void)ntex; (void)sampler_index;
    (void)bytes; (void)bytes_len; (void)bytes_index; (void)tlas; (void)tlas_index;
    (void)gx; (void)gy; (void)gz; (void)tx; (void)ty; (void)tz;
    return false;
}
