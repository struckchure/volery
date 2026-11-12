import math
import volery.pkg.math as vmath
import volery.pkg.log as vlog
import volery.pkg.ecs

@[ecs.Bundle]
struct Player {
	hp int
}

struct Plain {
	hp int
}

fn main() {
	println('${math.sqrt(16.0)} ${vmath.root(9.0)} ${vlog.level()} ${ecs.is_bundle[Player]()} ${ecs.is_bundle[Plain]()}')
}
