// Port of bevy_pbr/src/render/rgb9e5.wesl (Bevy 0.20.1): HDR RGB in one
// u32, a 9-bit mantissa per channel and a shared 5-bit exponent.

const uint RGB9E5_EXPONENT_BITS = 5u;
const int RGB9E5_MANTISSA_BITS = 9;
const uint RGB9E5_MANTISSA_BITSU = 9u;
const int RGB9E5_EXP_BIAS = 15;
const int RGB9E5_MANTISSA_VALUES = 512;
const float MAX_RGB9E5_ = 65408.0;

int floor_log2_(float x) {
    uint f = floatBitsToUint(x);
    uint biasedexponent = (f & 0x7F800000u) >> 23u;
    return int(biasedexponent) - 127;
}

uint vec3_to_rgb9e5_(vec3 rgb_in) {
    vec3 rgb = clamp(rgb_in, vec3(0.0), vec3(MAX_RGB9E5_));
    float maxrgb = max(rgb.r, max(rgb.g, rgb.b));
    int exp_shared = max(-RGB9E5_EXP_BIAS - 1, floor_log2_(maxrgb)) + 1 + RGB9E5_EXP_BIAS;
    float denom = exp2(float(exp_shared - RGB9E5_EXP_BIAS - RGB9E5_MANTISSA_BITS));
    int maxm = int(floor(maxrgb / denom + 0.5));
    if (maxm == RGB9E5_MANTISSA_VALUES) {
        denom *= 2.0;
        exp_shared += 1;
    }
    uvec3 n = uvec3(floor(rgb / denom + 0.5));
    return (uint(exp_shared) << 27u) | (n.b << 18u) | (n.g << 9u) | n.r;
}

uint rgb9e5_extract_bits(uint value, uint offset, uint bits) {
    uint mask = (1u << bits) - 1u;
    return (value >> offset) & mask;
}

vec3 rgb9e5_to_vec3_(uint v) {
    int exponent = int(rgb9e5_extract_bits(v, 27u, RGB9E5_EXPONENT_BITS)) - RGB9E5_EXP_BIAS - RGB9E5_MANTISSA_BITS;
    float scale = exp2(float(exponent));
    return vec3(
        float(rgb9e5_extract_bits(v, 0u, RGB9E5_MANTISSA_BITSU)),
        float(rgb9e5_extract_bits(v, 9u, RGB9E5_MANTISSA_BITSU)),
        float(rgb9e5_extract_bits(v, 18u, RGB9E5_MANTISSA_BITSU))) * scale;
}
