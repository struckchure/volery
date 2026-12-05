// Virtual gamepads for scripted input and tests: a gamepad-typed SDL
// virtual joystick with every standard button and axis. SDL turns its
// state changes into ordinary gamepad events, and the rumble it receives
// is recorded so tests can check what the engine asked for.
#include <stdbool.h>
#include <string.h>
#include <SDL3/SDL.h>

typedef struct volery_sdl_virtual_rumble {
    SDL_JoystickID id;
    Uint16 low;
    Uint16 high;
    int calls;
} volery_sdl_virtual_rumble;

#define VOLERY_SDL_MAX_VIRTUAL 8
static volery_sdl_virtual_rumble volery_sdl_virtual_rumbles[VOLERY_SDL_MAX_VIRTUAL];

static bool SDLCALL volery_sdl_virtual_rumble_cb(void* userdata, Uint16 low, Uint16 high) {
    volery_sdl_virtual_rumble* r = (volery_sdl_virtual_rumble*)userdata;
    r->low = low;
    r->high = high;
    r->calls++;
    return true;
}

// volery_sdl_attach_virtual_gamepad attaches a virtual gamepad; 0 on failure.
SDL_JoystickID volery_sdl_attach_virtual_gamepad(const char* name, Uint16 vendor_id, Uint16 product_id) {
    volery_sdl_virtual_rumble* slot = NULL;
    for (int i = 0; i < VOLERY_SDL_MAX_VIRTUAL; i++) {
        if (volery_sdl_virtual_rumbles[i].id == 0) { slot = &volery_sdl_virtual_rumbles[i]; break; }
    }
    if (!slot) { return 0; }
    SDL_VirtualJoystickDesc desc;
    SDL_INIT_INTERFACE(&desc);
    desc.type = SDL_JOYSTICK_TYPE_GAMEPAD;
    desc.vendor_id = vendor_id;
    desc.product_id = product_id;
    desc.naxes = SDL_GAMEPAD_AXIS_COUNT;
    desc.nbuttons = SDL_GAMEPAD_BUTTON_COUNT;
    desc.name = name;
    desc.userdata = slot;
    desc.Rumble = volery_sdl_virtual_rumble_cb;
    SDL_JoystickID id = SDL_AttachVirtualJoystick(&desc);
    if (id != 0) {
        memset(slot, 0, sizeof(*slot));
        slot->id = id;
    }
    return id;
}

bool volery_sdl_detach_virtual_gamepad(SDL_JoystickID id) {
    for (int i = 0; i < VOLERY_SDL_MAX_VIRTUAL; i++) {
        if (volery_sdl_virtual_rumbles[i].id == id) { memset(&volery_sdl_virtual_rumbles[i], 0, sizeof(volery_sdl_virtual_rumble)); }
    }
    return SDL_DetachVirtualJoystick(id);
}

// volery_sdl_virtual_rumble_state reads the last rumble a virtual gamepad got.
int volery_sdl_virtual_rumble_state(SDL_JoystickID id, Uint16* low, Uint16* high) {
    for (int i = 0; i < VOLERY_SDL_MAX_VIRTUAL; i++) {
        if (volery_sdl_virtual_rumbles[i].id == id) {
            *low = volery_sdl_virtual_rumbles[i].low;
            *high = volery_sdl_virtual_rumbles[i].high;
            return volery_sdl_virtual_rumbles[i].calls;
        }
    }
    return -1;
}
