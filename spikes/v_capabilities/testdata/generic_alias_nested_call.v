// A generic call whose argument is another generic call's result, with an
// alias of a generic instance as the type argument. V 0.5.2 fe88363 types
// the variable with the base type's C name (`Seg_V2T_f32`) while the method
// is generated for the alias's (`Seg_V2`), and the C compiler rejects the
// call. Binding the inner result to a variable first, or using the base type
// throughout, compiles.
module main

struct V2T[T] {
	x T
}

type V2 = V2T[f32]

struct Seg[P] {
	coeff [4]P
}

fn quad[P](a P) [4]P {
	mut out := [4]P{}
	out[0] = a
	return out
}

fn seg[P](p [4]P) Seg[P] {
	return Seg[P]{
		coeff: p
	}
}

fn (s Seg[P]) first() P {
	return s.coeff[0]
}

fn main() {
	s := seg(quad(V2{1}))
	println(s.first().x)
}
