// volery.internal.wuffs: image decoding with Wuffs (vendor/wuffs, Google's
// memory-safe decoders, which publish benchmarks against libpng,
// libjpeg-turbo and stb_image). Only `image` may import this module
// (docs/modules.md allowlist).
//
// The C side is volery_wuffs.c, compiled with -O2 by `v run tools/deps.vsh`
// into vendor/bin/wuffs/<commit>/ (vendor/README.md), so decoding is fast in
// debug builds too and the 3.7 MB Wuffs source is not recompiled with every
// program. Keep the directory in step with `wuffs_commit` in tools/deps.vsh.
module wuffs

#flag -I @DIR
#flag @DIR/../../vendor/bin/wuffs/60ff5c2f/volery_wuffs.o

#include "volery_wuffs.h"

@[typedef]
struct C.volery_wuffs_image {
	width  u32
	height u32
	rgba   &u8
	error  &char
}

fn C.volery_wuffs_decode(format i32, data &u8, len uint) C.volery_wuffs_image
fn C.volery_wuffs_free(rgba &u8)

// Format is an image format Wuffs decodes here.
pub enum Format {
	png  = 1
	jpeg = 2
	bmp  = 3
	tga  = 4
	qoi  = 5
}

// Decoded is RGBA8 pixels, not premultiplied, rows top to bottom.
pub struct Decoded {
pub:
	width  int
	height int
	rgba   []u8
}

// decode decodes the first frame of `b`.
pub fn decode(format Format, b []u8) !Decoded {
	if b.len == 0 {
		return error('${format}: no data')
	}
	r := C.volery_wuffs_decode(i32(format), b.data, uint(b.len))
	if isnil(r.rgba) {
		return error('${format}: ' + unsafe { cstring_to_vstring(r.error) })
	}
	n := int(r.width) * int(r.height) * 4
	mut rgba := []u8{len: n}
	unsafe { vmemcpy(rgba.data, r.rgba, n) }
	C.volery_wuffs_free(r.rgba)
	return Decoded{int(r.width), int(r.height), rgba}
}
