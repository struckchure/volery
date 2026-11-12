// Must not compile: `any_orthogonal_vector` is defined for float vectors only.
module main

import volery.math

fn main() {
	println(math.ivec3(1, 2, 3).any_orthogonal_vector())
}
