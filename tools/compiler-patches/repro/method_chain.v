// method_chain.v: a chain of 16 calls to one generic method. On stock V at
// 57c4640 the compiler's work roughly doubles with each link: 8 links take
// 0.5 s, 12 links pass an 8 GB memory cap after 16 s, and these 16 hit V's
// own 10 GiB limit. With tools/compiler-patches applied, even 40 links take
// 0.35 s and 0.14 GB. See PATCHES.md, fixes C and D.
//
//   v -o /tmp/method_chain tools/compiler-patches/repro/method_chain.v
module main

struct App {}

fn (mut a App) add[P](p P) &App {
	return a
}

struct P0 {}

struct P1 {}

struct P2 {}

struct P3 {}

struct P4 {}

struct P5 {}

struct P6 {}

struct P7 {}

struct P8 {}

struct P9 {}

struct P10 {}

struct P11 {}

struct P12 {}

struct P13 {}

struct P14 {}

struct P15 {}

fn main() {
	mut a := &App{}
	a.add(P0{}).add(P1{}).add(P2{}).add(P3{}).add(P4{}).add(P5{}).add(P6{}).add(P7{}).add(P8{}).add(P9{}).add(P10{}).add(P11{}).add(P12{}).add(P13{}).add(P14{}).add(P15{})
	println('ok')
}
