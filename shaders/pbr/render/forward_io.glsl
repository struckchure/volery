// Port of bevy_pbr/src/render/forward_io.wesl (Bevy 0.20.1) for GLSL:
// - `Vertex` is the vertex stage's inputs, at Bevy's attribute locations
//   (position 0, normal 1, uv 2, uv_b 3, tangent 4, color 5), read into an
//   `UncompressedVertex` by `decompress_vertex`. Compressed attributes
//   (Phase 7), skinning and morph targets (Phase 10) are not ported yet.
// - `VertexOutput` is an interface block, `vertex_output` in the vertex
//   stage and `mesh` in the fragment stage (Bevy's fragment parameter
//   name). Its `position` is gl_Position / gl_FragCoord.

@if(VOLERY_VERTEX) {
@if(VERTEX_POSITIONS)
layout(location = 0) in vec3 vertex_position;
@if(VERTEX_NORMALS)
layout(location = 1) in vec3 vertex_normal;
@if(VERTEX_UVS_A)
layout(location = 2) in vec2 vertex_uv;
@if(VERTEX_UVS_B)
layout(location = 3) in vec2 vertex_uv_b;
@if(VERTEX_TANGENTS)
layout(location = 4) in vec4 vertex_tangent;
@if(VERTEX_COLORS)
layout(location = 5) in vec4 vertex_color;
}

struct UncompressedVertex {
    uint instance_index;
    @if(VERTEX_POSITIONS)
    vec3 position;
    @if(VERTEX_NORMALS)
    vec3 normal;
    @if(VERTEX_UVS_A)
    vec2 uv;
    @if(VERTEX_UVS_B)
    vec2 uv_b;
    @if(VERTEX_TANGENTS)
    vec4 tangent;
    @if(VERTEX_COLORS)
    vec4 color;
};

@if(VOLERY_VERTEX)
UncompressedVertex decompress_vertex(uint instance_index) {
    UncompressedVertex uncompressed_vertex;
    uncompressed_vertex.instance_index = instance_index;
@if(VERTEX_POSITIONS)
    uncompressed_vertex.position = vertex_position;
@if(VERTEX_NORMALS)
    uncompressed_vertex.normal = vertex_normal;
@if(VERTEX_UVS_A)
    uncompressed_vertex.uv = vertex_uv;
@if(VERTEX_UVS_B)
    uncompressed_vertex.uv_b = vertex_uv_b;
@if(VERTEX_TANGENTS)
    uncompressed_vertex.tangent = vertex_tangent;
@if(VERTEX_COLORS)
    uncompressed_vertex.color = vertex_color;
    return uncompressed_vertex;
}

@if(VOLERY_VERTEX)
layout(location = 0) out VertexOutput {
    vec4 world_position;
    vec3 world_normal;
    @if(VERTEX_UVS_A)
    vec2 uv;
    @if(VERTEX_UVS_B)
    vec2 uv_b;
    @if(VERTEX_TANGENTS)
    vec4 world_tangent;
    @if(VERTEX_COLORS)
    vec4 color;
    @if(VERTEX_OUTPUT_INSTANCE_INDEX)
    flat uint instance_index;
} vertex_output;

@if(VOLERY_FRAGMENT)
layout(location = 0) in VertexOutput {
    vec4 world_position;
    vec3 world_normal;
    @if(VERTEX_UVS_A)
    vec2 uv;
    @if(VERTEX_UVS_B)
    vec2 uv_b;
    @if(VERTEX_TANGENTS)
    vec4 world_tangent;
    @if(VERTEX_COLORS)
    vec4 color;
    @if(VERTEX_OUTPUT_INSTANCE_INDEX)
    flat uint instance_index;
} mesh;
