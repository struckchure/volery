// Fixture: another sokol_gfx.h reaches the C file through a raw #include,
// with no V declarations to clash. The header guard must stop the build.
module main

import volery.internal.sokol_gfx as vsg

#flag -I @VEXEROOT/thirdparty/sokol
#include "sokol_gfx.h"

fn main() {
	println(vsg.is_valid())
}
