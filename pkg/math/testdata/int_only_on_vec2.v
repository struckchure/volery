// Must not compile: `wrapping_add` is defined for integer vectors only.
module main

import volery.pkg.math

fn main() {
	println(math.vec2(1, 2).wrapping_add(math.vec2(3, 4)))
}
