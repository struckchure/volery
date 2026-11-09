// volery.sys.sokol_gfx: thin bindings to the vendored sokol_gfx (D3). Only
// `volery.render` may import this module (docs/modules.md allowlist).
//
// The backend is chosen at compile time. Tests and `-d volery_sokol_dummy`
// use sokol's dummy backend, which needs no GPU or window; the Metal, D3D11
// and GL backends arrive with the SDL3 glue (T13).
module sokol_gfx

#flag -I @DIR/../../thirdparty/sokol

$if test || volery_sokol_dummy ? {
	#flag -DSOKOL_DUMMY_BACKEND
} $else {
	$compile_error('volery.sys.sokol_gfx: only the dummy backend exists so far (T13 adds Metal, D3D11 and GL); build with -d volery_sokol_dummy')
}

#include "@DIR/volery_sokol.c"

@[typedef]
pub struct C.sg_logger {
pub mut:
	func      voidptr
	user_data voidptr
}

// C.sg_desc is declared partially; the fields left out are zeroed, which
// sokol reads as "use the default".
@[typedef]
pub struct C.sg_desc {
pub mut:
	logger C.sg_logger
}

fn C.slog_func(tag &char, log_level u32, log_item u32, message &char, line_nr u32, filename &char, user_data voidptr)
fn C.sg_setup(desc &C.sg_desc)
fn C.sg_shutdown()
fn C.sg_isvalid() bool
fn C.sg_query_backend() u32

// Desc configures `setup`.
pub type Desc = C.sg_desc

// default_desc returns a setup description that logs through sokol_log.
pub fn default_desc() Desc {
	return Desc{
		logger: C.sg_logger{
			func: voidptr(C.slog_func)
		}
	}
}

// setup initialises sokol_gfx.
pub fn setup(desc &Desc) {
	C.sg_setup(desc)
}

// shutdown releases every sokol_gfx resource.
pub fn shutdown() {
	C.sg_shutdown()
}

// is_valid reports whether sokol_gfx is set up.
pub fn is_valid() bool {
	return C.sg_isvalid()
}

// query_backend returns the compiled-in backend (`SG_BACKEND_*`).
pub fn query_backend() u32 {
	return C.sg_query_backend()
}
