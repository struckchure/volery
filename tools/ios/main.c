// The iOS entry point of an app built by tools/platform.vsh. UIKit owns
// `main` on iOS: SDL_RunApp starts UIApplication and calls the V program's
// own `main` (renamed `volery_app_main` in its C output) from inside it, as
// SDL's SDL_main.h does. The engine's runner keeps its polling loop; SDL
// pumps the UIKit run loop in SDL_PollEvent.
//
// Before that, the app finds its files the way it does on a desktop:
// VOLERY_ASSET_ROOT is the bundle (which holds assets/), and the working
// directory is the app's writable tmp/, since the bundle is read-only on a
// device and examples write build/ output relative to it.
#define SDL_MAIN_HANDLED
#include <SDL3/SDL.h>
#include <SDL3/SDL_main.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/stat.h>
#include <unistd.h>

extern int volery_app_main(int argc, char** argv);

int main(int argc, char** argv) {
    const char* base = SDL_GetBasePath();
    if (base) {
        setenv("VOLERY_ASSET_ROOT", base, 0);
        // An app on a phone is used by hand: run the examples interactively,
        // not their scripted or bounded test mode (a host-side variable can
        // still override it).
        setenv("VOLERY_INTERACTIVE", "1", 0);
    }
    const char* home = getenv("HOME");
    if (home) {
        char tmp[PATH_MAX];
        snprintf(tmp, sizeof tmp, "%s/tmp", home);
        mkdir(tmp, 0755);
        chdir(tmp);
    }
    return SDL_RunApp(argc, argv, volery_app_main, NULL);
}
