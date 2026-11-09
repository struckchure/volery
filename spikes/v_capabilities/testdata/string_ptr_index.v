// Known bug on the pinned V: indexing a `&string` pointer generates C that
// treats the element as a byte.
fn main() {
	unsafe {
		p := &string(malloc(4 * int(sizeof(string))))
		p[0] = 'a'
		assert p[0] == 'a'
		println(p[0])
	}
}
