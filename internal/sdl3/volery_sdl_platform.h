// Declarations of volery_sdl_platform.c and volery_sdl_virtual.c. The
// generated C of a program includes this header; the two sources are
// compiled once, as their own objects (platform.c.v, gamepad.c.v).
#ifndef VOLERY_SDL_PLATFORM_H
#define VOLERY_SDL_PLATFORM_H

#include <stdbool.h>
#include <SDL3/SDL.h>

// volery_sdl_platform.c
void volery_sdl_push_gesture(int kind, float x, float y);
bool volery_sdl_take_gesture(int* kind, float* x, float* y);
bool volery_sdl_drag_move(SDL_Window* window);
bool volery_sdl_drag_resize(SDL_Window* window, int direction);
void volery_sdl_install_gesture_monitor(void);
void volery_sdl_set_layer_opaque(void* layer, bool opaque);
void volery_sdl_set_layer_display_sync(void* layer, bool sync);
void* volery_sdl_pool_push(void);
void volery_sdl_pool_pop(void* pool);

// volery_sdl_virtual.c
SDL_JoystickID volery_sdl_attach_virtual_gamepad(const char* name, Uint16 vendor_id, Uint16 product_id);
bool volery_sdl_detach_virtual_gamepad(SDL_JoystickID id);
int volery_sdl_virtual_rumble_state(SDL_JoystickID id, Uint16* low, Uint16* high);

#endif
