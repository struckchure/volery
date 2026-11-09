// Known limit: the address of a `?&T` field cannot be taken, so a query
// cannot fill a read-only optional field (T3b uses `ecs.Opt[T]`).
struct Pos {
	x f32
}

struct Item {
	hp ?&Pos
}

fn main() {
	mut it := Item{}
	p := unsafe { voidptr(&it.hp) }
	println(p)
}
