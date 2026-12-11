// volery.internal.tinyexr: OpenEXR loading and saving through tinyexr
// (vendor/tinyexr v3.4.0, BSD-3, see its LICENSE) for `volery.pkg.image`'s
// `ExrTextureLoader` (Bevy's `exr` feature). Only `image` may import this
// module (docs/modules.md allowlist).
//
// Everything is behind `-d volery_exr`: other builds neither include the
// header nor link the library, and every function fails. The library is
// C++, built by `v run tools/deps.vsh --exr` into
// vendor/bin/tinyexr/<first 8 of commit>/libtinyexr.a (keep the directory
// in step with `tinyexr_lib` in tools/deps.vsh).
module tinyexr

$if volery_exr ? {
	#flag -I @DIR/../../vendor/tinyexr
	#flag @DIR/../../vendor/bin/tinyexr/9b565f64/libtinyexr.a
	#flag darwin -lc++
	#flag linux -lstdc++
	#flag windows -lstdc++
	#include <tinyexr.h>
}

fn C.LoadEXRFromMemory(out_rgba &&f32, width &int, height &int, memory &u8, size uint, err &&char) int
fn C.SaveEXRToMemory(data &f32, width int, height int, components int, save_as_fp16 int, buffer &&u8, err &&char) int
fn C.FreeEXRErrorMessage(msg &char)
fn C.free(ptr voidptr)

const not_built = 'EXR support needs `-d volery_exr` (and `v run tools/deps.vsh --exr`)'

fn take_error(e &char) string {
	if isnil(e) {
		return 'unknown error'
	}
	msg := unsafe { cstring_to_vstring(e) }
	C.FreeEXRErrorMessage(e)
	return msg
}

// load decodes an EXR file to RGBA f32 pixels, row by row (an image without
// alpha gets 1).
pub fn load(bytes []u8) !(int, int, []f32) {
	$if volery_exr ? {
		mut rgba := &f32(unsafe { nil })
		mut w := 0
		mut h := 0
		mut e := &char(unsafe { nil })
		if C.LoadEXRFromMemory(&rgba, &w, &h, bytes.data, uint(bytes.len), &e) != 0 {
			return error('exr: ${take_error(e)}')
		}
		mut out := []f32{len: w * h * 4}
		unsafe {
			vmemcpy(out.data, rgba, out.len * 4)
		}
		C.free(rgba)
		return w, h, out
	} $else {
		_ = bytes
		return error(not_built)
	}
}

// save encodes RGBA f32 pixels as an EXR file, as half floats when
// `as_fp16`.
pub fn save(rgba []f32, width int, height int, as_fp16 bool) ![]u8 {
	$if volery_exr ? {
		if rgba.len != width * height * 4 {
			return error('exr: ${rgba.len} floats for a ${width}×${height} RGBA image')
		}
		mut buf := &u8(unsafe { nil })
		mut e := &char(unsafe { nil })
		n := C.SaveEXRToMemory(rgba.data, width, height, 4, if as_fp16 { 1 } else { 0 },
			&buf, &e)
		if n <= 0 {
			return error('exr: ${take_error(e)}')
		}
		out := unsafe { buf.vbytes(n) }.clone()
		C.free(buf)
		return out
	} $else {
		_ = rgba
		_ = width
		_ = height
		_ = as_fp16
		return error(not_built)
	}
}
