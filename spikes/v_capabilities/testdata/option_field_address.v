// Known limit: the address of a `?&T` field cannot be taken. Queries fill
// `?&T` fields with comptime assignment instead (comptime_test.v).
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
