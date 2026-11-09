// An undeclared struct attribute is a warning, so `-W` rejects it.
@[NotDeclared]
struct X {
	a int
}

fn main() {
	println(X{}.a)
}
