// Must not compile: `length` is defined for float vectors only.
module main

import volery.math

fn main() {
	println(math.ivec4(3, 4, 0, 0).length())
}
