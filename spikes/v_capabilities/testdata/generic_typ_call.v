// Known limit: a generic call with `f.typ` as the type argument.
struct Pos {
	x f32
}

struct Q {
	p Pos
}

fn name_of[T]() string {
	return T.name
}

fn main() {
	$for f in Q.fields {
		println(name_of[f.typ]())
	}
}
