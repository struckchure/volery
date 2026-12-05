// A C interface to astc-encoder (vendor/astc-encoder, Arm, Apache-2.0):
// one RGBA8 surface to ASTC blocks, for volery.internal.texcomp. Built with
// no SIMD (portable) by `v run tools/deps.vsh --texcomp`.
#include <stdint.h>
#include <stddef.h>
#include "astcenc.h"

extern "C" {

// volery_astcenc_compress encodes a `width` x `height` RGBA8 surface into
// `block_x` x `block_y` ASTC blocks at `out` (`out_len` bytes). `srgb`
// selects the LDR sRGB profile; `normal_map` Bevy's normal-map usage (the
// BC5-compatible RG swizzle). Returns 0 or an error string.
const char* volery_astcenc_compress(const uint8_t* rgba, unsigned width, unsigned height,
	unsigned block_x, unsigned block_y, int srgb, int normal_map, uint8_t* out, size_t out_len) {
	astcenc_config config;
	unsigned flags = normal_map ? ASTCENC_FLG_MAP_NORMAL : 0;
	astcenc_profile profile = srgb ? ASTCENC_PRF_LDR_SRGB : ASTCENC_PRF_LDR;
	astcenc_error e = astcenc_config_init(profile, block_x, block_y, 1, ASTCENC_PRE_MEDIUM, flags, &config);
	if (e != ASTCENC_SUCCESS) {
		return astcenc_get_error_string(e);
	}
	astcenc_context* ctx = nullptr;
	e = astcenc_context_alloc(&config, 1, &ctx, nullptr);
	if (e != ASTCENC_SUCCESS) {
		return astcenc_get_error_string(e);
	}
	void* slices[1] = { (void*)rgba };
	astcenc_image image;
	image.dim_x = width;
	image.dim_y = height;
	image.dim_z = 1;
	image.data_type = ASTCENC_TYPE_U8;
	image.data = slices;
	astcenc_swizzle swizzle = { ASTCENC_SWZ_R, ASTCENC_SWZ_G, ASTCENC_SWZ_B, ASTCENC_SWZ_A };
	if (normal_map) {
		swizzle = { ASTCENC_SWZ_R, ASTCENC_SWZ_R, ASTCENC_SWZ_R, ASTCENC_SWZ_G };
	}
	e = astcenc_compress_image(ctx, &image, &swizzle, out, out_len, 0);
	astcenc_context_free(ctx);
	return e == ASTCENC_SUCCESS ? nullptr : astcenc_get_error_string(e);
}

}
