// A C interface to the Basis Universal transcoder (vendor/basis_universal,
// BinomialLLC v1_60, Apache-2.0) for volery.internal.basisu: `.basis` files
// through basisu_transcoder, and UASTC slices of KTX2 files (whose container
// Volery reads itself) through the low-level UASTC transcoder. Built with
// KTX2 support off by `v run tools/deps.vsh --basis`.
#include "basisu_transcoder.h"

using namespace basist;

extern "C" {

void volery_basisu_init(void) {
	static bool done = false;
	if (!done) {
		basisu_transcoder_init();
		done = true;
	}
}

// volery_basisu_open validates a .basis file and prepares it for
// transcoding; NULL when it is not a valid file.
void* volery_basisu_open(const void* data, uint32_t size) {
	basisu_transcoder* t = new basisu_transcoder();
	if (!t->validate_header(data, size) || !t->start_transcoding(data, size)) {
		delete t;
		return nullptr;
	}
	return t;
}

void volery_basisu_close(void* h) {
	delete static_cast<basisu_transcoder*>(h);
}

int volery_basisu_texture_type(void* h, const void* data, uint32_t size) {
	return (int)static_cast<basisu_transcoder*>(h)->get_texture_type(data, size);
}

int volery_basisu_tex_format(void* h, const void* data, uint32_t size) {
	return (int)static_cast<basisu_transcoder*>(h)->get_basis_tex_format(data, size);
}

uint32_t volery_basisu_image_count(void* h, const void* data, uint32_t size) {
	return static_cast<basisu_transcoder*>(h)->get_total_images(data, size);
}

// volery_basisu_image_info writes image `index`'s size and level count.
int volery_basisu_image_info(void* h, const void* data, uint32_t size, uint32_t index,
	uint32_t* width, uint32_t* height, uint32_t* levels) {
	basisu_image_info info;
	if (!static_cast<basisu_transcoder*>(h)->get_image_info(data, size, info, index)) {
		return 0;
	}
	*width = info.m_orig_width;
	*height = info.m_orig_height;
	*levels = info.m_total_levels;
	return 1;
}

int volery_basisu_can_transcode(int target, int tex_format) {
	return basis_is_format_supported((transcoder_texture_format)target, (basis_tex_format)tex_format);
}

// volery_basisu_transcode_level transcodes one level of one image to
// `target` (a transcoder_texture_format) into `out`, which holds `capacity`
// blocks (or pixels for uncompressed targets).
int volery_basisu_transcode_level(void* h, const void* data, uint32_t size, uint32_t image,
	uint32_t level, int target, void* out, uint32_t capacity) {
	return static_cast<basisu_transcoder*>(h)->transcode_image_level(data, size, image, level, out,
		capacity, (transcoder_texture_format)target, cDecodeFlagsHighQuality);
}

// Block formats of volery_basisu_uastc_slice.
enum { VOLERY_UASTC_ASTC_4X4 = 0, VOLERY_UASTC_BC7 = 1, VOLERY_UASTC_ETC2_RGBA = 2, VOLERY_UASTC_RGBA32 = 3 };

// volery_basisu_uastc_slice transcodes one UASTC 4x4 slice (a KTX2 level's
// layer or face) to `fmt` (Bevy's LowLevelUastcTranscoder::transcode_slice).
int volery_basisu_uastc_slice(void* out, uint32_t blocks_x, uint32_t blocks_y, const void* data,
	uint32_t size, int fmt, int has_alpha, uint32_t width, uint32_t height) {
	block_format bf;
	uint32_t stride;
	switch (fmt) {
	case VOLERY_UASTC_ASTC_4X4: bf = block_format::cASTC_4x4; stride = 16; break;
	case VOLERY_UASTC_BC7: bf = block_format::cBC7; stride = 16; break;
	case VOLERY_UASTC_ETC2_RGBA: bf = block_format::cETC2_RGBA; stride = 16; break;
	default: bf = block_format::cRGBA32; stride = 4; break;
	}
	basisu_lowlevel_uastc_ldr_4x4_transcoder t;
	return t.transcode_slice(out, blocks_x, blocks_y, (const uint8_t*)data, size, bf, stride, false,
		has_alpha != 0, width, height, 0, nullptr, 0, -1, -1, cDecodeFlagsHighQuality);
}

}
