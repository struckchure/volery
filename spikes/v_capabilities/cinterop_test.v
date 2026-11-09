// C interop used by the sokol and SDL3 bindings (D3, D2): V declares only
// the C struct fields it uses and the real header supplies the layout.
#include "@DIR/testdata/cstruct.h"

@[typedef]
struct C.cap_inner {
	a int
}

@[typedef]
struct C.cap_desc {
	x     int
	items [4]C.cap_inner
}

fn C.cap_sum(d &C.cap_desc) int

fn test_partial_struct_declaration() {
	mut d := C.cap_desc{
		x: 1
	}
	for i in 0 .. 4 {
		d.items[i].a = 10 * (i + 1)
	}
	// Undeclared fields are zero-initialised by the C compiler.
	assert C.cap_sum(&d) == 1 + 10 + 20 + 30 + 40
}

fn test_layout_comes_from_header() {
	// The header's struct is larger than the fields V knows about.
	assert sizeof(C.cap_desc) > sizeof(int) + 4 * sizeof(int)
	assert sizeof(C.cap_inner) == 16
}

fn test_c_enum_constants() {
	assert int(C.CAP_COLOR_RED) == 7
	assert int(C.CAP_COLOR_BLUE) == 9
}
