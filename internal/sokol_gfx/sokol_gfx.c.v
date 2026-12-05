// volery.internal.sokol_gfx: thin bindings to the vendored sokol_gfx (D3). Only
// `volery.render` may import this module (docs/modules.md allowlist).
//
// The backend is chosen at compile time, as in sokol (not at run time, as
// in wgpu). Tests and `-d volery_sokol_dummy` use sokol's dummy backend,
// which needs no GPU or window. Otherwise: Metal on macOS and iOS (`glue_metal.m`),
// D3D11 on Windows (`glue_d3d11.c`), GL on Linux, OpenGL ES 3.0 on Android
// and the web (WebGL2), and GL anywhere with `-d volery_gl` (4.1 core on macOS, 4.3 core
// elsewhere; the window side owns the context).
//
// Linking this module together with vlib's `sokol` or `gg` is unsupported:
// both compile sokol_gfx. `volery_sokol.h` stops the build with an #error
// when it sees sokol_gfx.h already included; `bindings_test.v` pins what
// happens in each include order.
module sokol_gfx

#flag -I @DIR/../../vendor/sokol

// Each build compiles one backend's glue and links stubs for the others,
// so render code can handle every surface kind in one `match`.
$if test || volery_sokol_dummy ? {
	#flag -DSOKOL_DUMMY_BACKEND
	#include "@DIR/volery_sokol.c"
	#include "@DIR/glue_metal_stub.c"
	#include "@DIR/native_stub.c"
	#include "@DIR/timer_stub.c"
	#include "@DIR/glue_d3d11_stub.c"
} $else $if volery_gl ?|| linux {
	#flag -DSOKOL_GLCORE
	#flag darwin -DGL_SILENCE_DEPRECATION -framework OpenGL
	#flag linux -lGL
	#flag windows -lopengl32 -lgdi32
	#include "@DIR/volery_sokol.c"
	#include "@DIR/glue_metal_stub.c"
	#include "@DIR/native_stub.c"
	#include "@DIR/glue_d3d11_stub.c"
	#include "@DIR/readback_gl.c"
	#include "@DIR/timer_gl.c"
} $else $if android {
	// sokol's GLES3 backend on the OpenGL ES 3.0 context SDL creates
	// (volery.pkg.sdl); sokol includes <GLES3/gl3.h> itself.
	#flag -DSOKOL_GLES3
	#flag -lGLESv3 -lEGL
	#include "@DIR/volery_sokol.c"
	#include "@DIR/glue_metal_stub.c"
	#include "@DIR/native_stub.c"
	#include "@DIR/timer_stub.c"
	#include "@DIR/glue_d3d11_stub.c"
	#include "@DIR/readback_gl.c"
} $else $if wasm32_emscripten {
	// The same GLES3 backend on WebGL2: SDL creates an ES 3.0 (WebGL2)
	// context on the page's canvas; tools/platform.vsh links with
	// emscripten's WebGL2 settings.
	#flag -DSOKOL_GLES3
	#include "@DIR/volery_sokol.c"
	#include "@DIR/glue_metal_stub.c"
	#include "@DIR/native_stub.c"
	#include "@DIR/timer_stub.c"
	#include "@DIR/glue_d3d11_stub.c"
	#include "@DIR/readback_gl.c"
} $else $if macos || ios {
	// Including a .m file makes V compile the C output as Objective-C,
	// which sokol's Metal backend needs as well. iOS (device and
	// simulator) takes the same glue: SDL hands over a CAMetalLayer there
	// too, and sokol picks its metal_ios / metal_simulator backend itself.
	#flag -DSOKOL_METAL
	#flag -fobjc-arc
	#flag -framework Metal -framework QuartzCore -framework Foundation
	#include "@DIR/volery_sokol.c"
	#include "@DIR/glue_metal.m"
	#include "@DIR/readback_metal.m"
	#include "@DIR/native_metal.m"
	#include "@DIR/glue_d3d11_stub.c"
} $else $if windows {
	#flag -DSOKOL_D3D11
	#flag -ld3d11 -ldxgi
	#include "@DIR/volery_sokol.c"
	#include "@DIR/glue_d3d11.c"
	#include "@DIR/readback_d3d11.c"
	#include "@DIR/timer_d3d11.c"
	#include "@DIR/glue_metal_stub.c"
	#include "@DIR/native_stub.c"
} $else {
	$compile_error('volery.internal.sokol_gfx: no backend for this platform; build with -d volery_gl')
}
