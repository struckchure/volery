// Port of bevy_pbr/src/decal/clustered.wesl (Bevy 0.20.1): clustered decals
// and their iterator API. A custom shader walks the decals at a fragment as
// Bevy's does:
//
//     ClusteredDecalIterator it = clustered_decal_iterator_new(world_position);
//     while (clustered_decal_iterator_next(it)) {
//         vec4 c = clustered_decal_sample(it.base_color_texture_index,
//             it.base_color_srgb, it.uv);
//         ... it.tag ...
//     }
//
// Volery differences (pkg/pbr/clustered_decal.v): the images are layers of
// one rgba8 array in view 12 (`clustered_decal_textures`, the environment's
// linear-clamp sampler 2), the `*_texture_index` fields are layers, and
// sRGB layers are decoded after sampling (`clustered_decal_sample`); the
// view's decals are records in the light texture's last row from texel 640,
// tested per fragment (no cluster index ranges), so the iterator takes only
// the world position.
import pbr::render::pbr_types::PbrInput;
import pbr::render::utils::porter_duff_over;
import pbr::render::environment::environment_sampler;
import pbr::render::mesh_view_bindings::view_nearest_sampler;
import pbr::render::physical_lighting_bindings::PhysicalLightingParams;
import render::view::View;

@if(CLUSTERED_DECALS_ARE_USABLE) {
layout(binding = 12) uniform texture2DArray clustered_decal_textures;

const int CLUSTERED_DECAL_FIRST_TEXEL = 640;
const int CLUSTERED_DECAL_TEXELS = 5;
}

// An object that steps through the clustered decals at one fragment.
struct ClusteredDecalIterator {
    // Public fields follow:
    // The layer of the decal's base colour image, -1 for none.
    int base_color_texture_index;
    // The layer of the decal's normal map, -1 for none.
    int normal_map_texture_index;
    // The layer of the decal's metallic-roughness map, -1 for none.
    int metallic_roughness_texture_index;
    // The layer of the decal's emissive image, -1 for none.
    int emissive_texture_index;
    // Whether each image holds sRGB-encoded colour (Volery's).
    bool base_color_srgb;
    bool normal_map_srgb;
    bool metallic_roughness_srgb;
    bool emissive_srgb;
    // The uv at which to sample the decal's images.
    vec2 uv;
    // The decal's application tag.
    uint tag;

    // Private fields follow:
    int decal_index;
    int end;
    vec3 world_position;
};

@if(CLUSTERED_DECALS_ARE_USABLE)
vec4 clustered_decal_texel(int texel) {
    int row = textureSize(sampler2D(physical_light_texture, view_nearest_sampler), 0).y - 1;
    return texelFetch(sampler2D(physical_light_texture, view_nearest_sampler), ivec2(texel, row), 0);
}

// clustered_decal_iterator_new starts an iterator over the decals at
// `world_position`.
ClusteredDecalIterator clustered_decal_iterator_new(vec3 world_position) {
    ClusteredDecalIterator it;
    it.base_color_texture_index = -1;
    it.normal_map_texture_index = -1;
    it.metallic_roughness_texture_index = -1;
    it.emissive_texture_index = -1;
    it.base_color_srgb = false;
    it.normal_map_srgb = false;
    it.metallic_roughness_srgb = false;
    it.emissive_srgb = false;
    it.uv = vec2(0.0);
    it.tag = 0u;
    // We subtract 1 because the first thing `next` does is add 1.
    it.decal_index = -1;
    it.end = 0;
@if(CLUSTERED_DECALS_ARE_USABLE)
    it.end = int(clustered_decal_texel(CLUSTERED_DECAL_FIRST_TEXEL - 1).x + 0.5);
    it.world_position = world_position;
    return it;
}

// clustered_decal_iterator_next fills the iterator's public fields for the
// next decal containing the position, and returns false when there are no
// more.
bool clustered_decal_iterator_next(inout ClusteredDecalIterator it) {
    if (it.decal_index == it.end) {
        return false;
    }
    it.decal_index += 1;
@if(CLUSTERED_DECALS_ARE_USABLE) {
    while (it.decal_index < it.end) {
        int o = CLUSTERED_DECAL_FIRST_TEXEL + it.decal_index * CLUSTERED_DECAL_TEXELS;
        vec4 p = vec4(it.world_position, 1.0);
        vec3 decal_space_vector = vec3(dot(clustered_decal_texel(o), p),
            dot(clustered_decal_texel(o + 1), p), dot(clustered_decal_texel(o + 2), p));
        if (all(greaterThanEqual(decal_space_vector, vec3(-0.5)))
            && all(lessThanEqual(decal_space_vector, vec3(0.5)))) {
            vec4 layers = clustered_decal_texel(o + 3);
            vec4 info = clustered_decal_texel(o + 4); // tag, sRGB bits
            it.base_color_texture_index = int(layers.x);
            it.normal_map_texture_index = int(layers.y);
            it.metallic_roughness_texture_index = int(layers.z);
            it.emissive_texture_index = int(layers.w);
            int srgb = int(info.y + 0.5);
            it.base_color_srgb = (srgb & 1) != 0;
            it.normal_map_srgb = (srgb & 2) != 0;
            it.metallic_roughness_srgb = (srgb & 4) != 0;
            it.emissive_srgb = (srgb & 8) != 0;
            it.uv = decal_space_vector.xy * vec2(1.0, -1.0) + vec2(0.5);
            it.tag = uint(info.x + 0.5);
            return true;
        }
        it.decal_index += 1;
    }
}
    return false;
}

// clustered_decal_sample samples layer `layer` at `uv` (mip 0, as Bevy's
// textureSampleLevel), decoding sRGB layers to linear.
vec4 clustered_decal_sample(int layer, bool srgb, vec2 uv) {
    vec4 c = vec4(0.0);
@if(CLUSTERED_DECALS_ARE_USABLE) {
    c = textureLod(sampler2DArray(clustered_decal_textures, environment_sampler), vec3(uv, float(layer)), 0.0);
    if (srgb) {
        vec3 lo = c.rgb / 12.92;
        vec3 hi = pow((c.rgb + 0.055) / 1.055, vec3(2.4));
        c.rgb = mix(hi, lo, vec3(lessThanEqual(c.rgb, vec3(0.04045))));
    }
}
    return c;
}

// Returns the view-space Z coordinate for the given world position.
float get_view_z(vec3 world_position) {
    return dot(vec4(view.view_from_world[0].z, view.view_from_world[1].z,
        view.view_from_world[2].z, view.view_from_world[3].z), vec4(world_position, 1.0));
}

// Returns true if the current view describes an orthographic projection.
bool view_is_orthographic() {
    return view.clip_from_view[3].w == 1.0;
}

// apply_decals blends the decals at the fragment into its material (Bevy's).
void apply_decals(inout PbrInput pbr_input) {
    vec3 world_position = pbr_input.world_position.xyz;

    vec4 base_color = pbr_input.material.base_color;
    vec4 emissive = pbr_input.material.emissive;
    vec3 Nt = pbr_input.N;
    float metallic = pbr_input.material.metallic;
    float perceptual_roughness = pbr_input.material.perceptual_roughness;

@if(CLUSTERED_DECALS_ARE_USABLE) {
    ClusteredDecalIterator iterator = clustered_decal_iterator_new(world_position);
    while (clustered_decal_iterator_next(iterator)) {
        // Apply base color and metallic/roughness.
        if (iterator.base_color_texture_index >= 0) {
            vec4 decal_base_color = clustered_decal_sample(iterator.base_color_texture_index,
                iterator.base_color_srgb, iterator.uv);

            // Apply the metallic (blue channel) and the roughness (green channel) map.
            if (iterator.metallic_roughness_texture_index >= 0) {
                vec4 metallic_roughness = clustered_decal_sample(
                    iterator.metallic_roughness_texture_index, iterator.metallic_roughness_srgb,
                    iterator.uv);
                // Use OVER compositing using the base color alpha.
                metallic = mix(metallic * base_color.a, metallic_roughness.b, decal_base_color.a);
                perceptual_roughness = mix(perceptual_roughness * base_color.a,
                    metallic_roughness.g, decal_base_color.a);
            }

            // Apply base color with the standard OVER compositing operator.
            base_color = porter_duff_over(base_color, decal_base_color);
        }

@if(VERTEX_TANGENTS) {
        if (iterator.normal_map_texture_index >= 0) {
            vec3 Nd = clustered_decal_sample(iterator.normal_map_texture_index,
                iterator.normal_map_srgb, iterator.uv).rgb * 2.0 - 1.0;
            // This is the *Whiteout* normal map blending operator from [1].
            //
            // [1]: https://blog.selfshadow.com/publications/blending-in-detail/
            Nt = vec3(Nt.xy + Nd.xy, Nt.z * Nd.z);
        }
}

        // Apply emissive.
        if (iterator.emissive_texture_index >= 0) {
            vec4 decal_emissive = clustered_decal_sample(iterator.emissive_texture_index,
                iterator.emissive_srgb, iterator.uv);
            emissive += vec4(decal_emissive.rgb, 0.0);
        }
    }
}

    pbr_input.material.base_color = base_color;
    pbr_input.material.emissive = emissive;
    pbr_input.N = normalize(Nt);
    pbr_input.material.metallic = metallic;
    pbr_input.material.perceptual_roughness = perceptual_roughness;
}
