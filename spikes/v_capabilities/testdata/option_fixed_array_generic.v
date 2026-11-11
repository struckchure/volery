// `x := f() or { … }` where `f` returns an option of a fixed array of a
// generic struct instance (`?[2]V3T[f32]`, through an alias) generates C that
// assigns the array to a single element; tcc and cc reject it (V 0.5.2
// fe88363). `if x := f() { … }` and `f() == none` work, and so does a plain
// struct or a dynamic array. Found in T8b (shape's `ViewFrustum.corners`,
// which therefore returns `?[]math.Vec3`).
module main

struct V3T[T] {
	x T
}

type V3 = V3T[f32]

fn pts() ?[2]V3 {
	return [V3{1}, V3{2}]!
}

fn main() {
	b := pts() or { panic('none') }
	println(b[1].x)
}
