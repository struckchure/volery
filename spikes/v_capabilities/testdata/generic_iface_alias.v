// A generic interface whose method returns a generic struct, instantiated
// with a type alias of a generic instance. V 0.5.2 fe88363 emits the struct
// once under the alias's name and once under the base type's name, and the C
// compiler rejects the assignment between them. Instantiating with the base
// type (`V2T[f32]`) compiles.
module main

struct V2T[T] {
	x T
}

type V2 = V2T[f32]

struct Seg[P] {
	p P
}

interface Gen[P] {
	make() !Seg[P]
}

struct Maker[P] {
	p P
}

fn (m Maker[P]) make() !Seg[P] {
	return Seg[P]{m.p}
}

fn run[P](g Gen[P]) P {
	s := g.make() or { panic(err) }
	return s.p
}

fn main() {
	m := Maker[V2]{V2{1}}
	println(run[V2](m).x)
}
