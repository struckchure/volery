// Fixture: Volery's binding imported before vlib's sokol. Must not build.
module main

import volery.internal.sokol_gfx as vsg
import sokol.gfx

fn main() {
	println(vsg.is_valid())
	println(gfx.is_valid())
}
