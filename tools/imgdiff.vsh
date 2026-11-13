#!/usr/bin/env -S v run

// imgdiff.vsh compares a screenshot with its reference image (spec §3.8):
//
//   v run tools/imgdiff.vsh <reference.png> <actual.png> [--tolerance N] [--max-share F]
//
// A pixel differs when any RGBA channel differs by more than `tolerance`
// (0–255, default 2). The images match when the share of differing pixels
// is at most `max-share` (default 0.001, 0.1 %). Backends set their own
// values in CI. Exits 0 on a match, 1 on a mismatch, 2 on bad input.
import os
import image.decoders.png

fn load(path string) !([]u8, int, int) {
	d := png.decode(os.read_bytes(path)!)!
	return d.rgba, d.width, d.height
}

fn main() {
	mut args := os.args[1..].clone()
	mut tolerance := 2
	mut max_share := 0.001
	mut files := []string{}
	mut i := 0
	for i < args.len {
		match args[i] {
			'--tolerance' {
				tolerance = args[i + 1].int()
				i += 2
			}
			'--max-share' {
				max_share = args[i + 1].f64()
				i += 2
			}
			else {
				files << args[i]
				i++
			}
		}
	}
	if files.len != 2 {
		eprintln('usage: v run tools/imgdiff.vsh <reference.png> <actual.png> [--tolerance N] [--max-share F]')
		exit(2)
	}
	a, aw, ah := load(files[0]) or {
		eprintln('imgdiff: ${files[0]}: ${err}')
		exit(2)
	}
	b, bw, bh := load(files[1]) or {
		eprintln('imgdiff: ${files[1]}: ${err}')
		exit(2)
	}
	if aw != bw || ah != bh {
		println('FAIL size ${bw}x${bh}, reference ${aw}x${ah}')
		exit(1)
	}
	mut differing := 0
	mut max_delta := 0
	for p := 0; p < a.len; p += 4 {
		mut d := 0
		for c in 0 .. 4 {
			x := int(a[p + c]) - int(b[p + c])
			ad := if x < 0 { -x } else { x }
			if ad > d {
				d = ad
			}
		}
		if d > max_delta {
			max_delta = d
		}
		if d > tolerance {
			differing++
		}
	}
	pixels := aw * ah
	share := f64(differing) / f64(pixels)
	if share > max_share {
		println('FAIL ${differing}/${pixels} pixels differ (${share * 100:.3f} %, limit ${max_share * 100:.3f} %), max channel delta ${max_delta}')
		exit(1)
	}
	println('OK ${differing}/${pixels} pixels differ, max channel delta ${max_delta}')
}
