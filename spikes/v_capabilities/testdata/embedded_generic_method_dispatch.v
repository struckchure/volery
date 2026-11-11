// A struct embedding an instance of a generic struct, both with a method of
// the same name. Called directly, `d.interp` is the outer struct's method;
// inside a generic function V 0.5.2 fe88363 resolves `a.interp` (T = D) to
// the embedded generic method instantiated with T = D, which fails to
// compile ("cannot use `D` as `VT[D]`").
module main

struct VT[T] {
	x T
}

type V = VT[f32]

fn (a VT[T]) interp(b VT[T], t f32) VT[T] {
	return VT[T]{a.x + (b.x - a.x) * t}
}

struct D {
	V
}

fn (a D) interp(b D, t f32) D {
	_ = b
	_ = t
	return a
}

fn generic_interp[T](a T, b T, t f32) T {
	return a.interp(b, t)
}

fn main() {
	d := D{V{1}}
	println(generic_interp(d, d, 0.5).x)
}
