// Port of bevy_pbr/src/ssr/raymarch.wesl (Bevy 0.20.1), itself a port of
// Tomasz Stachowiak's `raymarch.hlsl`
// (https://gist.github.com/h3r2tic/9c8356bdaefbe80b1a22ae0aaee192db):
//
// Copyright (c) 2023 Tomasz Stachowiak
// This contribution is dual licensed under EITHER OF
//     Apache License, Version 2.0, (http://www.apache.org/licenses/LICENSE-2.0)
//     MIT license (http://opensource.org/licenses/MIT)
// at your option.
//
// Kept close to the original. GLSL has no pointers, so the `ptr<function, T>`
// parameters are `inout`. The depth is read with texel fetches and manual
// bilinear filtering (Bevy's `!USE_DEPTH_SAMPLERS` path): the prepass depth
// is an unfilterable float texture with the nearest sampler of slot 0.

import pbr::prepass::utils::prepass_depth_texture;
import pbr::render::mesh_view_bindings::view_nearest_sampler;
import pbr::render::view_transformations::{direction_world_to_clip, ndc_to_uv, perspective_camera_near, position_world_to_ndc};

float depth_texel_clamped(ivec2 texel) {
    ivec2 dims = textureSize(sampler2D(prepass_depth_texture, view_nearest_sampler), 0);
    ivec2 clamped = clamp(texel, ivec2(0), dims - ivec2(1));
    return texelFetch(sampler2D(prepass_depth_texture, view_nearest_sampler), clamped, 0).r;
}

float depth_sample_nearest_clamped(vec2 uv, vec2 tex_size) {
    // Match nearest sampling by snapping to the closest texel center.
    vec2 coord = uv * tex_size - vec2(0.5);
    return depth_texel_clamped(ivec2(floor(coord + vec2(0.5))));
}

float depth_sample_bilinear_clamped(vec2 uv, vec2 tex_size) {
    vec2 coord = uv * tex_size - vec2(0.5);
    ivec2 base = ivec2(floor(coord));
    vec2 f = coord - floor(coord);
    float d00 = depth_texel_clamped(base);
    float d10 = depth_texel_clamped(base + ivec2(1, 0));
    float d01 = depth_texel_clamped(base + ivec2(0, 1));
    float d11 = depth_texel_clamped(base + ivec2(1, 1));
    float d0 = mix(d00, d10, f.x);
    float d1 = mix(d01, d11, f.x);
    return mix(d0, d1, f.y);
}

float depth_sample_linear(vec2 uv, vec2 tex_size) {
    return depth_sample_bilinear_clamped(uv, tex_size);
}

float depth_sample_nearest(vec2 uv, vec2 tex_size) {
    return depth_sample_nearest_clamped(uv, tex_size);
}

// Main code

struct DistanceWithPenetration {
    // Distance to the surface of which a root we're trying to find.
    float distance;
    // Whether to consider this sample valid for intersection. Mostly relevant
    // for allowing the ray marcher to travel behind surfaces, as it will mark
    // surfaces it travels under as invalid.
    bool valid;
    // Conservative estimate of depth to which the ray penetrates the marched
    // surface.
    float penetration;
};

struct DepthRaymarchDistanceFn {
    vec2 depth_tex_size;
    bool march_behind_surfaces;
    float depth_thickness;
    bool use_sloppy_march;
};

DistanceWithPenetration depth_raymarch_distance_fn_evaluate(DepthRaymarchDistanceFn distance_fn, vec3 ray_point_cs) {
    vec2 interp_uv = ndc_to_uv(ray_point_cs.xy);
    float ray_depth = 1.0 / ray_point_cs.z;

    // Both point-sampled and bilinear-filtered depth: occlusion is claimed
    // only when the ray descends below both the smooth and the discrete
    // surface (see the original for the reasoning).
    float linear_depth = 1.0 / depth_sample_linear(interp_uv, distance_fn.depth_tex_size);
    float unfiltered_depth = 1.0 / depth_sample_nearest(interp_uv, distance_fn.depth_tex_size);

    float max_depth;
    float min_depth;
    if (distance_fn.use_sloppy_march) {
        max_depth = unfiltered_depth;
        min_depth = unfiltered_depth;
    } else {
        max_depth = max(linear_depth, unfiltered_depth);
        min_depth = min(linear_depth, unfiltered_depth);
    }

    float bias = 0.000002;

    DistanceWithPenetration res;
    res.distance = max_depth * (1.0 + bias) - ray_depth;
    // Used at the end of the ray march to potentially discard the hit.
    res.penetration = ray_depth - min_depth;
    if (distance_fn.march_behind_surfaces) {
        res.valid = res.penetration < distance_fn.depth_thickness;
    } else {
        res.valid = true;
    }
    return res;
}

struct HybridRootFinder {
    uint linear_steps;
    uint bisection_steps;
    bool use_secant;
    float linear_march_exponent;
    float jitter;
    float min_t;
    float max_t;
};

HybridRootFinder hybrid_root_finder_new_with_linear_steps(uint v) {
    HybridRootFinder res;
    res.linear_steps = v;
    res.bisection_steps = 0u;
    res.use_secant = false;
    res.linear_march_exponent = 1.0;
    res.jitter = 1.0;
    res.min_t = 0.0;
    res.max_t = 1.0;
    return res;
}

bool hybrid_root_finder_find_root(
    HybridRootFinder root_finder,
    vec3 start,
    vec3 end,
    DepthRaymarchDistanceFn distance_fn,
    inout float hit_t,
    inout float miss_t,
    inout DistanceWithPenetration hit_d
) {
    vec3 dir = end - start;

    float min_t = root_finder.min_t;
    float max_t = root_finder.max_t;

    DistanceWithPenetration min_d = DistanceWithPenetration(0.0, false, 0.0);
    DistanceWithPenetration max_d = DistanceWithPenetration(0.0, false, 0.0);

    bool intersected = false;

    // Ray march using linear steps
    if (root_finder.linear_steps > 0u) {
        float candidate_t = mix(min_t, max_t,
            pow(root_finder.jitter / float(root_finder.linear_steps), root_finder.linear_march_exponent));
        vec3 candidate = start + dir * candidate_t;
        DistanceWithPenetration candidate_d = depth_raymarch_distance_fn_evaluate(distance_fn, candidate);
        intersected = candidate_d.distance < 0.0 && candidate_d.valid;

        if (intersected) {
            // The [min_t .. max_t] interval contains an intersection.
            max_t = candidate_t;
            max_d = candidate_d;
        } else {
            min_t = candidate_t;
            min_d = candidate_d;
            for (uint step = 1u; step < root_finder.linear_steps; step += 1u) {
                float t = mix(root_finder.min_t, root_finder.max_t,
                    pow((float(step) + root_finder.jitter) / float(root_finder.linear_steps),
                        root_finder.linear_march_exponent));
                vec3 c = start + dir * t;
                DistanceWithPenetration d = depth_raymarch_distance_fn_evaluate(distance_fn, c);
                intersected = d.distance < 0.0 && d.valid;
                if (intersected) {
                    max_t = t;
                    max_d = d;
                    break;
                } else {
                    min_t = t;
                    min_d = d;
                }
            }
        }
    }

    miss_t = min_t;
    hit_t = min_t;

    // Refine the hit using bisection
    if (intersected) {
        for (uint step = 0u; step < root_finder.bisection_steps; step += 1u) {
            float mid_t = (min_t + max_t) * 0.5;
            vec3 candidate = start + dir * mid_t;
            DistanceWithPenetration candidate_d = depth_raymarch_distance_fn_evaluate(distance_fn, candidate);
            if (candidate_d.distance < 0.0 && candidate_d.valid) {
                max_t = mid_t;
                max_d = candidate_d;
            } else {
                min_t = mid_t;
                min_d = candidate_d;
            }
        }

        if (root_finder.use_secant) {
            // Finish with one application of the secant method.
            float total_d = min_d.distance + -max_d.distance;
            float mid_t = mix(min_t, max_t, min_d.distance / total_d);
            vec3 candidate = start + dir * mid_t;
            DistanceWithPenetration candidate_d = depth_raymarch_distance_fn_evaluate(distance_fn, candidate);
            // Only accept the secant result if it improves upon the previous one.
            if (abs(candidate_d.distance) < min_d.distance * 0.9 && candidate_d.valid) {
                hit_t = mid_t;
                hit_d = candidate_d;
            } else {
                hit_t = max_t;
                hit_d = max_d;
            }
            return true;
        } else {
            hit_t = max_t;
            hit_d = max_d;
            return true;
        }
    } else {
        // Mark the conservative miss distance.
        hit_t = min_t;
        return false;
    }
}

struct DepthRayMarchResult {
    // True if the raymarch hit something.
    bool hit;
    // On a hit, the normalized distance to it; on a miss, the furthest the
    // ray travelled. A lerp factor over ray_start_cs..ray_end_cs.
    float hit_t;
    // UV corresponding to hit_t.
    vec2 hit_uv;
    // The distance that the hit point penetrates into the hit surface.
    float hit_penetration;
    // Ditto, within 0..depth_thickness_linear_z.
    float hit_penetration_frac;
};

struct DepthRayMarch {
    // Number of steps at regular intervals to find an initial intersection.
    // Must not be zero.
    uint linear_steps;
    // Exponent applied in the linear part of the march (1: equidistant).
    float linear_march_exponent;
    // Bisection steps once the linear search found an intersection.
    uint bisection_steps;
    // Approximate the root with the secant method.
    bool use_secant;
    // Jitter of the first linear step, 0..1 of a step; 1 for no jitter.
    float jitter;
    // Clip-space coordinates (w = 1) of the ray.
    vec3 ray_start_cs;
    vec3 ray_end_cs;
    // For contact shadows, not for colour bounces (SSR): lets rays pass over
    // invalid occlusions and find valid ones ahead.
    bool march_behind_surfaces;
    // Only nearest depth lookups.
    bool use_sloppy_march;
    // Assumed thickness of depth-buffer fragments, in linear depth.
    float depth_thickness_linear_z;
    // Size of the depth buffer in pixels.
    vec2 depth_tex_size;
};

DepthRayMarch depth_ray_march_new_from_depth(vec2 depth_tex_size) {
    DepthRayMarch res;
    res.jitter = 1.0;
    res.linear_steps = 4u;
    res.bisection_steps = 0u;
    res.linear_march_exponent = 1.0;
    res.depth_tex_size = depth_tex_size;
    res.depth_thickness_linear_z = 1.0;
    res.march_behind_surfaces = false;
    res.use_sloppy_march = false;
    res.use_secant = false;
    res.ray_start_cs = vec3(0.0);
    res.ray_end_cs = vec3(0.0);
    return res;
}

void depth_ray_march_to_cs_dir_impl(inout DepthRayMarch raymarch, vec4 dir_cs, bool infinite) {
    vec4 end_cs = vec4(raymarch.ray_start_cs, 1.0) + dir_cs;

    // Perform perspective division, but avoid dividing by zero for rays
    // heading directly towards the eye.
    end_cs /= (end_cs.w >= 0.0 ? 1.0 : -1.0) * max(1e-10, abs(end_cs.w));

    // Clip ray start to the view frustum
    vec3 delta_cs = end_cs.xyz - raymarch.ray_start_cs;
    vec3 near_edge = mix(vec3(-1.0, -1.0, 0.0), vec3(1.0, 1.0, 1.0), lessThan(delta_cs, vec3(0.0)));
    vec3 dist_to_near_edge = (near_edge - raymarch.ray_start_cs) / delta_cs;
    float max_dist_to_near_edge = max(dist_to_near_edge.x, dist_to_near_edge.y);
    raymarch.ray_start_cs += delta_cs * max(0.0, max_dist_to_near_edge);

    // Clip ray end to the view frustum
    delta_cs = end_cs.xyz - raymarch.ray_start_cs;
    vec3 far_edge = mix(vec3(-1.0, -1.0, 0.0), vec3(1.0, 1.0, 1.0), greaterThanEqual(delta_cs, vec3(0.0)));
    vec3 dist_to_far_edge = (far_edge - raymarch.ray_start_cs) / delta_cs;
    float min_dist_to_far_edge = min(min(dist_to_far_edge.x, dist_to_far_edge.y), dist_to_far_edge.z);

    if (infinite) {
        delta_cs *= min_dist_to_far_edge;
    } else {
        // If unbounded, would make the ray reach the end of the frustum
        delta_cs *= min(1.0, min_dist_to_far_edge);
    }

    raymarch.ray_end_cs = raymarch.ray_start_cs + delta_cs;
}

// March from a clip-space position (w = 1).
void depth_ray_march_from_cs(inout DepthRayMarch raymarch, vec3 v) {
    raymarch.ray_start_cs = v;
}

// March to a clip-space position (w = 1). Call after `from_cs`: it clips the
// ray to the view frustum.
void depth_ray_march_to_cs(inout DepthRayMarch raymarch, vec3 end_cs) {
    vec4 dir = vec4(end_cs - raymarch.ray_start_cs, 0.0) * sign(end_cs.z);
    depth_ray_march_to_cs_dir_impl(raymarch, dir, false);
}

// March towards a clip-space direction, extended to cover the whole view
// frustum. Call after `from_cs`.
void depth_ray_march_to_cs_dir(inout DepthRayMarch raymarch, vec4 dir) {
    depth_ray_march_to_cs_dir_impl(raymarch, dir, true);
}

// March to a world-space position. Call after `from_cs`.
void depth_ray_march_to_ws(inout DepthRayMarch raymarch, vec3 end) {
    depth_ray_march_to_cs(raymarch, position_world_to_ndc(end));
}

// March towards a world-space direction, extended to cover the whole view
// frustum. Call after `from_cs`.
void depth_ray_march_to_ws_dir(inout DepthRayMarch raymarch, vec3 dir) {
    depth_ray_march_to_cs_dir_impl(raymarch, direction_world_to_clip(dir), true);
}

// Perform the ray march.
DepthRayMarchResult depth_ray_march_march(DepthRayMarch raymarch) {
    DepthRayMarchResult res = DepthRayMarchResult(false, 0.0, vec2(0.0), 0.0, 0.0);

    vec2 ray_start_uv = ndc_to_uv(raymarch.ray_start_cs.xy);
    vec2 ray_end_uv = ndc_to_uv(raymarch.ray_end_cs.xy);

    vec2 ray_uv_delta = ray_end_uv - ray_start_uv;
    vec2 ray_len_px = ray_uv_delta * raymarch.depth_tex_size;

    uint min_px_per_step = 1u;
    int step_count = max(2, min(int(raymarch.linear_steps), int(floor(length(ray_len_px) / float(min_px_per_step)))));

    float linear_z_to_scaled_linear_z = 1.0 / perspective_camera_near();
    float depth_thickness = raymarch.depth_thickness_linear_z * linear_z_to_scaled_linear_z;

    DepthRaymarchDistanceFn distance_fn;
    distance_fn.depth_tex_size = raymarch.depth_tex_size;
    distance_fn.march_behind_surfaces = raymarch.march_behind_surfaces;
    distance_fn.depth_thickness = depth_thickness;
    distance_fn.use_sloppy_march = raymarch.use_sloppy_march;

    DistanceWithPenetration hit = DistanceWithPenetration(0.0, false, 0.0);

    float hit_t = 0.0;
    float miss_t = 0.0;
    HybridRootFinder root_finder = hybrid_root_finder_new_with_linear_steps(uint(step_count));
    root_finder.bisection_steps = raymarch.bisection_steps;
    root_finder.use_secant = raymarch.use_secant;
    root_finder.linear_march_exponent = raymarch.linear_march_exponent;
    root_finder.jitter = raymarch.jitter;
    bool intersected = hybrid_root_finder_find_root(root_finder, raymarch.ray_start_cs, raymarch.ray_end_cs,
        distance_fn, hit_t, miss_t, hit);

    res.hit_t = hit_t;

    if (intersected && hit.penetration < depth_thickness && hit.distance < depth_thickness) {
        res.hit = true;
        res.hit_uv = mix(ray_start_uv, ray_end_uv, res.hit_t);
        res.hit_penetration = hit.penetration / linear_z_to_scaled_linear_z;
        res.hit_penetration_frac = hit.penetration / depth_thickness;
        return res;
    }

    res.hit_t = miss_t;
    res.hit_uv = mix(ray_start_uv, ray_end_uv, res.hit_t);
    return res;
}
