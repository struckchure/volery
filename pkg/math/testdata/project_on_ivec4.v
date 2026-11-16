// Must not compile: `project` is defined for float vectors only.
module main

import volery.pkg.math

fn main() {
	println(math.ivec4(1, 2, 3, 1).project())
}
