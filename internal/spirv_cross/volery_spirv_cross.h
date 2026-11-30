// volery_spirv_cross: the one SPIRV-Cross query its C API lacks, for
// internal/spirv_cross. Our code, compiled by `v run tools/deps.vsh
// --spirv`; SPIRV-Cross is unmodified.
#ifndef VOLERY_SPIRV_CROSS_H
#define VOLERY_SPIRV_CROSS_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

// volery_spvc_comparison_ids sets up a GLSL compiler for `words` the way
// sokol-shdc's reflection does (sokol-tools 8ddcfe3, spirvcross.cc
// `parse_reflection`: GLSL 430, plain uniforms, flattened uniform blocks,
// combined image-samplers), compiles, and writes the ids SPIRV-Cross marked
// as used for depth comparison (images and samplers) into `out`, up to
// `max`. Returns how many there are (which may exceed `max`), or -1 with
// a message in `err` (`err_len` bytes) when SPIRV-Cross throws.
int volery_spvc_comparison_ids(const uint32_t *words, size_t word_count, uint32_t *out, int max, char *err, size_t err_len);

#ifdef __cplusplus
}
#endif

#endif
