// Single canonical auxiliary-mesh pass; shader preprocessor owns GL Z remap.
@vs prepass_vs
import pbr::render::auxiliary_deform;
layout(binding = 0) uniform PrepassVertex {
    mat4 clip_from_local;
    mat4 world_from_local;
    mat4 normal_from_local;
    vec4 options; // x determinant sign
    mat4 clip_from_world; // skinned meshes: the joints carry world_from_local
    vec4 deform; // x skin offset, y morph descriptor (uint bits; u32::MAX none)
    mat4 previous_clip_from_local; // motion vectors: last frame's
    mat4 previous_clip_from_world;
    // This frame's jittered clip positions to unjittered ones (identity
    // without temporal jitter), for Bevy's unjittered motion vectors.
    mat4 unjittered_from_clip;
} vertex;
in vec3 position;
@if(NORMAL_PREPASS)
in vec3 normal;
@if(VERTEX_UVS_A)
in vec2 texcoord0;
@if(VERTEX_UVS_B)
in vec2 texcoord1;
@if(VERTEX_COLORS)
in vec4 color0;
@if(VERTEX_TANGENTS)
in vec4 tangent;
@if(SKINNED)
in uvec4 joint_indices;
@if(SKINNED)
in vec4 joint_weights;
out vec3 world_normal;
out vec4 world_tangent;
@if(MOTION_VECTOR_PREPASS)
out vec4 motion_clip;
@if(MOTION_VECTOR_PREPASS)
out vec4 motion_previous_clip;
out vec2 uv0;
out vec2 uv1;
out float vertex_alpha;
void main() {
    vec3 local = position;
@if(MORPH_TARGETS)
    local = auxiliary_morph_position(local, uint(gl_VertexIndex), floatBitsToUint(vertex.deform.y));
    gl_Position = vertex.clip_from_local * vec4(local, 1.0);
    bool skinned = false;
    mat4 world_from_local = vertex.world_from_local;
@if(SKINNED) {
    uint skin = floatBitsToUint(vertex.deform.x);
    if (skin != 0xffffffffu) {
        skinned = true;
        world_from_local = auxiliary_skin(joint_indices, joint_weights, skin);
        gl_Position = vertex.clip_from_world * (world_from_local * vec4(local, 1.0));
    }
}
@if(MOTION_VECTOR_PREPASS) {
    // Bevy's prepass: this frame's and last frame's unjittered clip
    // positions, divided per fragment in calculate_motion_vector.
    motion_clip = vertex.unjittered_from_clip * gl_Position;
    vec3 previous_local = position;
@if(MORPH_TARGETS)
    previous_local = auxiliary_previous_morph_position(previous_local, uint(gl_VertexIndex), floatBitsToUint(vertex.deform.y));
    motion_previous_clip = vertex.previous_clip_from_local * vec4(previous_local, 1.0);
@if(SKINNED) {
    if (skinned) {
        motion_previous_clip = vertex.previous_clip_from_world *
            (auxiliary_previous_skin(joint_indices, joint_weights, floatBitsToUint(vertex.deform.x)) * vec4(previous_local, 1.0));
    }
}
}
    world_normal = vec3(0.0, 0.0, 1.0);
    world_tangent = vec4(0.0);
    uv0 = vec2(0.0);
    uv1 = vec2(0.0);
    vertex_alpha = 1.0;
@if(NORMAL_PREPASS) {
    vec3 local_normal = normal;
@if(MORPH_TARGETS)
    local_normal = auxiliary_morph_normal(local_normal, uint(gl_VertexIndex), floatBitsToUint(vertex.deform.y));
    world_normal = normalize((vertex.normal_from_local * vec4(local_normal, 0.0)).xyz);
@if(SKINNED)
    if (skinned) world_normal = auxiliary_skin_normal(world_from_local, local_normal);
}
@if(VERTEX_TANGENTS)
    world_tangent = vec4(normalize((world_from_local * vec4(tangent.xyz, 0.0)).xyz),
        tangent.w * vertex.options.x);
@if(VERTEX_UVS_A)
    uv0 = texcoord0;
@if(VERTEX_UVS_B)
    uv1 = texcoord1;
@if(VERTEX_COLORS)
    vertex_alpha = color0.a;
}
@end

@fs prepass_fs
layout(binding = 3) uniform PrepassMaterial {
    vec4 base;
    vec4 flags; // alpha mode, cutoff, double-sided
    vec4 uv_rows[4];
    vec4 normal_options; // strength, Y sign
} material;
layout(binding = 20) uniform texture2D base_texture;
layout(binding = 6) uniform sampler base_sampler;
@if(NORMAL_PREPASS)
layout(binding = 21) uniform texture2D normal_texture;
@if(NORMAL_PREPASS)
layout(binding = 7) uniform sampler normal_sampler;
in vec3 world_normal;
in vec4 world_tangent;
@if(MOTION_VECTOR_PREPASS)
in vec4 motion_clip;
@if(MOTION_VECTOR_PREPASS)
in vec4 motion_previous_clip;
in vec2 uv0;
in vec2 uv1;
in float vertex_alpha;
@if(NORMAL_PREPASS)
layout(location = 0) out vec4 frag_normal;
// Motion vectors follow the normals, or take location 0 without them.
@if(MOTION_VECTOR_PREPASS && NORMAL_PREPASS)
layout(location = 1) out vec2 frag_motion_vector;
@if(MOTION_VECTOR_PREPASS && !NORMAL_PREPASS)
layout(location = 0) out vec2 frag_motion_vector;

vec2 prepass_uv(int i) {
    vec3 uv = vec3(material.uv_rows[i * 2].w > 0.5 ? uv1 : uv0, 1.0);
    return vec2(dot(material.uv_rows[i * 2].xyz, uv), dot(material.uv_rows[i * 2 + 1].xyz, uv));
}
void main() {
    int mode = int(material.flags.x + 0.5);
    if ((mode == 1 || mode == 6) &&
        material.base.a * vertex_alpha *
        texture(sampler2D(base_texture, base_sampler), prepass_uv(0)).a < material.flags.y) discard;
@if(NORMAL_PREPASS) {
    vec3 raw_t = world_tangent.xyz;
    vec3 raw_b = world_tangent.w * cross(world_normal, raw_t);
    float face_sign = material.flags.z > 0.5 && !gl_FrontFacing ? -1.0 : 1.0;
    vec3 n = normalize(world_normal) * face_sign;
    if (material.uv_rows[3].w > 0.5) {
        vec3 mapped = texture(sampler2D(normal_texture, normal_sampler), prepass_uv(1)).xyz * 2.0 - 1.0;
        mapped.xy *= vec2(material.normal_options.x, material.normal_options.x * material.normal_options.y);
        mapped *= face_sign;
        n = normalize(raw_t * mapped.x + raw_b * mapped.y + world_normal * mapped.z);
    }
    // Signed world normal in HDR; alpha zero identifies the cleared background.
    frag_normal = vec4(n, 1.0);
}
@if(MOTION_VECTOR_PREPASS) {
    // Bevy's calculate_motion_vector: NDC difference to UV units, y down.
    vec2 clip_position = motion_clip.xy / motion_clip.w;
    vec2 previous_clip_position = motion_previous_clip.xy / motion_previous_clip.w;
    frag_motion_vector = (clip_position - previous_clip_position) * vec2(0.5, -0.5);
}
}
@end
@program prepass prepass_vs prepass_fs
