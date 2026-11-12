// Must not compile: glam's UVec4 has no negation.
module main

import volery.math

fn main() {
	println(math.uvec4(1, 2, 3, 4).neg())
}
