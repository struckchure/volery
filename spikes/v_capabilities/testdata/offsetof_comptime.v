// Known limit: `__offsetof` does not accept a comptime field name.
struct Item {
	a int
	b int
}

fn main() {
	$for f in Item.fields {
		println(__offsetof(Item, $(f.name)))
	}
}
