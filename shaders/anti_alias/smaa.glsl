// Port of bevy_anti_alias/src/smaa/smaa.wesl (Bevy 0.20.1), itself a port of
// Jorge Jimenez et al.'s SMAA 1x (http://www.iryoku.com/smaa/):
//
// Copyright (C) 2013 Jorge Jimenez (jorge@iryoku.com)
// Copyright (C) 2013 Jose I. Echevarria (joseignacioechevarria@gmail.com)
// Copyright (C) 2013 Belen Masia (bmasia@unizar.es)
// Copyright (C) 2013 Fernando Navarro (fernandn@microsoft.com)
// Copyright (C) 2013 Diego Gutierrez (diegog@unizar.es)
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// this software and associated documentation files (the "Software"), to deal in
// the Software without restriction, including without limitation the rights to
// use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies
// of the Software, and to permit persons to whom the Software is furnished to
// do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software. As clarification, there
// is no requirement that the copyright notice and permission be included in
// binary distributions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
// SOFTWARE.
//
// The shader has three passes, chained together as follows:
//
//                           |input|------------------+
//                              v                     |
//                    [ SMAA*EdgeDetection ]          |
//                              v                     |
//                          |edgesTex|                |
//                              v                     |
//              [ SMAABlendingWeightCalculation ]     |
//                              v                     |
//                          |blendTex|                |
//                              v                     |
//                [ SMAANeighborhoodBlending ] <------+
//                              v
//                           |output|
//
// Bevy selects the pass by entry point; a Volery module holds one program,
// so a def selects it: SMAA_EDGE_DETECTION, SMAA_BLENDING_WEIGHT_CALCULATION
// or SMAA_NEIGHBORHOOD_BLENDING, with the preset defs of `SmaaPreset`.
// Bevy's per-pass vertex shaders only compute texture-coordinate offsets,
// linear in the coordinate; here the fullscreen vertex stage passes the
// coordinate and the fragment stage computes the same offsets.
//
// Bindings: `SmaaInfo` in uniform block 0; the colour input in view 0, the
// edges in view 1, the search LUT in view 2, the area LUT in view 3 and the
// blend weights in view 4; one bilinear, clamped sampler 0.

@vs smaa_vs
import core_pipeline::fullscreen_vertex_shader::fullscreen_vertex_shader;
void main() { fullscreen_vertex_shader(); }
@end

@fs smaa_fs
import core_pipeline::fullscreen_vertex_shader::FullscreenVertexOutput;

layout(binding = 0) uniform SmaaInfo {
    vec4 rt_metrics;
} smaa_info;

layout(binding = 0) uniform texture2D color_texture;
@if(SMAA_BLENDING_WEIGHT_CALCULATION) {
layout(binding = 1) uniform texture2D edges_texture;
layout(binding = 2) uniform texture2D search_texture;
layout(binding = 3) uniform texture2D area_texture;
}
@if(SMAA_NEIGHBORHOOD_BLENDING)
layout(binding = 4) uniform texture2D blend_texture;
layout(binding = 0) uniform sampler smaa_sampler;

layout(location = 0) out vec4 frag_color;

//-----------------------------------------------------------------------------
// SMAA Presets

@if(SMAA_PRESET_LOW) {
const float SMAA_THRESHOLD = 0.15;
const int SMAA_MAX_SEARCH_STEPS = 4;
} @elif(SMAA_PRESET_MEDIUM) {
const float SMAA_THRESHOLD = 0.1;
const int SMAA_MAX_SEARCH_STEPS = 8;
} @elif(SMAA_PRESET_ULTRA) {
const float SMAA_THRESHOLD = 0.05;
const int SMAA_MAX_SEARCH_STEPS = 32;
const int SMAA_MAX_SEARCH_STEPS_DIAG = 16;
const int SMAA_CORNER_ROUNDING = 25;
} @else {
// SMAA_PRESET_HIGH, Bevy's default.
const float SMAA_THRESHOLD = 0.1;
const int SMAA_MAX_SEARCH_STEPS = 16;
const int SMAA_MAX_SEARCH_STEPS_DIAG = 8;
const int SMAA_CORNER_ROUNDING = 25;
}

// If there is a neighbor edge that has SMAA_LOCAL_CONTRAST_FACTOR times
// bigger contrast than current edge, current edge will be discarded.
//
// This allows to eliminate spurious crossing edges, and is based on the fact
// that, if there is too much contrast in a direction, that will hide
// perceptually contrast in the other neighbors.
const float SMAA_LOCAL_CONTRAST_ADAPTATION_FACTOR = 2.0;

//-----------------------------------------------------------------------------
// Non-Configurable Defines

const float SMAA_AREATEX_MAX_DISTANCE = 16.0;
const float SMAA_AREATEX_MAX_DISTANCE_DIAG = 20.0;
const vec2 SMAA_AREATEX_PIXEL_SIZE = 1.0 / vec2(160.0, 560.0);
const float SMAA_AREATEX_SUBTEX_SIZE = 1.0 / 7.0;
const vec2 SMAA_SEARCHTEX_SIZE = vec2(66.0, 33.0);
const vec2 SMAA_SEARCHTEX_PACKED_SIZE = vec2(64.0, 16.0);
@if(!SMAA_DISABLE_CORNER_DETECTION)
const float SMAA_CORNER_ROUNDING_NORM = float(SMAA_CORNER_ROUNDING) / 100.0;

//-----------------------------------------------------------------------------
// Edge Detection Pixel Shaders (First Pass)

@if(SMAA_EDGE_DETECTION) {
vec3 sample_color(vec2 uv) {
    return texture(sampler2D(color_texture, smaa_sampler), uv).rgb;
}

// Luma Edge Detection
//
// IMPORTANT NOTICE: luma edge detection requires gamma-corrected colors, and
// thus 'color_texture' should be a non-sRGB texture.
vec4 luma_edge_detection(vec2 tex_coord) {
    vec4 rt = smaa_info.rt_metrics;
    vec4 offset_0 = rt.xyxy * vec4(-1.0, 0.0, 0.0, -1.0) + tex_coord.xyxy;
    vec4 offset_1 = rt.xyxy * vec4(1.0, 0.0, 0.0, 1.0) + tex_coord.xyxy;
    vec4 offset_2 = rt.xyxy * vec4(-2.0, 0.0, 0.0, -2.0) + tex_coord.xyxy;

    // Calculate the threshold:
    // TODO: Predication.
    vec2 threshold = vec2(SMAA_THRESHOLD);

    // Calculate luma:
    vec3 weights = vec3(0.2126, 0.7152, 0.0722);
    float L = dot(sample_color(tex_coord), weights);

    float Lleft = dot(sample_color(offset_0.xy), weights);
    float Ltop = dot(sample_color(offset_0.zw), weights);

    // We do the usual threshold:
    vec4 delta = vec4(abs(L - vec2(Lleft, Ltop)), 0.0, 0.0);
    vec2 edges = step(threshold, delta.xy);

    // Then discard if there is no edge:
    if (dot(edges, vec2(1.0)) == 0.0) {
        discard;
    }

    // Calculate right and bottom deltas:
    float Lright = dot(sample_color(offset_1.xy), weights);
    float Lbottom = dot(sample_color(offset_1.zw), weights);
    delta = vec4(delta.xy, abs(L - vec2(Lright, Lbottom)));

    // Calculate the maximum delta in the direct neighborhood:
    vec2 max_delta = max(delta.xy, delta.zw);

    // Calculate left-left and top-top deltas:
    float Lleftleft = dot(sample_color(offset_2.xy), weights);
    float Ltoptop = dot(sample_color(offset_2.zw), weights);
    delta = vec4(delta.xy, abs(vec2(Lleft, Ltop) - vec2(Lleftleft, Ltoptop)));

    // Calculate the final maximum delta:
    max_delta = max(max_delta.xy, delta.zw);
    float final_delta = max(max_delta.x, max_delta.y);

    // Local contrast adaptation:
    edges *= step(vec2(final_delta), SMAA_LOCAL_CONTRAST_ADAPTATION_FACTOR * delta.xy);

    return vec4(edges, 0.0, 1.0);
}
}

@if(SMAA_BLENDING_WEIGHT_CALCULATION) {
vec4 edges_lod(vec2 uv) {
    return textureLod(sampler2D(edges_texture, smaa_sampler), uv, 0.0);
}

//-----------------------------------------------------------------------------
// Diagonal Search Functions

@if(!SMAA_DISABLE_DIAG_DETECTION) {
// Allows to decode two binary values from a bilinear-filtered access.
vec2 decode_diag_bilinear_access_2(vec2 in_e) {
    // Bilinear access for fetching 'e' have a 0.25 offset, and we are
    // interested in the R and G edges:
    //
    // +---G---+-------+
    // |   x o R   x   |
    // +-------+-------+
    //
    // Then, if one of these edge is enabled:
    //   Red:   (0.75 * X + 0.25 * 1) => 0.25 or 1.0
    //   Green: (0.75 * 1 + 0.25 * X) => 0.75 or 1.0
    //
    // This function will unpack the values (mad + mul + round):
    // wolframalpha.com: round(x * abs(5 * x - 5 * 0.75)) plot 0 to 1
    vec2 e = in_e;
    e.r = e.r * abs(5.0 * e.r - 5.0 * 0.75);
    return round(e);
}

vec4 decode_diag_bilinear_access_4(vec4 e) {
    vec2 e_rb = e.rb * abs(5.0 * e.rb - 5.0 * 0.75);
    return round(vec4(e_rb.x, e.g, e_rb.y, e.a));
}

// These functions allows to perform diagonal pattern searches.
vec2 search_diag_1(vec2 tex_coord, vec2 dir, inout vec2 e) {
    vec4 coord = vec4(tex_coord, -1.0, 1.0);
    vec3 t = vec3(smaa_info.rt_metrics.xy, 1.0);
    while (coord.z < float(SMAA_MAX_SEARCH_STEPS_DIAG - 1) && coord.w > 0.9) {
        coord = vec4(t * vec3(dir, 1.0) + coord.xyz, coord.w);
        e = edges_lod(coord.xy).rg;
        coord.w = dot(e, vec2(0.5));
    }
    return coord.zw;
}

vec2 search_diag_2(vec2 tex_coord, vec2 dir, inout vec2 e) {
    vec4 coord = vec4(tex_coord, -1.0, 1.0);
    coord.x += 0.25 * smaa_info.rt_metrics.x; // See @SearchDiag2Optimization
    vec3 t = vec3(smaa_info.rt_metrics.xy, 1.0);
    while (coord.z < float(SMAA_MAX_SEARCH_STEPS_DIAG - 1) && coord.w > 0.9) {
        coord = vec4(t * vec3(dir, 1.0) + coord.xyz, coord.w);

        // @SearchDiag2Optimization
        // Fetch both edges at once using bilinear filtering:
        e = edges_lod(coord.xy).rg;
        e = decode_diag_bilinear_access_2(e);

        coord.w = dot(e, vec2(0.5));
    }
    return coord.zw;
}

// Similar to SMAAArea, this calculates the area corresponding to a certain
// diagonal distance and crossing edges 'e'.
vec2 area_diag(vec2 dist, vec2 e, float offset) {
    vec2 tex_coord = vec2(SMAA_AREATEX_MAX_DISTANCE_DIAG) * e + dist;

    // We do a scale and bias for mapping to texel space:
    tex_coord = SMAA_AREATEX_PIXEL_SIZE * tex_coord + 0.5 * SMAA_AREATEX_PIXEL_SIZE;

    // Diagonal areas are on the second half of the texture:
    tex_coord.x += 0.5;

    // Move to proper place, according to the subpixel offset:
    tex_coord.y += SMAA_AREATEX_SUBTEX_SIZE * offset;

    // Do it!
    return textureLod(sampler2D(area_texture, smaa_sampler), tex_coord, 0.0).rg;
}

// This searches for diagonal patterns and returns the corresponding weights.
vec2 calculate_diag_weights(vec2 tex_coord, vec2 e, vec4 subsample_indices) {
    vec2 weights = vec2(0.0, 0.0);

    // Search for the line ends:
    vec4 d = vec4(0.0);
    vec2 end = vec2(0.0);
    if (e.r > 0.0) {
        vec2 d_xz = search_diag_1(tex_coord, vec2(-1.0, 1.0), end);
        d = vec4(d_xz.x, d.y, d_xz.y, d.w);
        d.x += float(end.y > 0.9);
    } else {
        d = vec4(0.0, d.y, 0.0, d.w);
    }
    vec2 d_yw = search_diag_1(tex_coord, vec2(1.0, -1.0), end);
    d = vec4(d.x, d_yw.x, d.y, d_yw.y);

    if (d.x + d.y > 2.0) { // d.x + d.y + 1 > 3
        // Fetch the crossing edges:
        vec4 coords = vec4(-d.x + 0.25, d.x, d.y, -d.y - 0.25) * smaa_info.rt_metrics.xyxy +
            tex_coord.xyxy;
        vec4 c = vec4(
            textureLodOffset(sampler2D(edges_texture, smaa_sampler), coords.xy, 0.0, ivec2(-1, 0)).rg,
            textureLodOffset(sampler2D(edges_texture, smaa_sampler), coords.zw, 0.0, ivec2(1, 0)).rg);
        vec4 c_yxwz = decode_diag_bilinear_access_4(c.xyzw);
        c = c_yxwz.yxwz;

        // Merge crossing edges at each side into a single value:
        vec2 cc = vec2(2.0) * c.xz + c.yw;

        // Remove the crossing edge if we didn't found the end of the line:
        cc = mix(cc, vec2(0.0, 0.0), greaterThanEqual(d.zw, vec2(0.9)));

        // Fetch the areas for this line:
        weights += area_diag(d.xy, cc, subsample_indices.z);
    }

    // Search for the line ends:
    vec2 d_xz = search_diag_2(tex_coord, vec2(-1.0, -1.0), end);
    if (textureLodOffset(sampler2D(edges_texture, smaa_sampler), tex_coord, 0.0, ivec2(1, 0)).r > 0.0) {
        vec2 d_yw2 = search_diag_2(tex_coord, vec2(1.0, 1.0), end);
        d = vec4(d_xz.x, d_yw2.x, d_xz.y, d_yw2.y);
        d.y += float(end.y > 0.9);
    } else {
        d = vec4(d_xz.x, 0.0, d_xz.y, 0.0);
    }

    if (d.x + d.y > 2.0) { // d.x + d.y + 1 > 3
        // Fetch the crossing edges:
        vec4 coords = vec4(-d.x, -d.x, d.y, d.y) * smaa_info.rt_metrics.xyxy + tex_coord.xyxy;
        vec4 c = vec4(
            textureLodOffset(sampler2D(edges_texture, smaa_sampler), coords.xy, 0.0, ivec2(-1, 0)).g,
            textureLodOffset(sampler2D(edges_texture, smaa_sampler), coords.xy, 0.0, ivec2(0, -1)).r,
            textureLodOffset(sampler2D(edges_texture, smaa_sampler), coords.zw, 0.0, ivec2(1, 0)).gr);
        vec2 cc = vec2(2.0) * c.xz + c.yw;

        // Remove the crossing edge if we didn't found the end of the line:
        cc = mix(cc, vec2(0.0, 0.0), greaterThanEqual(d.zw, vec2(0.9)));

        // Fetch the areas for this line:
        weights += area_diag(d.xy, cc, subsample_indices.w).gr;
    }

    return weights;
}
}

//-----------------------------------------------------------------------------
// Horizontal/Vertical Search Functions

// This allows to determine how much length should we add in the last step
// of the searches. It takes the bilinearly interpolated edge (see
// @PSEUDO_GATHER4), and adds 0, 1 or 2, depending on which edges and
// crossing edges are active.
float search_length(vec2 e, float offset) {
    // The texture is flipped vertically, with left and right cases taking half
    // of the space horizontally:
    vec2 scale = SMAA_SEARCHTEX_SIZE * vec2(0.5, -1.0);
    vec2 bias = SMAA_SEARCHTEX_SIZE * vec2(offset, 1.0);

    // Scale and bias to access texel centers:
    scale += vec2(-1.0, 1.0);
    bias += vec2(0.5, -0.5);

    // Convert from pixel coordinates to texcoords:
    // (We use SMAA_SEARCHTEX_PACKED_SIZE because the texture is cropped)
    scale *= 1.0 / SMAA_SEARCHTEX_PACKED_SIZE;
    bias *= 1.0 / SMAA_SEARCHTEX_PACKED_SIZE;

    // Lookup the search texture:
    return textureLod(sampler2D(search_texture, smaa_sampler), scale * e + bias, 0.0).r;
}

// Horizontal/vertical search functions for the 2nd pass.
float search_x_left(vec2 in_tex_coord, float end) {
    vec2 tex_coord = in_tex_coord;
    // @PSEUDO_GATHER4
    // This texcoord has been offset by (-0.25, -0.125) in the vertex shader to
    // sample between edge, thus fetching four edges in a row.
    // Sampling with different offsets in each direction allows to disambiguate
    // which edges are active from the four fetched ones.
    vec2 e = vec2(0.0, 1.0);
    while (tex_coord.x > end &&
           e.g > 0.8281 && // Is there some edge not activated?
           e.r == 0.0) {   // Or is there a crossing edge that breaks the line?
        e = edges_lod(tex_coord).rg;
        tex_coord += -vec2(2.0, 0.0) * smaa_info.rt_metrics.xy;
    }
    float offset = -(255.0 / 127.0) * search_length(e, 0.0) + 3.25;
    return smaa_info.rt_metrics.x * offset + tex_coord.x;
}

float search_x_right(vec2 in_tex_coord, float end) {
    vec2 tex_coord = in_tex_coord;
    vec2 e = vec2(0.0, 1.0);
    while (tex_coord.x < end &&
           e.g > 0.8281 && // Is there some edge not activated?
           e.r == 0.0) {   // Or is there a crossing edge that breaks the line?
        e = edges_lod(tex_coord).rg;
        tex_coord += vec2(2.0, 0.0) * smaa_info.rt_metrics.xy;
    }
    float offset = -(255.0 / 127.0) * search_length(e, 0.5) + 3.25;
    return -smaa_info.rt_metrics.x * offset + tex_coord.x;
}

float search_y_up(vec2 in_tex_coord, float end) {
    vec2 tex_coord = in_tex_coord;
    vec2 e = vec2(1.0, 0.0);
    while (tex_coord.y > end &&
           e.r > 0.8281 && // Is there some edge not activated?
           e.g == 0.0) {   // Or is there a crossing edge that breaks the line?
        e = edges_lod(tex_coord).rg;
        tex_coord += -vec2(0.0, 2.0) * smaa_info.rt_metrics.xy;
    }
    float offset = -(255.0 / 127.0) * search_length(e.gr, 0.0) + 3.25;
    return smaa_info.rt_metrics.y * offset + tex_coord.y;
}

float search_y_down(vec2 in_tex_coord, float end) {
    vec2 tex_coord = in_tex_coord;
    vec2 e = vec2(1.0, 0.0);
    while (tex_coord.y < end &&
           e.r > 0.8281 && // Is there some edge not activated?
           e.g == 0.0) {   // Or is there a crossing edge that breaks the line?
        e = edges_lod(tex_coord).rg;
        tex_coord += vec2(0.0, 2.0) * smaa_info.rt_metrics.xy;
    }
    float offset = -(255.0 / 127.0) * search_length(e.gr, 0.5) + 3.25;
    return -smaa_info.rt_metrics.y * offset + tex_coord.y;
}

// Ok, we have the distance and both crossing edges. So, what are the areas
// at each side of current edge?
vec2 area(vec2 dist, float e1, float e2, float offset) {
    // Rounding prevents precision errors of bilinear filtering:
    vec2 tex_coord = SMAA_AREATEX_MAX_DISTANCE * round(4.0 * vec2(e1, e2)) + dist;

    // We do a scale and bias for mapping to texel space:
    tex_coord = SMAA_AREATEX_PIXEL_SIZE * tex_coord + 0.5 * SMAA_AREATEX_PIXEL_SIZE;

    // Move to proper place, according to the subpixel offset:
    tex_coord.y += SMAA_AREATEX_SUBTEX_SIZE * offset;

    // Do it!
    return textureLod(sampler2D(area_texture, smaa_sampler), tex_coord, 0.0).rg;
}

//-----------------------------------------------------------------------------
// Corner Detection Functions

vec2 detect_horizontal_corner_pattern(vec2 weights, vec4 tex_coord, vec2 d) {
@if(!SMAA_DISABLE_CORNER_DETECTION) {
    vec2 left_right = step(d.xy, d.yx);
    vec2 rounding = (1.0 - SMAA_CORNER_ROUNDING_NORM) * left_right;

    rounding /= left_right.x + left_right.y; // Reduce blending for pixels in the center of a line.

    vec2 factor = vec2(1.0, 1.0);
    factor.x -= rounding.x *
        textureLodOffset(sampler2D(edges_texture, smaa_sampler), tex_coord.xy, 0.0, ivec2(0, 1)).r;
    factor.x -= rounding.y *
        textureLodOffset(sampler2D(edges_texture, smaa_sampler), tex_coord.zw, 0.0, ivec2(1, 1)).r;
    factor.y -= rounding.x *
        textureLodOffset(sampler2D(edges_texture, smaa_sampler), tex_coord.xy, 0.0, ivec2(0, -2)).r;
    factor.y -= rounding.y *
        textureLodOffset(sampler2D(edges_texture, smaa_sampler), tex_coord.zw, 0.0, ivec2(1, -2)).r;

    return weights * clamp(factor, 0.0, 1.0);
} @else {
    return weights;
}
}

vec2 detect_vertical_corner_pattern(vec2 weights, vec4 tex_coord, vec2 d) {
@if(!SMAA_DISABLE_CORNER_DETECTION) {
    vec2 left_right = step(d.xy, d.yx);
    vec2 rounding = (1.0 - SMAA_CORNER_ROUNDING_NORM) * left_right;

    rounding /= left_right.x + left_right.y;

    vec2 factor = vec2(1.0, 1.0);
    factor.x -= rounding.x *
        textureLodOffset(sampler2D(edges_texture, smaa_sampler), tex_coord.xy, 0.0, ivec2(1, 0)).g;
    factor.x -= rounding.y *
        textureLodOffset(sampler2D(edges_texture, smaa_sampler), tex_coord.zw, 0.0, ivec2(1, 1)).g;
    factor.y -= rounding.x *
        textureLodOffset(sampler2D(edges_texture, smaa_sampler), tex_coord.xy, 0.0, ivec2(-2, 0)).g;
    factor.y -= rounding.y *
        textureLodOffset(sampler2D(edges_texture, smaa_sampler), tex_coord.zw, 0.0, ivec2(-2, 1)).g;

    return weights * clamp(factor, 0.0, 1.0);
} @else {
    return weights;
}
}

//-----------------------------------------------------------------------------
// Blending Weight Calculation Pixel Shader (Second Pass)

vec4 blending_weight_calculation(vec2 tex_coord, vec4 position) {
    vec4 rt = smaa_info.rt_metrics;
    // We will use these offsets for the searches later on (see @PSEUDO_GATHER4):
    vec4 offset_0 = rt.xyxy * vec4(-0.25, -0.125, 1.25, -0.125) + tex_coord.xyxy;
    vec4 offset_1 = rt.xyxy * vec4(-0.125, -0.25, -0.125, 1.25) + tex_coord.xyxy;
    // And these for the searches, they indicate the ends of the loops:
    vec4 offset_2 = rt.xxyy * vec4(-2.0, 2.0, -2.0, 2.0) * float(SMAA_MAX_SEARCH_STEPS) +
        vec4(offset_0.xz, offset_1.yw);

    vec4 subsample_indices = vec4(0.0); // Just pass zero for SMAA 1x, see @SUBSAMPLE_INDICES.

    vec4 weights = vec4(0.0);

    vec2 e = texture(sampler2D(edges_texture, smaa_sampler), tex_coord).rg;

    if (e.g > 0.0) { // Edge at north
@if(!SMAA_DISABLE_DIAG_DETECTION) {
        // Diagonals have both north and west edges, so searching for them in
        // one of the boundaries is enough.
        weights = vec4(calculate_diag_weights(tex_coord, e, subsample_indices), weights.ba);

        // We give priority to diagonals, so if we find a diagonal we skip
        // horizontal/vertical processing.
        if (weights.r + weights.g != 0.0) {
            return weights;
        }
}

        vec2 d;

        // Find the distance to the left:
        vec3 coords;
        coords.x = search_x_left(offset_0.xy, offset_2.x);
        // offset_1.y = tex_coord.y - 0.25 * rt_metrics.y (@CROSSING_OFFSET)
        coords.y = offset_1.y;
        d.x = coords.x;

        // Now fetch the left crossing edges, two at a time using bilinear
        // filtering. Sampling at -0.25 (see @CROSSING_OFFSET) enables to
        // discern what value each edge has:
        float e1 = edges_lod(coords.xy).r;

        // Find the distance to the right:
        coords.z = search_x_right(offset_0.zw, offset_2.y);
        d.y = coords.z;

        // We want the distances to be in pixel units (doing this here allow to
        // better interleave arithmetic and memory accesses):
        d = abs(round(rt.zz * d - position.xx));

        // SMAAArea below needs a sqrt, as the areas texture is compressed
        // quadratically:
        vec2 sqrt_d = sqrt(d);

        // Fetch the right crossing edges:
        float e2 = textureLodOffset(sampler2D(edges_texture, smaa_sampler), coords.zy, 0.0, ivec2(1, 0)).r;

        // Ok, we know how this pattern looks like, now it is time for getting
        // the actual area:
        weights = vec4(area(sqrt_d, e1, e2, subsample_indices.y), weights.ba);

        // Fix corners:
        coords.y = tex_coord.y;
        weights = vec4(detect_horizontal_corner_pattern(weights.rg, coords.xyzy, d), weights.ba);
    }

    if (e.r > 0.0) { // Edge at west
        vec2 d;

        // Find the distance to the top:
        vec3 coords;
        coords.y = search_y_up(offset_1.xy, offset_2.z);
        // offset_1.x = tex_coord.x - 0.25 * rt_metrics.x
        coords.x = offset_0.x;
        d.x = coords.y;

        // Fetch the top crossing edges:
        float e1 = edges_lod(coords.xy).g;

        // Find the distance to the bottom:
        coords.z = search_y_down(offset_1.zw, offset_2.w);
        d.y = coords.z;

        // We want the distances to be in pixel units:
        d = abs(round(rt.ww * d - position.yy));

        // SMAAArea below needs a sqrt, as the areas texture is compressed
        // quadratically:
        vec2 sqrt_d = sqrt(d);

        // Fetch the bottom crossing edges:
        float e2 = textureLodOffset(sampler2D(edges_texture, smaa_sampler), coords.xz, 0.0, ivec2(0, 1)).g;

        // Get the area for this direction:
        weights = vec4(weights.rg, area(sqrt_d, e1, e2, subsample_indices.x));

        // Fix corners:
        coords.x = tex_coord.x;
        weights = vec4(weights.rg, detect_vertical_corner_pattern(weights.ba, coords.xyxz, d));
    }

    return weights;
}
}

//-----------------------------------------------------------------------------
// Neighborhood Blending Pixel Shader (Third Pass)

@if(SMAA_NEIGHBORHOOD_BLENDING) {
vec4 neighborhood_blending(vec2 tex_coord) {
    vec4 offset = smaa_info.rt_metrics.xyxy * vec4(1.0, 0.0, 0.0, 1.0) + tex_coord.xyxy;

    // Fetch the blending weights for current pixel:
    vec4 a = vec4(
        texture(sampler2D(blend_texture, smaa_sampler), offset.xy).a, // Right
        texture(sampler2D(blend_texture, smaa_sampler), offset.zw).g, // Top
        texture(sampler2D(blend_texture, smaa_sampler), tex_coord).zx); // Bottom / Left

    // Is there any blending weight with a value greater than 0.0?
    if (dot(a, vec4(1.0)) < 1.0e-5) {
        vec4 color = textureLod(sampler2D(color_texture, smaa_sampler), tex_coord, 0.0);
        // TODO: Reprojection
        return color;
    } else {
        bool h = max(a.x, a.z) > max(a.y, a.w); // max(horizontal) > max(vertical)

        // Calculate the blending offsets:
        vec4 blending_offset = vec4(0.0, a.y, 0.0, a.w);
        vec2 blending_weight = a.yw;
        blending_offset = h ? vec4(a.x, 0.0, a.z, 0.0) : blending_offset;
        blending_weight = h ? a.xz : blending_weight;
        blending_weight /= dot(blending_weight, vec2(1.0));

        // Calculate the texture coordinates:
        vec4 blending_coord =
            blending_offset * vec4(smaa_info.rt_metrics.xy, -smaa_info.rt_metrics.xy) +
            tex_coord.xyxy;

        // We exploit bilinear filtering to mix current pixel with the chosen
        // neighbor:
        vec4 color = blending_weight.x *
            textureLod(sampler2D(color_texture, smaa_sampler), blending_coord.xy, 0.0);
        color += blending_weight.y *
            textureLod(sampler2D(color_texture, smaa_sampler), blending_coord.zw, 0.0);

        // TODO: Reprojection
        return color;
    }
}
}

void main() {
@if(SMAA_EDGE_DETECTION) {
    frag_color = luma_edge_detection(fullscreen.uv);
} @elif(SMAA_BLENDING_WEIGHT_CALCULATION) {
    frag_color = blending_weight_calculation(fullscreen.uv, gl_FragCoord);
} @else {
    frag_color = neighborhood_blending(fullscreen.uv);
}
}
@end
@program smaa smaa_vs smaa_fs
