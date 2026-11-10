// volery.sys.sokol_gfx: thin bindings to the vendored sokol_gfx (D3). Only
// `volery.render` may import this module (docs/modules.md allowlist).
//
// The backend is chosen at compile time, as in sokol (not at run time, as
// in wgpu). Tests and `-d volery_sokol_dummy` use sokol's dummy backend,
// which needs no GPU or window. Otherwise: Metal on macOS (`glue_metal.m`).
// GL (`-d volery_gl`) and D3D11 arrive in T13b and T13c.
//
// Linking this module together with vlib's `sokol` or `gg` is unsupported:
// both compile sokol_gfx. `volery_sokol.h` stops the build with an #error
// when it sees sokol_gfx.h already included; `bindings_test.v` pins what
// happens in each include order.
module sokol_gfx

#flag -I @DIR/../../thirdparty/sokol

$if test || volery_sokol_dummy ? {
	#flag -DSOKOL_DUMMY_BACKEND
	#include "@DIR/volery_sokol.c"
} $else $if macos {
	// Including a .m file makes V compile the C output as Objective-C,
	// which sokol's Metal backend needs as well.
	#flag -DSOKOL_METAL
	#flag -fobjc-arc
	#flag -framework Metal -framework QuartzCore -framework Foundation
	#include "@DIR/volery_sokol.c"
	#include "@DIR/glue_metal.m"
} $else {
	$compile_error('volery.sys.sokol_gfx: only Metal (macOS) and the dummy backend exist so far; GL and D3D11 arrive in T13b and T13c')
}
