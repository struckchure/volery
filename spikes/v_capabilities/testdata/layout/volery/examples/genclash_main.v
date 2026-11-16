// Passes a type named `D` as the type argument of a generic parameter also
// named `D` (in another module). V types the `for`-in element as `int` and
// the C compile fails. Phase 2 hit it with test structs named like the
// ECS's generic parameters.
module main

import volery.pkg.genclash

struct D {
	y int = 7
}

fn main() {
	mut it := genclash.make[D]()
	for item in it {
		println(item.y)
	}
}
