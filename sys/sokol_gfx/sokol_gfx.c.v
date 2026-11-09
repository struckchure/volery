// volery.sys.sokol_gfx: thin bindings to the vendored sokol_gfx (D3). Only
// `volery.render` may import this module (docs/modules.md allowlist).
//
// The backend is chosen at compile time. Tests and `-d volery_sokol_dummy`
// use sokol's dummy backend, which needs no GPU or window; the Metal, D3D11
// and GL backends arrive with the SDL3 glue (T13).
//
// Linking this module together with vlib's `sokol` or `gg` is unsupported:
// both compile sokol_gfx. `volery_sokol.h` stops the build with an #error
// when it sees sokol_gfx.h already included; `bindings_test.v` pins what
// happens in each include order.
module sokol_gfx

#flag -I @DIR/../../thirdparty/sokol

$if test || volery_sokol_dummy ? {
	#flag -DSOKOL_DUMMY_BACKEND
} $else {
	$compile_error('volery.sys.sokol_gfx: only the dummy backend exists so far (T13 adds Metal, D3D11 and GL); build with -d volery_sokol_dummy')
}

#include "@DIR/volery_sokol.c"
