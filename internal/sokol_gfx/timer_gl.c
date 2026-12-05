// GPU timer on desktop GL (T14b): GL_TIMESTAMP queries (GL 3.3, so GL 4.1
// on macOS and 4.3 elsewhere), placed anywhere in the command stream, so
// spans inside passes work too. Included after volery_sokol.c. sokol's
// Windows GL loader declares no query functions, so Windows GL has no timer.
#include <stdlib.h>

// GL submits marks in order with the frame; nothing is held.
void volery_timer_flush_held(void) {}

#if defined(_SOKOL_USE_WIN32_GL_LOADER)
void* volery_timer_create(int slots) { (void)slots; return NULL; }
void volery_timer_destroy(void* timer) { (void)timer; }
int volery_timer_spans(void) { return 0; }
uint64_t volery_timer_now(void* timer) { (void)timer; return 0; }
void volery_timer_frame_begin(void* timer, int frame) { (void)timer; (void)frame; }
void volery_timer_frame_end(void* timer, int frame) { (void)timer; (void)frame; }
bool volery_timer_mark(void* timer, int slot, const void* after, bool hold) { (void)timer; (void)slot; (void)after; (void)hold; return false; }
int volery_timer_read(void* timer, int slot, int frame, uint64_t* ns) {
    (void)timer; (void)slot; (void)frame; (void)ns;
    return -1;
}
#else
typedef struct volery_gl_timer {
    int slots;
    GLuint* queries;
    unsigned char* marked;
} volery_gl_timer;

// volery_timer_create returns NULL when the driver's timestamps have no
// bits: Apple's GL on Apple silicon (layered on Metal) reports 0 and
// returns 0 for every query, which would read as zero-length spans.
void* volery_timer_create(int slots) {
    GLint bits = 0;
    glGetQueryiv(GL_TIMESTAMP, GL_QUERY_COUNTER_BITS, &bits);
    if (bits == 0) { return NULL; }
    volery_gl_timer* t = (volery_gl_timer*)calloc(1, sizeof(volery_gl_timer));
    t->slots = slots;
    t->queries = (GLuint*)calloc((size_t)slots, sizeof(GLuint));
    t->marked = (unsigned char*)calloc((size_t)slots, 1);
    glGenQueries(slots, t->queries);
    return t;
}

void volery_timer_destroy(void* timer) {
    volery_gl_timer* t = (volery_gl_timer*)timer;
    if (t == NULL) { return; }
    glDeleteQueries(t->slots, t->queries);
    free(t->queries);
    free(t->marked);
    free(t);
}

int volery_timer_spans(void) { return 1; }

uint64_t volery_timer_now(void* timer) {
    (void)timer;
    GLint64 v = 0;
    glGetInteger64v(GL_TIMESTAMP, &v);
    return (uint64_t)v;
}
void volery_timer_frame_begin(void* timer, int frame) { (void)timer; (void)frame; }
void volery_timer_frame_end(void* timer, int frame) { (void)timer; (void)frame; }

bool volery_timer_mark(void* timer, int slot, const void* after, bool hold) {
    (void)after; (void)hold;
    volery_gl_timer* t = (volery_gl_timer*)timer;
    if (slot < 0 || slot >= t->slots) { return false; }
    glQueryCounter(t->queries[slot], GL_TIMESTAMP);
    t->marked[slot] = 1;
    return true;
}

int volery_timer_read(void* timer, int slot, int frame, uint64_t* ns) {
    (void)frame;
    volery_gl_timer* t = (volery_gl_timer*)timer;
    if (slot < 0 || slot >= t->slots || !t->marked[slot]) { return -1; }
    GLint available = 0;
    glGetQueryObjectiv(t->queries[slot], GL_QUERY_RESULT_AVAILABLE, &available);
    if (!available) { return 0; }
    GLuint64 v = 0;
    glGetQueryObjectui64v(t->queries[slot], GL_QUERY_RESULT, &v);
    *ns = (uint64_t)v;
    return 1;
}
#endif
