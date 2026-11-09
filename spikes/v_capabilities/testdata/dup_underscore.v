// spec.md's repeated `_` filter fields do not compile.
struct A {}

struct F {
	_ A
	_ A
}

fn main() {
	println(F{})
}
