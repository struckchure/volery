// Must not compile: `wrapping_add` is defined for integer vectors only.
module main

import volery.pkg.math

fn main() {
	println(math.vec3(1, 2, 3).wrapping_add(math.vec3(3, 4, 5)))
}
