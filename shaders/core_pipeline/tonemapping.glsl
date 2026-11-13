// Port of bevy_core_pipeline/src/tonemapping/tonemapping.wesl (Bevy
// 0.20.1): the tonemapping operators, colour grading and the deband
// dither. Defs, as in Bevy: one `TONEMAP_METHOD_*` (LINEAR, REINHARD,
// REINHARD_LUMINANCE, ACES_FITTED, AGX, SOMEWHAT_BORING_DISPLAY_TRANSFORM,
// TONY_MC_MAPFACE, BLENDER_FILMIC, PBR_NEUTRAL), and HUE_ROTATE,
// WHITE_BALANCE, SECTIONAL_COLOR_GRADING to switch colour-grading steps
// on. The LUT methods (AGX, TONY_MC_MAPFACE, BLENDER_FILMIC) bind the LUT
// from core_pipeline::lut_bindings; the others declare no LUT.
//
// Bevy passes `view.color_grading` (a struct) to `tone_mapping`; Volery's
// View block holds its fields inlined (render/view.glsl), so
// `view_color_grading()` rebuilds the struct.
//
// WGSL → GLSL: `select(f, t, c)` is `mix(f, t, c)` with a bvec,
// `saturate` is `clamp(x, 0.0, 1.0)`, and WGSL's float `%` (truncating) is
// spelled out. Locals named like functions (`gamma`, `saturation`) are
// renamed: GLSL has one namespace for both.

import render::view::View;
import render::color_operations::{hsv_to_rgb, rgb_to_hsv};
import render::maths::{PI_2, powsafe};
@if(TONEMAP_METHOD_AGX || TONEMAP_METHOD_TONY_MC_MAPFACE || TONEMAP_METHOD_BLENDER_FILMIC) import core_pipeline::lut_bindings::{dt_lut_texture, dt_lut_sampler};

// Bevy's `ColorGradingUniform` (bevy_render::view::ColorGrading in WGSL).
struct ColorGrading {
    mat3 balance;
    vec3 saturation;
    vec3 contrast;
    vec3 gamma;
    vec3 gain;
    vec3 lift;
    vec2 midtone_range;
    float exposure;
    float hue;
    float post_saturation;
};

// view_color_grading returns the view's colour grading (`view.color_grading`
// in Bevy).
ColorGrading view_color_grading() {
    ColorGrading g;
    g.balance = view.color_grading_balance;
    g.saturation = view.color_grading_saturation;
    g.contrast = view.color_grading_contrast;
    g.gamma = view.color_grading_gamma;
    g.gain = view.color_grading_gain;
    g.lift = view.color_grading_lift;
    g.midtone_range = view.color_grading_midtone_range;
    g.exposure = view.color_grading_exposure;
    g.hue = view.color_grading_hue;
    g.post_saturation = view.color_grading_post_saturation;
    return g;
}

// Half the size of the crossfade region between shadows and midtones and
// between midtones and highlights. This value, 0.1, corresponds to 10% of
// the gamut on either side of the cutoff point.
const float LEVEL_MARGIN = 0.1;

// The inverse reciprocal of twice the above, used when scaling the midtone
// region.
const float LEVEL_MARGIN_DIV = 0.5 / LEVEL_MARGIN;

vec3 sample_current_lut(vec3 p) {
    // Don't include code that will try to sample from LUTs if tonemap
    // method doesn't require it. Allows this file to be imported without
    // necessarily needing the lut texture bindings.
@if(TONEMAP_METHOD_AGX || TONEMAP_METHOD_TONY_MC_MAPFACE || TONEMAP_METHOD_BLENDER_FILMIC)
    return textureLod(sampler3D(dt_lut_texture, dt_lut_sampler), p, 0.0).rgb;
@else
    return vec3(1.0, 0.0, 1.0);
}

// --------------------------------------
// --- SomewhatBoringDisplayTransform ---
// --------------------------------------
// By Tomasz Stachowiak

vec3 rgb_to_ycbcr(vec3 col) {
    mat3 m = mat3(
        0.2126, 0.7152, 0.0722,
        -0.1146, -0.3854, 0.5,
        0.5, -0.4542, -0.0458);
    return col * m;
}

float tonemap_curve(float v) {
    return 1.0 - exp(-v);
}

vec3 tonemap_curve3_(vec3 v) {
    return vec3(tonemap_curve(v.r), tonemap_curve(v.g), tonemap_curve(v.b));
}

/// luminance coefficients from Rec. 709.
/// https://en.wikipedia.org/wiki/Rec._709
float tonemapping_luminance(vec3 v) {
    return dot(v, vec3(0.2126, 0.7152, 0.0722));
}

vec3 somewhat_boring_display_transform(vec3 col) {
    vec3 boring_color = col;
    vec3 ycbcr = rgb_to_ycbcr(boring_color);

    float bt = tonemap_curve(length(ycbcr.yz) * 2.4);
    float desat = max((bt - 0.7) * 0.8, 0.0);
    desat *= desat;

    vec3 desat_col = mix(boring_color.rgb, ycbcr.xxx, desat);

    float tm_luma = tonemap_curve(ycbcr.x);
    vec3 tm0 = boring_color.rgb * max(0.0, tm_luma / max(1e-5, tonemapping_luminance(boring_color.rgb)));
    float final_mult = 0.97;
    vec3 tm1 = tonemap_curve3_(desat_col);

    boring_color = mix(tm0, tm1, bt * bt);

    return boring_color * final_mult;
}

// ------------------------------------------
// ------------- Tony McMapface -------------
// ------------------------------------------
// By Tomasz Stachowiak
// https://github.com/h3r2tic/tony-mc-mapface

const float TONY_MC_MAPFACE_LUT_DIMS = 48.0;

vec3 sample_tony_mc_mapface_lut(vec3 stimulus) {
    vec3 uv = (stimulus / (stimulus + 1.0)) * ((TONY_MC_MAPFACE_LUT_DIMS - 1.0) / TONY_MC_MAPFACE_LUT_DIMS) + 0.5 / TONY_MC_MAPFACE_LUT_DIMS;
    return sample_current_lut(clamp(uv, 0.0, 1.0)).rgb;
}

// ---------------------------------
// ---------- ACES Fitted ----------
// ---------------------------------

// Same base implementation that Godot 4.0 uses for Tonemap ACES.

// https://github.com/TheRealMJP/BakingLab/blob/master/BakingLab/ACES.hlsl

// The code in this file was originally written by Stephen Hill
// (@self_shadow), who deserves all credit for coming up with this fit and
// implementing it. Buy him a beer next time you see him. :)

vec3 RRTAndODTFit(vec3 v) {
    vec3 a = v * (v + 0.0245786) - 0.000090537;
    vec3 b = v * (0.983729 * v + 0.4329510) + 0.238081;
    return a / b;
}

vec3 ACESFitted(vec3 color) {
    vec3 fitted_color = color;

    // sRGB => XYZ => D65_2_D60 => AP1 => RRT_SAT
    mat3 rgb_to_rrt = mat3(
        vec3(0.59719, 0.35458, 0.04823),
        vec3(0.07600, 0.90834, 0.01566),
        vec3(0.02840, 0.13383, 0.83777));

    // ODT_SAT => XYZ => D60_2_D65 => sRGB
    mat3 odt_to_rgb = mat3(
        vec3(1.60475, -0.53108, -0.07367),
        vec3(-0.10208, 1.10813, -0.00605),
        vec3(-0.00327, -0.07276, 1.07602));

    fitted_color *= rgb_to_rrt;

    // Apply RRT and ODT
    fitted_color = RRTAndODTFit(fitted_color);

    fitted_color *= odt_to_rgb;

    // Clamp to [0, 1]
    fitted_color = clamp(fitted_color, 0.0, 1.0);

    return fitted_color;
}

// -------------------------------
// ------------- AgX -------------
// -------------------------------
// By Troy Sobotka
// https://github.com/MrLixm/AgXc
// https://github.com/sobotka/AgX

// Increase color saturation of the given color data.
// :param color: expected sRGB primaries input
// :param saturationAmount: expected 0-1 range with 1=neutral, 0=no saturation.
// -- ref[2] [4]
vec3 saturation(vec3 color, float saturationAmount) {
    float luma = tonemapping_luminance(color);
    return mix(vec3(luma), color, vec3(saturationAmount));
}

// Output log domain encoded data.
// Similar to OCIO lg2 AllocationTransform.
// ref[0]
vec3 convertOpenDomainToNormalizedLog2_(vec3 color, float minimum_ev, float maximum_ev) {
    float in_midgray = 0.18;

    // remove negative before log transform
    vec3 normalized_color = max(vec3(0.0), color);
    // avoid infinite issue with log -- ref[1]
    normalized_color = mix(normalized_color, 0.00001525878 + normalized_color, lessThan(normalized_color, vec3(0.00003051757)));
    normalized_color = clamp(
        log2(normalized_color / in_midgray),
        vec3(minimum_ev),
        vec3(maximum_ev));
    float total_exposure = maximum_ev - minimum_ev;

    return (normalized_color - minimum_ev) / total_exposure;
}

// Inverse of above
vec3 convertNormalizedLog2ToOpenDomain(vec3 color, float minimum_ev, float maximum_ev) {
    vec3 open_color = color;
    float in_midgray = 0.18;
    float total_exposure = maximum_ev - minimum_ev;

    open_color = (open_color * total_exposure) + minimum_ev;
    open_color = pow(vec3(2.0), open_color);
    open_color = open_color * in_midgray;

    return open_color;
}

// =================
//  Main processes
// =================

// Prepare the data for display encoding. Converted to log domain.
vec3 applyAgXLog(vec3 Image) {
    vec3 prepared_image = max(vec3(0.0), Image); // clamp negatives
    float r = dot(prepared_image, vec3(0.84247906, 0.0784336, 0.07922375));
    float g = dot(prepared_image, vec3(0.04232824, 0.87846864, 0.07916613));
    float b = dot(prepared_image, vec3(0.04237565, 0.0784336, 0.87914297));
    prepared_image = vec3(r, g, b);

    prepared_image = convertOpenDomainToNormalizedLog2_(prepared_image, -10.0, 6.5);

    prepared_image = clamp(prepared_image, vec3(0.0), vec3(1.0));
    return prepared_image;
}

vec3 applyLUT3D(vec3 Image, float block_size) {
    return sample_current_lut(Image * ((block_size - 1.0) / block_size) + 0.5 / block_size).rgb;
}

// -------------------------
// -------------------------
// -------------------------

vec3 sample_blender_filmic_lut(vec3 stimulus) {
    float block_size = 64.0;
    vec3 normalized = clamp(convertOpenDomainToNormalizedLog2_(stimulus, -11.0, 12.0), 0.0, 1.0);
    return applyLUT3D(normalized, block_size);
}

/// from https://64.github.io/tonemapping/
/// reinhard on RGB oversaturates colors
vec3 tonemapping_reinhard(vec3 color) {
    return color / (1.0 + color);
}

vec3 tonemapping_change_luminance(vec3 c_in, float l_out) {
    float l_in = tonemapping_luminance(c_in);
    return c_in * (l_out / l_in);
}

vec3 tonemapping_reinhard_luminance(vec3 color) {
    float l_old = tonemapping_luminance(color);
    float l_new = l_old / (1.0 + l_old);
    return tonemapping_change_luminance(color, l_new);
}

vec3 rgb_to_srgb_simple(vec3 color) {
    return pow(color, vec3(1.0 / 2.2));
}

/// PBR Neutral tone mapping
/// https://github.com/KhronosGroup/ToneMapping/blob/main/PBR_Neutral/pbrNeutral.glsl
/// Adapted under Apache 2.0, per https://github.com/KhronosGroup/ToneMapping/tree/main/LICENSES
vec3 tonemapping_pbr_neutral(vec3 color_in) {
    // Parameter controlling when highlight compression starts
    // (`K_s` in specification)
    const float start_compression = 0.8 - 0.04;

    // Parameter controlling the speed of desaturation
    // (`K-d` in specification)
    const float desaturation = 0.15;

    // `x` in the specification equation
    float min_channel = min(color_in.r, min(color_in.g, color_in.b));

    // The amount that the "toe" adjustment reduces the color
    // `f` in the specification equation
    float offset = min_channel < 0.08 ? min_channel - 6.25 * min_channel * min_channel : 0.04;

    // The original color, minus the "toe" reduction
    // `c_in - f` in the specification equation
    vec3 offset_color = color_in - offset;

    // Maximum of all offset color channels
    // `p` in the specification equation
    float max_channel = max(offset_color.r, max(offset_color.g, offset_color.b));
    if (max_channel < start_compression) {
        // "toe" at the low-end; or uncompressed, offset color for most of the range
        return offset_color;
    }

    // This doesn't exist in the specification equation. It is part of
    // optimizing the math for computation.
    float d = 1.0 - start_compression;

    // Maximum color channel, scaled to asymptotically approach 1.0
    float new_max_channel = 1.0 - d * d / (max_channel + d - start_compression);

    // Full color, from offset color, with the same scale applied as `new_max_channel`
    // `p_n` in the specification equation
    vec3 color = offset_color * (new_max_channel / max_channel);

    // Amount to desaturate, used as the blend factor when mixing between
    // full color and desaturated.
    float g = 1.0 - 1.0 / (desaturation * (max_channel - new_max_channel) + 1.0);
    return mix(color, vec3(new_max_channel), g);
}

/// Source: Advanced VR Rendering, GDC 2015, Alex Vlachos, Valve, Slide 49
/// https://media.steampowered.com/apps/valve/2015/Alex_Vlachos_Advanced_VR_Rendering_GDC2015.pdf
vec3 screen_space_dither(vec2 frag_coord) {
    vec3 dither = vec3(dot(vec2(171.0, 231.0), frag_coord));
    dither = fract(dither.rgb / vec3(103.0, 71.0, 97.0));
    return (dither - 0.5) / 255.0;
}

/// Performs the "sectional" color grading: i.e. the color grading that
/// applies individually to shadows, midtones, and highlights.
vec3 sectional_color_grading(vec3 in_color, ColorGrading color_grading) {
    vec3 color = in_color;

    // Determine whether the color is a shadow, midtone, or highlight.
    // Colors close to the edges are considered a mix of both, to avoid
    // sharp discontinuities. The formulas are taken from Blender's
    // compositor.

    float level = (color.r + color.g + color.b) / 3.0;

    // Determine whether this color is a shadow, midtone, or highlight. If
    // close to the cutoff points, blend between the two to avoid sharp
    // color discontinuities.
    vec3 levels = vec3(0.0);
    vec2 midtone_range = color_grading.midtone_range;
    if (level < midtone_range.x - LEVEL_MARGIN) {
        levels.x = 1.0;
    } else if (level < midtone_range.x + LEVEL_MARGIN) {
        levels.y = ((level - midtone_range.x) * LEVEL_MARGIN_DIV) + 0.5;
        levels.z = 1.0 - levels.y;
    } else if (level < midtone_range.y - LEVEL_MARGIN) {
        levels.y = 1.0;
    } else if (level < midtone_range.y + LEVEL_MARGIN) {
        levels.z = ((level - midtone_range.y) * LEVEL_MARGIN_DIV) + 0.5;
        levels.y = 1.0 - levels.z;
    } else {
        levels.z = 1.0;
    }

    // Calculate contrast/saturation/gamma/gain/lift.
    float contrast_ = dot(levels, color_grading.contrast);
    float saturation_ = dot(levels, color_grading.saturation);
    float gamma_ = dot(levels, color_grading.gamma);
    float gain_ = dot(levels, color_grading.gain);
    float lift_ = dot(levels, color_grading.lift);

    // Adjust saturation and contrast.
    float luma = tonemapping_luminance(color);
    color = luma + saturation_ * (color - luma);
    color = 0.5 + (color - 0.5) * contrast_;

    // The [ASC CDL] formula for color correction. Given *i*, an input
    // color, we have:
    //
    //     out = (i × s + o)ⁿ
    //
    // Following the normal photographic naming convention, *gain* is the
    // *s* factor, *lift* is the *o* term, and the inverse of *gamma* is
    // the *n* exponent.
    //
    // [ASC CDL]: https://en.wikipedia.org/wiki/ASC_CDL#Combined_Function
    color = powsafe(color * gain_ + lift_, 1.0 / gamma_);

    // Account for exposure.
    color = color * powsafe(vec3(2.0), color_grading.exposure);
    return max(color, vec3(0.0));
}

vec4 tone_mapping(vec4 in_color, ColorGrading color_grading) {
    vec3 color = max(in_color.rgb, vec3(0.0));

    // Rotate hue if needed, by converting to and from HSV. Remember that
    // hue is an angle, so it needs to be modulo 2π.
@if(HUE_ROTATE) {
    vec3 hsv = rgb_to_hsv(color);
    float h = hsv.r + color_grading.hue;
    hsv.r = h - PI_2 * trunc(h / PI_2);
    color = hsv_to_rgb(hsv);
}

    // Perform white balance correction. Conveniently, this is a linear
    // transform. The matrix was pre-calculated from the temperature and
    // tint values on the CPU.
@if(WHITE_BALANCE) {
    color = max(color_grading.balance * color, vec3(0.0));
}

    // Perform the "sectional" color grading: i.e. the color grading that
    // applies individually to shadows, midtones, and highlights.
@if(SECTIONAL_COLOR_GRADING) {
    color = sectional_color_grading(color, color_grading);
} @else {
    // If we're not doing sectional color grading, the exposure might still
    // need to be applied, for example when using auto exposure.
    color = color * powsafe(vec3(2.0), color_grading.exposure);
}

    // tone_mapping
@if(TONEMAP_METHOD_LINEAR) {
    color = color;
} @elif(TONEMAP_METHOD_REINHARD) {
    color = tonemapping_reinhard(color.rgb);
} @elif(TONEMAP_METHOD_REINHARD_LUMINANCE) {
    color = tonemapping_reinhard_luminance(color.rgb);
} @elif(TONEMAP_METHOD_ACES_FITTED) {
    color = ACESFitted(color.rgb);
} @elif(TONEMAP_METHOD_AGX) {
    color = applyAgXLog(color);
    color = applyLUT3D(color, 32.0);
} @elif(TONEMAP_METHOD_SOMEWHAT_BORING_DISPLAY_TRANSFORM) {
    color = somewhat_boring_display_transform(color.rgb);
} @elif(TONEMAP_METHOD_TONY_MC_MAPFACE) {
    color = sample_tony_mc_mapface_lut(color);
} @elif(TONEMAP_METHOD_BLENDER_FILMIC) {
    color = sample_blender_filmic_lut(color.rgb);
} @elif(TONEMAP_METHOD_PBR_NEUTRAL) {
    color = tonemapping_pbr_neutral(color.rgb);
}

    // Perceptual post tonemapping grading
    color = saturation(color, color_grading.post_saturation);

    return vec4(color, in_color.a);
}

/// This is an **incredibly crude** approximation of the inverse of the
/// tone mapping function. We assume here that there's a simple linear
/// relationship between the input and output which is not true at all, but
/// useful to at least preserve the overall luminance of colors when
/// sampling from an already tonemapped image. (e.g. for transmissive
/// materials when HDR is off)
vec4 approximate_inverse_tone_mapping(vec4 in_color, ColorGrading color_grading) {
    vec4 out_color = tone_mapping(in_color, color_grading);
    float approximate_ratio = length(in_color.rgb) / length(out_color.rgb);
    return vec4(in_color.rgb * approximate_ratio, in_color.a);
}
