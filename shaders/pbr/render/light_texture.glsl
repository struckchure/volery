// Port of the light-texture parts of bevy_pbr/src/render/pbr_lighting.wesl
// (Bevy 0.20.1, `LIGHT_TEXTURES`): `cubemap_uv` and the mask lookups of
// `point_light`, `spot_light` and `directional_light`. Bevy reads the masks
// as clustered decals from a binding array; Volery's are layers of one array
// in view 9 (sampler 2, the environment's linear-clamp sampler), and each
// textured light's record (local_from_world rows, layer, tag, tan of the
// outer angle) is four texels in the light table's rows after the cluster
// masks: row 1 + ceil(cells * 16 / 4096), cells being
// physical_lighting.depth.w (pkg/pbr/lighting_texture.v).
import pbr::render::physical_lighting_bindings::PhysicalLightingParams;
import pbr::render::mesh_view_bindings::view_nearest_sampler;
import pbr::render::environment::environment_sample;

@if(LIGHT_TEXTURES)
layout(binding = 9) uniform texture2DArray light_textures;

@if(LIGHT_TEXTURES)
const uint X_PLUS = 0u;
@if(LIGHT_TEXTURES)
const uint X_MINUS = 1u;
@if(LIGHT_TEXTURES)
const uint Y_PLUS = 2u;
@if(LIGHT_TEXTURES)
const uint Y_MINUS = 3u;
@if(LIGHT_TEXTURES)
const uint Z_MINUS = 4u;
@if(LIGHT_TEXTURES)
const uint Z_PLUS = 5u;

// Bevy's `cubemap_uv`: the uv of `direction` in a packed cubemap of layout
// `cubemap_type` (CubemapLayout).
@if(LIGHT_TEXTURES)
vec2 cubemap_uv(vec3 direction, uint cubemap_type) {
    vec3 abs_direction = abs(direction);
    float max_axis = max(abs_direction.x, max(abs_direction.y, abs_direction.z));
    uint face_index = max_axis != abs_direction.x
        ? (max_axis != abs_direction.y ? (direction.z < 0.0 ? Z_MINUS : Z_PLUS)
                                       : (direction.y < 0.0 ? Y_MINUS : Y_PLUS))
        : (direction.x < 0.0 ? X_MINUS : X_PLUS);
    vec2 face_uv = vec2(0.0);
    float divisor = 1.0;
    if (face_index == X_PLUS) { face_uv = vec2(direction.z, -direction.y); divisor = direction.x; }
    else if (face_index == X_MINUS) { face_uv = vec2(-direction.z, -direction.y); divisor = -direction.x; }
    else if (face_index == Y_PLUS) { face_uv = vec2(direction.x, -direction.z); divisor = direction.y; }
    else if (face_index == Y_MINUS) { face_uv = vec2(direction.x, direction.z); divisor = -direction.y; }
    else if (face_index == Z_PLUS) { face_uv = vec2(direction.x, direction.y); divisor = direction.z; }
    else { face_uv = vec2(direction.x, -direction.y); divisor = -direction.z; }
    face_uv = (face_uv / divisor) * 0.5 + 0.5;
    uvec2 corner_uv = uvec2(0u);
    vec2 face_size = vec2(1.0);
    if (cubemap_type == 0u) {
        face_size = vec2(1.0 / 3.0, 1.0 / 4.0);
        corner_uv = uvec2((0x111102u >> (4u * face_index)) & 0xFu, (0x132011u >> (4u * face_index)) & 0xFu);
    } else if (cubemap_type == 1u) {
        face_size = vec2(1.0 / 4.0, 1.0 / 3.0);
        corner_uv = uvec2((0x131102u >> (4u * face_index)) & 0xFu, (0x112011u >> (4u * face_index)) & 0xFu);
    } else if (cubemap_type == 3u) {
        face_size = vec2(1.0 / 6.0, 1.0);
        corner_uv.x = face_index;
    } else if (cubemap_type == 2u) {
        face_size = vec2(1.0, 1.0 / 6.0);
        corner_uv.y = face_index;
    }
    return (vec2(corner_uv) + face_uv) * face_size;
}

@if(LIGHT_TEXTURES)
vec4 light_texture_record(int record, int texel) {
    int i = record * 4 + texel;
    int start = 1 + (int(physical_lighting.depth.w + 0.5) * 16 + 4095) / 4096;
    return texelFetch(sampler2D(physical_light_texture, view_nearest_sampler),
        ivec2(i % 1024, start + i / 1024), 0);
}

// light_texture_mask is the mask of the light with texture record `record`
// (0-based) at world position P: Bevy's `texture_sample` for a directional
// (kind 0), point (1) or spot (2) light.
@if(LIGHT_TEXTURES)
float light_texture_mask(int record, int kind, vec3 P) {
    vec4 row0 = light_texture_record(record, 0);
    vec4 row1 = light_texture_record(record, 1);
    vec4 row2 = light_texture_record(record, 2);
    vec4 info = light_texture_record(record, 3); // layer, tag, tan(outer angle)
    vec4 p = vec4(P, 1.0);
    vec3 local_position = vec3(dot(row0, p), dot(row1, p), dot(row2, p));
    float layer = info.x;
    if (kind == 1) {
        vec2 decal_uv = cubemap_uv(local_position, uint(info.y));
        return textureLod(sampler2DArray(light_textures, environment_sampler), vec3(decal_uv, layer), 0.0).r;
    }
    if (kind == 2) {
        if (local_position.z >= 0.0) return 1.0;
        vec2 decal_uv = (local_position.xy / (local_position.z * info.z)) * vec2(-0.5, 0.5) + 0.5;
        return textureLod(sampler2DArray(light_textures, environment_sampler), vec3(decal_uv, layer), 0.0).r;
    }
    vec2 decal_uv = local_position.xy * vec2(-0.5, 0.5) + 0.5;
    // If tiled or within the tile.
    if (info.y != 0.0 || all(equal(clamp(decal_uv, vec2(0.0), vec2(1.0)), decal_uv)))
        return textureLod(sampler2DArray(light_textures, environment_sampler),
            vec3(decal_uv - floor(decal_uv), layer), 0.0).r;
    return 0.0;
}
