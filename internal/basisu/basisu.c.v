// volery.internal.basisu: the Basis Universal transcoder
// (vendor/basis_universal, BinomialLLC v1_60, Apache-2.0, see its LICENSE)
// through our C interface (volery_basisu.cpp), for `volery.pkg.image`'s
// `.basis` loading and UASTC KTX2 levels (Bevy's `basis-universal`
// feature). Only `image` may import this module (docs/modules.md).
//
// Everything is behind `-d volery_basis_universal`: other builds neither
// link the library nor transcode, and every function fails. The library is
// C++, built by `v run tools/deps.vsh --basis` into
// vendor/bin/basis_universal/<first 8 of commit>/libbasisu.a (keep the
// directory in step with `basisu_lib` in tools/deps.vsh).
module basisu

$if volery_basis_universal ? {
	#flag @DIR/../../vendor/bin/basis_universal/323239a6/libbasisu.a
	#flag darwin -lc++
	#flag linux -lstdc++
	#flag windows -lstdc++
}

fn C.volery_basisu_init()
fn C.volery_basisu_open(data voidptr, size u32) voidptr
fn C.volery_basisu_close(h voidptr)
fn C.volery_basisu_texture_type(h voidptr, data voidptr, size u32) int
fn C.volery_basisu_tex_format(h voidptr, data voidptr, size u32) int
fn C.volery_basisu_image_count(h voidptr, data voidptr, size u32) u32
fn C.volery_basisu_image_info(h voidptr, data voidptr, size u32, index u32, width &u32, height &u32, levels &u32) int
fn C.volery_basisu_can_transcode(target int, tex_format int) int
fn C.volery_basisu_transcode_level(h voidptr, data voidptr, size u32, image u32, level u32, target int, out voidptr, capacity u32) int
fn C.volery_basisu_uastc_slice(out voidptr, blocks_x u32, blocks_y u32, data voidptr, size u32, fmt int, has_alpha int, width u32, height u32) int

const not_built = 'Basis Universal support needs `-d volery_basis_universal` (and `v run tools/deps.vsh --basis`)'

// Target is a transcoder output format (basist::transcoder_texture_format;
// the ones Volery uploads).
pub enum Target {
	etc2_rgba = 1
	bc7_rgba  = 6
	astc_4x4  = 10
	rgba32    = 13
}

// TextureType is basist::basis_texture_type.
pub enum TextureType {
	d2
	d2_array
	cubemap_array
	video_frames
	volume
}

// BasisFormat is the file's codec (basist::basis_tex_format).
pub enum BasisFormat {
	etc1s
	uastc_4x4
}

// ImageInfo is one image of a `.basis` file.
pub struct ImageInfo {
pub:
	width  u32
	height u32
	levels u32
}

// BasisFile is an opened `.basis` file.
pub struct BasisFile {
	data []u8
mut:
	handle voidptr
pub:
	texture_type TextureType
	format       BasisFormat
	images       []ImageInfo
}

// open validates and prepares a `.basis` file.
pub fn open(data []u8) !BasisFile {
	$if volery_basis_universal ? {
		C.volery_basisu_init()
		h := C.volery_basisu_open(data.data, u32(data.len))
		if isnil(h) {
			return error('Invalid header')
		}
		mut images := []ImageInfo{}
		for i in 0 .. C.volery_basisu_image_count(h, data.data, u32(data.len)) {
			mut w, mut ht, mut l := u32(0), u32(0), u32(0)
			if C.volery_basisu_image_info(h, data.data, u32(data.len), i, &w, &ht, &l) == 0 {
				C.volery_basisu_close(h)
				return error('Failed to get image info')
			}
			images << ImageInfo{w, ht, l}
		}
		return BasisFile{
			handle:       h
			data:         data
			texture_type: unsafe { TextureType(C.volery_basisu_texture_type(h, data.data, u32(data.len))) }
			format:       unsafe { BasisFormat(C.volery_basisu_tex_format(h, data.data, u32(data.len))) }
			images:       images
		}
	} $else {
		_ = data
		return error(not_built)
	}
}

// close frees the transcoder.
pub fn (mut f BasisFile) close() {
	$if volery_basis_universal ? {
		if !isnil(f.handle) {
			C.volery_basisu_close(f.handle)
			f.handle = unsafe { nil }
		}
	}
}

// can_transcode reports whether the file's codec transcodes to `t`.
pub fn (f &BasisFile) can_transcode(t Target) bool {
	$if volery_basis_universal ? {
		return C.volery_basisu_can_transcode(int(t), int(f.format)) != 0
	} $else {
		return false
	}
}

fn output_size(t Target, w u32, h u32) (int, u32) {
	if t == .rgba32 {
		return int(w * h * 4), w * h
	}
	blocks := ((w + 3) / 4) * ((h + 3) / 4)
	return int(blocks * 16), blocks
}

// transcode_level transcodes level `level` of image `image` to `t`.
pub fn (f &BasisFile) transcode_level(image u32, level u32, t Target) ![]u8 {
	$if volery_basis_universal ? {
		info := f.images[image] or { return error('no image ${image}') }
		w := if info.width >> level > 0 { info.width >> level } else { u32(1) }
		h := if info.height >> level > 0 { info.height >> level } else { u32(1) }
		size, capacity := output_size(t, w, h)
		mut out := []u8{len: size}
		if C.volery_basisu_transcode_level(f.handle, f.data.data, u32(f.data.len), image,
			level, int(t), out.data, capacity) == 0 {
			return error('Failed to transcode mip level ${level}')
		}
		return out
	} $else {
		_ = image
		_ = level
		_ = t
		return error(not_built)
	}
}

// transcode_uastc_slice transcodes one UASTC 4×4 slice of `w` × `h` pixels
// (Bevy's `LowLevelUastcTranscoder::transcode_slice`).
pub fn transcode_uastc_slice(data []u8, w u32, h u32, t Target, has_alpha bool) ![]u8 {
	$if volery_basis_universal ? {
		C.volery_basisu_init()
		fmt := match t {
			.astc_4x4 { 0 }
			.bc7_rgba { 1 }
			.etc2_rgba { 2 }
			.rgba32 { 3 }
		}
		size, _ := output_size(t, w, h)
		mut out := []u8{len: size}
		if C.volery_basisu_uastc_slice(out.data, (w + 3) / 4, (h + 3) / 4, data.data, u32(data.len),
			fmt, if has_alpha { 1 } else { 0 }, w, h) == 0 {
			return error('Failed to transcode UASTC slice to ${t}')
		}
		return out
	} $else {
		_ = data
		_ = w
		_ = h
		_ = t
		_ = has_alpha
		return error(not_built)
	}
}
