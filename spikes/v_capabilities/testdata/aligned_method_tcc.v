// A value-receiver method called on a variable of an `@[aligned]` struct.
// With `-cc tcc`, V 0.5.2 fe88363 emits `A16__first(*(*a))` (a double
// dereference of a value), which tcc rejects; V then falls back to cc.
module main

@[aligned: 16]
struct A16 {
	x f32
	y f32
	z f32
}

fn (a A16) first() f32 {
	return a.x
}

fn main() {
	a := A16{1, 2, 3}
	println(a.first())
}
