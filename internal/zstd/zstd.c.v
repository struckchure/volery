// volery.internal.zstd: Zstandard (vendor/zstd, facebook/zstd v1.5.7, BSD,
// see its LICENSE) through its one-shot API (`lib/zstd.h`), for KTX2's
// Zstandard supercompression in `volery.pkg.image` (Bevy's `zstd` features)
// and the compressed image saver. Built by `v run tools/deps.vsh` (or
// `--zstd`) into vendor/bin/zstd/<first 8 of commit>/libzstd.a; keep the
// directory in step with `zstd_lib` in tools/deps.vsh. Only `image` may
// import this module (docs/modules.md allowlist).
module zstd

#flag -I @DIR/../../vendor/zstd/lib
#flag @DIR/../../vendor/bin/zstd/f8745da6/libzstd.a
#include <zstd.h>

fn C.ZSTD_decompress(dst voidptr, dst_capacity uint, src voidptr, compressed_size uint) uint
fn C.ZSTD_getFrameContentSize(src voidptr, src_size uint) u64
fn C.ZSTD_compress(dst voidptr, dst_capacity uint, src voidptr, src_size uint, level int) uint
fn C.ZSTD_compressBound(src_size uint) uint
fn C.ZSTD_isError(code uint) u32
fn C.ZSTD_getErrorName(code uint) &char
fn C.ZSTD_maxCLevel() int

// zstd's "unknown" and "error" frame content sizes.
const content_size_unknown = u64(-1)
const content_size_error = u64(-2)

fn check(code uint) !int {
	if C.ZSTD_isError(code) != 0 {
		return error('zstd: ${unsafe { cstring_to_vstring(C.ZSTD_getErrorName(code)) }}')
	}
	return int(code)
}

// decompress decodes one or more frames. `size_hint` is the decoded size
// when the frame header does not hold it (KTX2 records each level's).
pub fn decompress(src []u8, size_hint int) ![]u8 {
	if src.len == 0 {
		return error('zstd: empty input')
	}
	mut size := C.ZSTD_getFrameContentSize(src.data, uint(src.len))
	if size == content_size_error {
		return error('zstd: not a zstd frame')
	}
	if size == content_size_unknown {
		if size_hint <= 0 {
			return error('zstd: unknown decoded size')
		}
		size = u64(size_hint)
	}
	mut dst := []u8{len: int(size)}
	n := check(C.ZSTD_decompress(dst.data, uint(dst.len), src.data, uint(src.len)))!
	return dst[..n]
}

// compress encodes `src` as one frame at `level` (1 to max_level(); zstd's
// default is 3).
pub fn compress(src []u8, level int) ![]u8 {
	mut dst := []u8{len: int(C.ZSTD_compressBound(uint(src.len)))}
	n := check(C.ZSTD_compress(dst.data, uint(dst.len), src.data, uint(src.len), level))!
	return dst[..n]
}

// max_level returns zstd's strongest level.
pub fn max_level() int {
	return C.ZSTD_maxCLevel()
}
