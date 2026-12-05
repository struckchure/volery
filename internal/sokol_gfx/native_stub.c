// Native-API escape hatch on backends without one (dummy, GL, GLES3,
// D3D11): no features, and every entry point reports failure, so callers
// check `native_features` and fall back.
#include <stdbool.h>
#include <stddef.h>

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
