// Must not compile: `length` is defined for float vectors only.
module main

import volery.math

fn main() {
	println(math.ivec3(3, 4, 0).length())
}
