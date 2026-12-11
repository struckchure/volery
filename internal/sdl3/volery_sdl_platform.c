// Window operations SDL3 has no call for, done the way winit does them:
// starting a drag move or a drag resize of a window with the mouse button
// already pressed (Bevy's `Window::start_drag_move` / `start_drag_resize`),
// and making a window's CAMetalLayer non-opaque for transparent windows.
// macOS goes through the Objective-C runtime from plain C; Linux X11 loads
// libX11 at run time (SDL does the same), so nothing new is linked. iOS
// (no AppKit) takes the stubs at the end: no window drags there, and
// CAMetalLayer opacity is left to SDL's view.
// Directions are Bevy's `CompassOctant` indices: 0 north, 1 north-east,
// 2 east, 3 south-east, 4 south, 5 south-west, 6 west, 7 north-west.
#include <stdbool.h>
#include <SDL3/SDL.h>

// Gestures SDL does not report (Bevy's `RotationGesture`,
// `DoubleTapGesture`, `PanGesture`), queued by the platform code below and
// drained by the runner once a frame. Kinds: 1 rotation (degrees,
// counterclockwise positive, as winit), 2 double tap, 3 pan (x, y).
typedef struct volery_sdl_gesture {
    int kind;
    float x;
    float y;
} volery_sdl_gesture;

#define VOLERY_SDL_GESTURE_CAP 64
static volery_sdl_gesture volery_sdl_gestures[VOLERY_SDL_GESTURE_CAP];
static int volery_sdl_gesture_count;

void volery_sdl_push_gesture(int kind, float x, float y) {
    if (volery_sdl_gesture_count >= VOLERY_SDL_GESTURE_CAP) { return; }
    volery_sdl_gestures[volery_sdl_gesture_count].kind = kind;
    volery_sdl_gestures[volery_sdl_gesture_count].x = x;
    volery_sdl_gestures[volery_sdl_gesture_count].y = y;
    volery_sdl_gesture_count++;
}

// volery_sdl_take_gesture pops the oldest gesture; false when none.
bool volery_sdl_take_gesture(int* kind, float* x, float* y) {
    if (volery_sdl_gesture_count == 0) { return false; }
    *kind = volery_sdl_gestures[0].kind;
    *x = volery_sdl_gestures[0].x;
    *y = volery_sdl_gestures[0].y;
    for (int i = 1; i < volery_sdl_gesture_count; i++) { volery_sdl_gestures[i - 1] = volery_sdl_gestures[i]; }
    volery_sdl_gesture_count--;
    return true;
}

#if defined(__APPLE__)
#include <TargetConditionals.h>
#endif

// An autorelease pool around each frame (Apple). Nothing else drains one in
// the SDL frame loop, so Metal's autoreleased per-frame objects (sokol's
// command buffer, encoders, descriptors) stayed alive until exit.
#if defined(__APPLE__)
extern void* objc_autoreleasePoolPush(void);
extern void objc_autoreleasePoolPop(void* pool);
void* volery_sdl_pool_push(void) { return objc_autoreleasePoolPush(); }
void volery_sdl_pool_pop(void* pool) { if (pool) { objc_autoreleasePoolPop(pool); } }
#else
void* volery_sdl_pool_push(void) { return NULL; }
void volery_sdl_pool_pop(void* pool) { (void)pool; }
#endif

#if defined(__APPLE__) && TARGET_OS_OSX
#include <objc/runtime.h>
#include <objc/message.h>

// Metal builds compile the program as Objective-C with ARC, where turning
// a C pointer into `id` needs a bridged cast; plain C builds do not.
#if defined(__has_feature) && __has_feature(objc_arc)
#define VOLERY_ID(p) ((__bridge id)(p))
#else
#define VOLERY_ID(p) ((id)(p))
#endif

typedef id (*volery_msg_id)(id, SEL);
typedef long (*volery_msg_long)(id, SEL);
typedef void (*volery_msg_void_id)(id, SEL, id);
typedef void (*volery_msg_void_bool)(id, SEL, BOOL);

bool volery_sdl_drag_move(SDL_Window* window) {
    void* nswindow = SDL_GetPointerProperty(SDL_GetWindowProperties(window),
        SDL_PROP_WINDOW_COCOA_WINDOW_POINTER, NULL);
    if (!nswindow) { return false; }
    id app = ((volery_msg_id)objc_msgSend)((id)objc_getClass("NSApplication"), sel_registerName("sharedApplication"));
    id event = ((volery_msg_id)objc_msgSend)(app, sel_registerName("currentEvent"));
    if (!event) { return false; }
    // performWindowDragWithEvent: wants the left mouse-down (1) or a drag (6).
    long type = ((volery_msg_long)objc_msgSend)(event, sel_registerName("type"));
    if (type != 1 && type != 6) { return false; }
    ((volery_msg_void_id)objc_msgSend)(VOLERY_ID(nswindow), sel_registerName("performWindowDragWithEvent:"), event);
    return true;
}

// macOS has no drag resize (winit returns NotSupported too).
bool volery_sdl_drag_resize(SDL_Window* window, int direction) {
    (void)window; (void)direction;
    return false;
}

// volery_sdl_install_gesture_monitor watches the trackpad's rotate
// (NSEventTypeRotate, 18) and smart-magnify double tap (32) events, which
// winit turns into RotationGesture and DoubleTapGesture; SDL ignores them.
typedef float (*volery_msg_float)(id, SEL);
typedef id (*volery_msg_add_monitor)(id, SEL, unsigned long long, id (^)(id));
static id volery_sdl_gesture_monitor;

void volery_sdl_install_gesture_monitor(void) {
    if (volery_sdl_gesture_monitor) { return; }
    unsigned long long mask = (1ULL << 18) | (1ULL << 32);
    id (^handler)(id) = ^id(id event) {
        long type = ((volery_msg_long)objc_msgSend)(event, sel_registerName("type"));
        if (type == 18) {
            float r = ((volery_msg_float)objc_msgSend)(event, sel_registerName("rotation"));
            volery_sdl_push_gesture(1, r, 0);
        } else if (type == 32) {
            volery_sdl_push_gesture(2, 0, 0);
        }
        return event;
    };
    volery_sdl_gesture_monitor = ((volery_msg_add_monitor)objc_msgSend)((id)objc_getClass("NSEvent"),
        sel_registerName("addLocalMonitorForEventsMatchingMask:handler:"), mask, handler);
}

void volery_sdl_set_layer_opaque(void* layer, bool opaque) {
    if (!layer) { return; }
    ((volery_msg_void_bool)objc_msgSend)(VOLERY_ID(layer), sel_registerName("setOpaque:"), opaque ? YES : NO);
}

// Without display sync the layer also gets two drawables instead of the
// default three: one on screen, one being drawn. With three, a finished
// frame can queue behind another; the window server then takes the queued
// frames one per refresh and nextDrawable holds the app to the refresh
// rate (measured: 120-150 fps with three, 400-500 with two, same scene).
void volery_sdl_set_layer_display_sync(void* layer, bool sync) {
    if (!layer) { return; }
    ((volery_msg_void_bool)objc_msgSend)(VOLERY_ID(layer), sel_registerName("setDisplaySyncEnabled:"), sync ? YES : NO);
    ((void (*)(id, SEL, unsigned long))objc_msgSend)(VOLERY_ID(layer), sel_registerName("setMaximumDrawableCount:"), sync ? 3UL : 2UL);
}

#elif defined(_WIN32)
#include <windows.h>

static bool volery_sdl_nc_button_down(SDL_Window* window, WPARAM hit) {
    HWND hwnd = (HWND)SDL_GetPointerProperty(SDL_GetWindowProperties(window),
        SDL_PROP_WINDOW_WIN32_HWND_POINTER, NULL);
    if (!hwnd) { return false; }
    POINT pt;
    if (!GetCursorPos(&pt)) { return false; }
    ReleaseCapture();
    PostMessageW(hwnd, WM_NCLBUTTONDOWN, hit, MAKELPARAM(pt.x, pt.y));
    return true;
}

bool volery_sdl_drag_move(SDL_Window* window) {
    return volery_sdl_nc_button_down(window, HTCAPTION);
}

bool volery_sdl_drag_resize(SDL_Window* window, int direction) {
    static const WPARAM hits[8] = { HTTOP, HTTOPRIGHT, HTRIGHT, HTBOTTOMRIGHT,
        HTBOTTOM, HTBOTTOMLEFT, HTLEFT, HTTOPLEFT };
    if (direction < 0 || direction > 7) { return false; }
    return volery_sdl_nc_button_down(window, hits[direction]);
}

void volery_sdl_set_layer_opaque(void* layer, bool opaque) { (void)layer; (void)opaque; }
void volery_sdl_set_layer_display_sync(void* layer, bool sync) { (void)layer; (void)sync; }
void volery_sdl_install_gesture_monitor(void) {}

// Android defines __linux__ too, but has no X11: it takes the stubs below.
#elif defined(__linux__) && !defined(__ANDROID__)
#include <dlfcn.h>
#include <string.h>
#include <X11/Xlib.h>

typedef Atom (*volery_XInternAtom)(Display*, const char*, Bool);
typedef int (*volery_XUngrabPointer)(Display*, Time);
typedef Status (*volery_XSendEvent)(Display*, Window, Bool, long, XEvent*);
typedef int (*volery_XFlush)(Display*);
typedef Bool (*volery_XQueryPointer)(Display*, Window, Window*, Window*, int*, int*, int*, int*, unsigned int*);

// _NET_WM_MOVERESIZE (EWMH): 0-7 size from a corner or edge, 8 move.
static bool volery_sdl_x11_moveresize(SDL_Window* window, long action) {
    const char* driver = SDL_GetCurrentVideoDriver();
    if (!driver || strcmp(driver, "x11") != 0) { return false; } // Wayland: needs the press serial
    SDL_PropertiesID props = SDL_GetWindowProperties(window);
    Display* display = (Display*)SDL_GetPointerProperty(props, SDL_PROP_WINDOW_X11_DISPLAY_POINTER, NULL);
    Window xwindow = (Window)SDL_GetNumberProperty(props, SDL_PROP_WINDOW_X11_WINDOW_NUMBER, 0);
    if (!display || !xwindow) { return false; }
    static void* lib = NULL;
    if (!lib) { lib = dlopen("libX11.so.6", RTLD_LAZY | RTLD_LOCAL); }
    if (!lib) { return false; }
    volery_XInternAtom intern = (volery_XInternAtom)dlsym(lib, "XInternAtom");
    volery_XUngrabPointer ungrab = (volery_XUngrabPointer)dlsym(lib, "XUngrabPointer");
    volery_XSendEvent send = (volery_XSendEvent)dlsym(lib, "XSendEvent");
    volery_XFlush flush = (volery_XFlush)dlsym(lib, "XFlush");
    volery_XQueryPointer query = (volery_XQueryPointer)dlsym(lib, "XQueryPointer");
    if (!intern || !ungrab || !send || !flush || !query) { return false; }
    Window root, child;
    int root_x, root_y, win_x, win_y;
    unsigned int mask;
    if (!query(display, xwindow, &root, &child, &root_x, &root_y, &win_x, &win_y, &mask)) { return false; }
    XEvent ev;
    memset(&ev, 0, sizeof(ev));
    ev.xclient.type = ClientMessage;
    ev.xclient.window = xwindow;
    ev.xclient.message_type = intern(display, "_NET_WM_MOVERESIZE", False);
    ev.xclient.format = 32;
    ev.xclient.data.l[0] = root_x;
    ev.xclient.data.l[1] = root_y;
    ev.xclient.data.l[2] = action;
    ev.xclient.data.l[3] = Button1;
    ev.xclient.data.l[4] = 1; // source: a normal application
    ungrab(display, CurrentTime);
    send(display, root, False, SubstructureRedirectMask | SubstructureNotifyMask, &ev);
    flush(display);
    return true;
}

bool volery_sdl_drag_move(SDL_Window* window) {
    return volery_sdl_x11_moveresize(window, 8);
}

bool volery_sdl_drag_resize(SDL_Window* window, int direction) {
    static const long actions[8] = { 1, 2, 3, 4, 5, 6, 7, 0 };
    if (direction < 0 || direction > 7) { return false; }
    return volery_sdl_x11_moveresize(window, actions[direction]);
}

void volery_sdl_set_layer_opaque(void* layer, bool opaque) { (void)layer; (void)opaque; }
void volery_sdl_set_layer_display_sync(void* layer, bool sync) { (void)layer; (void)sync; }
void volery_sdl_install_gesture_monitor(void) {}

#else
bool volery_sdl_drag_move(SDL_Window* window) { (void)window; return false; }
bool volery_sdl_drag_resize(SDL_Window* window, int direction) { (void)window; (void)direction; return false; }
void volery_sdl_set_layer_opaque(void* layer, bool opaque) { (void)layer; (void)opaque; }
void volery_sdl_set_layer_display_sync(void* layer, bool sync) { (void)layer; (void)sync; }
void volery_sdl_install_gesture_monitor(void) {}
#endif
