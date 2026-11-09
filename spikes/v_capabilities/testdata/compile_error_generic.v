// `$compile_error` inside a generic branch fires only for the instantiation
// that reaches it (D10 duplicate components, immutable components).
fn check[T]() string {
	$if T is string {
		$compile_error('volery: strings are not components')
	}
	return T.name
}

fn main() {
	println(check[int]())
	$if trigger ? {
		println(check[string]())
	}
}
