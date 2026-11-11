// Known bug: inside a generic function, an array literal whose elements
// come from a local closure returning a generic struct loses its element
// type in the generated C (`unknown`). Workaround: build the array with an
// explicit type (`mut a := []S[T]{}` then `a << …`).
module main

struct S[T] {
	v T
}

fn check[T]() {
	mk := fn (v T) S[T] {
		return S[T]{v}
	}
	for s in [mk(T(1)), mk(T(2))] {
		println(s.v)
	}
}

fn main() {
	check[f32]()
}
