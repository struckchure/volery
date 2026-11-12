// Must not compile: glam's UVec3 has no negation.
module main

import volery.pkg.math

fn main() {
	println(math.uvec3(1, 2, 3).neg())
}
