// Must not compile: glam's UVec2 has no negation.
module main

import volery.pkg.math

fn main() {
	println(math.uvec2(1, 2).neg())
}
