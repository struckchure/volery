// Must not compile: `wrapping_add` is defined for integer vectors only.
module main

import volery.pkg.math

fn main() {
	println(math.dvec4(1, 2, 3, 4).wrapping_add(math.dvec4(3, 4, 5, 6)))
}
