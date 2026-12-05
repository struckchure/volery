// A C interface to bc7enc_rdo (vendor/bc7enc_rdo, Rich Geldreich, MIT or
// public domain): BC7 through bc7enc and BC1/BC3/BC4/BC5 through rgbcx, one
// 4x4 block at a time, for volery.internal.texcomp. Built by
// `v run tools/deps.vsh --texcomp`.
#include <stdint.h>
#include "bc7enc.h"
#include "rgbcx.h"

extern "C" {

void volery_bc7enc_init(void) {
	static bool done = false;
	if (!done) {
		bc7enc_compress_block_init();
		rgbcx::init();
		done = true;
	}
}

// volery_bc7enc_bc7 encodes 16 RGBA8 pixels into a 16-byte BC7 block;
// `perceptual` weights the error for sRGB colour, linear weights otherwise.
void volery_bc7enc_bc7(void* dst, const uint8_t* rgba, int perceptual, int uber_level) {
	bc7enc_compress_block_params p;
	bc7enc_compress_block_params_init(&p);
	if (!perceptual) {
		bc7enc_compress_block_params_init_linear_weights(&p);
	}
	p.m_uber_level = (uint32_t)uber_level;
	bc7enc_compress_block(dst, rgba, &p);
}

void volery_bc7enc_bc1(void* dst, const uint8_t* rgba, int level) {
	rgbcx::encode_bc1((uint32_t)level, dst, rgba, false, false);
}

void volery_bc7enc_bc3(void* dst, const uint8_t* rgba, int level) {
	rgbcx::encode_bc3((uint32_t)level, dst, rgba);
}

// BC4 reads the red channel, BC5 red and green, of RGBA8 pixels.
void volery_bc7enc_bc4(void* dst, const uint8_t* rgba) {
	rgbcx::encode_bc4(dst, rgba, 4);
}

void volery_bc7enc_bc5(void* dst, const uint8_t* rgba) {
	rgbcx::encode_bc5(dst, rgba, 0, 1, 4);
}

}
