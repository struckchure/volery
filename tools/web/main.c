// The web entry point of an app built by tools/platform.vsh: emscripten
// calls `main`, which sets the app up and calls the V program's `main`
// (renamed `volery_app_main` in its C output). That never returns: the SDL
// runner hands its turns to the browser (`emscripten_set_main_loop_arg`
// in pkg/sdl/runner.v) and unwinds out of `main`.
//
// The page preloads assets/ and shaders/ into emscripten's in-memory file
// system under `/` (`--preload-file`), so `/` is the working directory and
// VOLERY_ASSET_ROOT; compiled shader variants are cached in /tmp/cache
// (XDG_CACHE_HOME), in memory for the page's lifetime.
//
// The collector: wasm locals are invisible to Boehm's conservative scan, so
// a collection in the middle of a frame could free objects only a local
// holds. It is started here and disabled before any V code runs; the
// runner collects at the start of each main-loop callback, between frames
// (pkg/sdl/runner.v, `web_frame`). Static data is registered as a root
// here: the emscripten port of Boehm does not scan it. The settings V's
// own start-up would choose (vlib/builtin, `v3_gcboehm_runtime_init`) are
// applied first: it leaves an already initialised collector alone.
#include <errno.h>
#include <semaphore.h>
#include <stdlib.h>
#include <time.h>
#include <unistd.h>

#ifdef VOLERY_WEB_GC
#include <gc.h>
#endif

extern int volery_app_main(int argc, char** argv);

#ifdef VOLERY_WEB_GC
// Symbols wasm-ld defines: the start of static data and the end of bss.
extern char __global_base;
extern char __data_end;
#endif

// Emscripten without pthreads has no sem_timedwait (V's sync module uses
// it). Single-threaded, nothing else can post while we wait, so a timed
// wait succeeds only when the semaphore is already up.
int sem_timedwait(sem_t* s, const struct timespec* abs_timeout) {
    (void)abs_timeout;
    if (sem_trywait(s) == 0) {
        return 0;
    }
    errno = ETIMEDOUT;
    return -1;
}

#ifdef VOLERY_WEB_GC
// V's Boehm helpers (vlib/builtin/gc_boehm_helpers.c) define these thread
// wrappers only for a collector built with thread support; this one is
// not (no pthreads on the web), so they forward to emscripten's stubs,
// which refuse to start threads.
#include <dlfcn.h>
#include <pthread.h>
#include <signal.h>
int v_gc_pthread_create(void* thread, void* attr, void* start, void* arg) {
    return pthread_create((pthread_t*)thread, (const pthread_attr_t*)attr, (void* (*)(void*))start, arg);
}
int v_gc_pthread_join(pthread_t thread, void* retval) { return pthread_join(thread, (void**)retval); }
int v_gc_pthread_detach(pthread_t thread) { return pthread_detach(thread); }
int v_gc_pthread_sigmask(int how, const void* set, void* oldset) {
    return pthread_sigmask(how, (const sigset_t*)set, (sigset_t*)oldset);
}
int v_gc_pthread_cancel(pthread_t thread) { return pthread_cancel(thread); }
void v_gc_pthread_exit(void* result) { pthread_exit(result); }
void* v_gc_dlopen(const char* path, int mode) { return dlopen(path, mode); }
#endif

int main(int argc, char** argv) {
#ifdef VOLERY_WEB_GC
    GC_set_pages_executable(0);
    GC_set_all_interior_pointers(1);
    GC_set_free_space_divisor(1);
    GC_init();
    // Boehm's emscripten port scans no static data (gcconfig: DATASTART ==
    // DATAEND), so V's globals, the closure pools and the runner's root
    // would not keep anything alive: add the module's data and bss, which
    // wasm-ld places between __global_base and __data_end.
    GC_add_roots(&__global_base, &__data_end);
    GC_disable();
#endif
    setenv("VOLERY_ASSET_ROOT", "/", 1);
    // A page is used by hand: run the examples interactively, not their
    // scripted or bounded test mode (a page may preset ENV to override).
    setenv("VOLERY_INTERACTIVE", "1", 0);
    setenv("XDG_CACHE_HOME", "/tmp/cache", 0);
    chdir("/");
    return volery_app_main(argc, argv);
}
