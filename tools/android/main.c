// The Android entry point of an app built by tools/platform.vsh. SDL's Java
// activity (org.libsdl.app.SDLActivity) loads libSDL3.so and the app's
// libmain.so and calls `SDL_main` on its own thread; this calls the V
// program's `main` (renamed `volery_app_main` in its C output).
//
// The engine reads assets/ and shaders/ with plain file APIs, which cannot
// see files inside the APK. platform.vsh packs both as APK assets with a
// list of them (volery_assets.txt, first line a build stamp); here they are
// copied out with SDL_IOFromFile (which reads APK assets on Android) into
// the app's internal storage, once per APK build (the stamp is kept in
// .volery_stamp there). The working directory and VOLERY_ASSET_ROOT are
// then that directory, HOME too, and XDG_CACHE_HOME the app's cache
// directory (volery.pkg.shader keeps compiled shader variants there).
#include <SDL3/SDL.h>
#include <errno.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

extern int volery_app_main(int argc, char** argv);

#define VOLERY_ASSET_LIST "volery_assets.txt"
#define VOLERY_STAMP_FILE ".volery_stamp"

// mkdirs creates every directory of `path` up to its last '/'.
static void volery_mkdirs(const char* path) {
    char buf[PATH_MAX];
    SDL_strlcpy(buf, path, sizeof buf);
    for (char* p = buf + 1; *p; p++) {
        if (*p == '/') {
            *p = 0;
            mkdir(buf, 0755);
            *p = '/';
        }
    }
}

static bool volery_write_file(const char* path, const void* data, size_t len) {
    FILE* f = fopen(path, "wb");
    if (!f) {
        return false;
    }
    bool ok = fwrite(data, 1, len, f) == len;
    return fclose(f) == 0 && ok;
}

// volery_copy_assets copies every file named in the APK's asset list into
// `dest` unless `dest` holds the same build's copy already.
static void volery_copy_assets(const char* dest) {
    size_t list_len = 0;
    char* list = (char*)SDL_LoadFile(VOLERY_ASSET_LIST, &list_len);
    if (!list) {
        SDL_Log("volery: no %s in the APK: %s", VOLERY_ASSET_LIST, SDL_GetError());
        return;
    }
    char* nl = strchr(list, '\n');
    if (!nl) {
        SDL_free(list);
        return;
    }
    *nl = 0;
    const char* stamp = list;
    char stamp_path[PATH_MAX];
    snprintf(stamp_path, sizeof stamp_path, "%s/%s", dest, VOLERY_STAMP_FILE);
    size_t old_len = 0;
    char* old = (char*)SDL_LoadFile(stamp_path, &old_len);
    bool same = old && strcmp(old, stamp) == 0;
    SDL_free(old);
    if (same) {
        SDL_free(list);
        return;
    }
    Uint64 t0 = SDL_GetTicks();
    remove(stamp_path);
    int copied = 0, failed = 0;
    char* line = nl + 1;
    while (line && *line) {
        char* next = strchr(line, '\n');
        if (next) {
            *next++ = 0;
        }
        if (*line) {
            size_t len = 0;
            void* data = SDL_LoadFile(line, &len);
            char out[PATH_MAX];
            snprintf(out, sizeof out, "%s/%s", dest, line);
            volery_mkdirs(out);
            if (data && volery_write_file(out, data, len)) {
                copied++;
            } else {
                failed++;
                SDL_Log("volery: cannot copy asset %s: %s", line, data ? strerror(errno) : SDL_GetError());
            }
            SDL_free(data);
        }
        line = next;
    }
    if (failed == 0) {
        volery_write_file(stamp_path, stamp, strlen(stamp));
    }
    SDL_Log("volery: copied %d asset files to %s in %llu ms (%d failed)", copied, dest,
        (unsigned long long)(SDL_GetTicks() - t0), failed);
    SDL_free(list);
}

int SDL_main(int argc, char* argv[]) {
    // The activity transforms only private launch settings into these
    // arguments. Apply them before the V runtime starts, then strip them.
    const char prefix[] = "--volery-env=";
    int kept = argc > 0 ? 1 : 0;
    for (int i = 1; i < argc; ++i) {
        char* arg = argv[i];
        if (strncmp(arg, prefix, sizeof prefix - 1) == 0) {
            char* key = arg + sizeof prefix - 1;
            char* equals = strchr(key, '=');
            if (equals && equals != key) {
                *equals = '\0';
                setenv(key, equals + 1, 1);
                *equals = '=';
            }
        } else {
            argv[kept++] = arg;
        }
    }
    if (argv) argv[kept] = NULL;
    argc = kept;
#ifdef VOLERY_LANDSCAPE
    // `platform.vsh android --landscape`: SDL's activity picks the screen
    // orientation from this hint when the window is created.
    SDL_SetHint(SDL_HINT_ORIENTATIONS, "LandscapeLeft LandscapeRight");
#endif
    const char* files = SDL_GetAndroidInternalStoragePath();
    if (files) {
        volery_copy_assets(files);
        setenv("VOLERY_ASSET_ROOT", files, 1);
        // An app on a phone is used by hand: run the examples interactively,
        // not their scripted or bounded test mode.
        setenv("VOLERY_INTERACTIVE", "1", 0);
        setenv("HOME", files, 1);
        if (chdir(files) != 0) {
            SDL_Log("volery: chdir %s: %s", files, strerror(errno));
        }
    } else {
        SDL_Log("volery: no internal storage path: %s", SDL_GetError());
    }
    const char* cache = SDL_GetAndroidCachePath();
    if (cache) {
        setenv("XDG_CACHE_HOME", cache, 1);
    }
    return volery_app_main(argc, argv);
}
