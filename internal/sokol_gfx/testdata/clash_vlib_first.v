// Fixture: vlib's sokol imported before Volery's binding. Must not build.
module main

import sokol.gfx
import volery.internal.sokol_gfx as vsg

fn main() {
	println(gfx.is_valid())
	println(vsg.is_valid())
}
