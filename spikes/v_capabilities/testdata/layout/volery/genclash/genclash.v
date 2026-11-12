// A generic iterator whose element type is the parameter `D`.
module genclash

pub struct Iter[D] {
mut:
	n int
}

pub fn make[D]() Iter[D] {
	return Iter[D]{}
}

pub fn (mut it Iter[D]) next() ?D {
	if it.n > 0 {
		return none
	}
	it.n++
	return D{}
}
