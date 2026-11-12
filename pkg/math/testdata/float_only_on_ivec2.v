// Must not compile: `length` is defined for float vectors only.
module main

import volery.pkg.math

fn main() {
	println(math.ivec2(3, 4).length())
}
