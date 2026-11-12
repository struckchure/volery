// A generic function from another module whose type argument V infers from
// an interface-typed parameter is not instantiated when the call is the
// operand of `==` or has an argument with `!` propagation: the C calls the
// bare `geninfer__pick` / `geninfer__at` and the C compiler rejects it
// (V 0.5.2 fe88363). An `if x := f(…)` guard fails the same way. Explicit
// type arguments (`geninfer.pick[f32](…)`) or assigning the result first
// work. Found in T10a (volery.pkg.curve: `curve.sample(c, t) == none`).
module main

import geninfer

fn main() {
	b := geninfer.Box[f32]{2.5}
	ok := geninfer.pick(b, true) or { 0 } // fine: plain assignment
	println(ok)
	assert geninfer.pick(b, false) == none // not instantiated
	println(geninfer.at(b, geninfer.scaled(1)!)) // not instantiated
}
