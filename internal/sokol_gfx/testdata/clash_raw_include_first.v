// Fixture: another sokol_gfx.h is included before Volery's header. The
// guard in volery_sokol.h must stop the build with its own message.
module main

import volery.internal.sokol_gfx.testdata.rawsokol
import volery.internal.sokol_gfx as vsg

fn main() {
	println(rawsokol.touch())
	println(vsg.is_valid())
}
