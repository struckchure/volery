// Floating-point contraction off. musl and Rust round every product and
// sum separately; clang (default -ffp-contract=on) and gcc (=fast) would
// fuse `a * b + c` into one fused multiply-add on arm64 and on amd64 with
// FMA, which changes the last bit of the polynomial evaluations and makes
// results differ between platforms and from Rust's `libm`. This is a C
// compiler flag, not a C call; it applies to the whole build.
module libm

$if !msvc {
	#flag -ffp-contract=off
}
