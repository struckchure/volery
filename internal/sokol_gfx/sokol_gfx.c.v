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
#flag -I @DIR

// Each build links one backend's translation unit: sokol's implementation,
// that backend's glue and stubs for the other backends' glue, so render code
// can handle every surface kind in one `match`. V builds the object from
// the `volery_sokol_<backend>` source beside it and keeps it in its object
// cache; the program's own C only sees the two headers at the end of this
// file. That keeps the glue out of the generated C, which can then be
// compiled as plain C and in several units (`-parallel-cc`).
$if test || volery_sokol_dummy ? {
	#flag -DSOKOL_DUMMY_BACKEND
	#flag @DIR/volery_sokol_dummy.o
} $else $if volery_gl ?|| linux {
	#flag -DSOKOL_GLCORE
	#flag darwin -DGL_SILENCE_DEPRECATION -framework OpenGL
	#flag linux -lGL
	#flag windows -lopengl32 -lgdi32
	#flag @DIR/volery_sokol_gl.o
} $else $if android {
	// sokol's GLES3 backend on the OpenGL ES 3.0 context SDL creates
	// (volery.pkg.sdl); sokol includes <GLES3/gl3.h> itself.
	#flag -DSOKOL_GLES3
	#flag -lGLESv3 -lEGL
	#flag @DIR/volery_sokol_gles.o
} $else $if wasm32_emscripten {
	// The same GLES3 backend on WebGL2: SDL creates an ES 3.0 (WebGL2)
	// context on the page's canvas; tools/platform.vsh links with
	// emscripten's WebGL2 settings.
	#flag -DSOKOL_GLES3
	#flag @DIR/volery_sokol_gles.o
} $else $if macos || ios {
	// volery_sokol_metal.m is Objective-C with ARC, which sokol's Metal
	// backend needs as well. iOS (device and simulator) takes the same
	// glue: SDL hands over a CAMetalLayer there too, and sokol picks its
	// metal_ios / metal_simulator backend itself.
	#flag -DSOKOL_METAL
	#flag -fobjc-arc
	#flag -framework Metal -framework QuartzCore -framework Foundation
	#flag @DIR/volery_sokol_metal.o
} $else $if windows {
	#flag -DSOKOL_D3D11
	#flag -ld3d11 -ldxgi
	#flag @DIR/volery_sokol_d3d11.o
} $else {
	$compile_error('volery.internal.sokol_gfx: no backend for this platform; build with -d volery_gl')
}

#include "volery_sokol.h"
#include "volery_sokol_glue.h"
