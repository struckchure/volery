// GPU timer on backends without timestamp queries (dummy, GLES3: core ES 3.0
// has none): creation fails and render records CPU times only.
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

void* volery_timer_create(int slots) { (void)slots; return NULL; }
void volery_timer_destroy(void* timer) { (void)timer; }
int volery_timer_spans(void) { return 0; }
void volery_timer_frame_begin(void* timer, int frame) { (void)timer; (void)frame; }
void volery_timer_frame_end(void* timer, int frame) { (void)timer; (void)frame; }
bool volery_timer_mark(void* timer, int slot, const void* after, bool hold) { (void)timer; (void)slot; (void)after; (void)hold; return false; }
void volery_timer_flush_held(void) {}
// No clock to read outside queries: Tracy gets no GPU context.
uint64_t volery_timer_now(void* timer) { (void)timer; return 0; }
int volery_timer_read(void* timer, int slot, int frame, uint64_t* ns) {
    (void)timer; (void)slot; (void)frame; (void)ns;
    return -1;
}
