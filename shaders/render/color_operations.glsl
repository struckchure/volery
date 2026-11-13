// Port of the conversions of bevy_render/src/color_operations.wesl (Bevy
// 0.20.1) that Phase 5 uses (blit compositing). The okhsl / hsv / mixing
// functions are ported with the phases that need them.

// https://en.wikipedia.org/wiki/SRGB
float gamma(float value) {
    if (value <= 0.0) {
        return value;
    }
    if (value <= 0.04045) {
        return value / 12.92;
    } else {
        return pow((value + 0.055) / 1.055, 2.4);
    }
}

float inverse_gamma(float value) {
    if (value <= 0.0) {
        return value;
    }
    if (value <= 0.0031308) {
        return value * 12.92;
    } else {
        return 1.055 * pow(value, 1.0 / 2.4) - 0.055;
    }
}

vec3 srgb_to_linear_rgb(vec3 color) {
    return vec3(gamma(color.x), gamma(color.y), gamma(color.z));
}

vec3 linear_rgb_to_srgb(vec3 color) {
    return vec3(inverse_gamma(color.x), inverse_gamma(color.y), inverse_gamma(color.z));
}

vec3 linear_to_srgb(vec3 color) {
    return linear_rgb_to_srgb(color);
}

vec3 srgb_to_linear(vec3 color) {
    return srgb_to_linear_rgb(color);
}

vec3 oklab_to_linear_rgb(vec3 c) {
    float l_ = c.x + 0.39633778 * c.y + 0.21580376 * c.z;
    float m_ = c.x - 0.105561346 * c.y - 0.06385417 * c.z;
    float s_ = c.x - 0.08948418 * c.y - 1.2914855 * c.z;
    float l = l_ * l_ * l_;
    float m = m_ * m_ * m_;
    float s = s_ * s_ * s_;
    return vec3(
        4.0767417 * l - 3.3077116 * m + 0.23096994 * s,
        -1.268438 * l + 2.6097574 * m - 0.34131938 * s,
        -0.0041960863 * l - 0.7034186 * m + 1.7076147 * s);
}

vec3 linear_rgb_to_oklab(vec3 c) {
    float l_ = pow(c.x * 0.4122214708 + c.y * 0.5363325363 + c.z * 0.0514459929, 1.0 / 3.0);
    float m_ = pow(c.x * 0.2119034982 + c.y * 0.6806995451 + c.z * 0.1073969566, 1.0 / 3.0);
    float s_ = pow(c.x * 0.0883024619 + c.y * 0.2817188376 + c.z * 0.6299787005, 1.0 / 3.0);
    return vec3(
        0.2104542553 * l_ + 0.7936177850 * m_ - 0.0040720468 * s_,
        1.9779984951 * l_ - 2.4285922050 * m_ + 0.4505937099 * s_,
        0.0259040371 * l_ + 0.7827717662 * m_ - 0.8086757660 * s_);
}
