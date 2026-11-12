// Must not compile: `length` is defined for float vectors only.
module main

import volery.math

fn main() {
	println(math.ivec2(3, 4).length())
}
