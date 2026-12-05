// Mesh shader of shader_advanced/mesh_shader_intro (Bevy's
// assets/shaders/mesh_shader_intro/mesh.wesl), GLSL for the native mesh
// pipeline (Phase 14 T14e). Each workgroup outputs one hard-coded cube at
// its workgroup position, coloured by that position.
#version 460
#extension GL_EXT_mesh_shader : require

layout(local_size_x = 1) in;
layout(triangles, max_vertices = 24, max_primitives = 12) out;

layout(std140, binding = 0) uniform Params {
	mat4 clip_from_world;
	vec4 time; // x: globals.time
} params;

struct TaskPayload {
	vec4 color_mask;
};

taskPayloadSharedEXT TaskPayload payload;

layout(location = 0) out vec2 uv[];
layout(location = 1) out vec3 normal[];
layout(location = 3) perprimitiveEXT out vec4 color_mask[];

// xyz, normal xyz, uv xy for 24 vertices (a cube of half size 0.1).
const float vertices[192] = float[](
	-0.1, -0.1, 0.1, 0.0, 0.0, 1.0, 0.0, 0.0,
	0.1, -0.1, 0.1, 0.0, 0.0, 1.0, 1.0, 0.0,
	0.1, 0.1, 0.1, 0.0, 0.0, 1.0, 1.0, 1.0,
	-0.1, 0.1, 0.1, 0.0, 0.0, 1.0, 0.0, 1.0,
	-0.1, 0.1, -0.1, 0.0, 0.0, -1.0, 1.0, 0.0,
	0.1, 0.1, -0.1, 0.0, 0.0, -1.0, 0.0, 0.0,
	0.1, -0.1, -0.1, 0.0, 0.0, -1.0, 0.0, 1.0,
	-0.1, -0.1, -0.1, 0.0, 0.0, -1.0, 1.0, 1.0,
	0.1, -0.1, -0.1, 1.0, 0.0, 0.0, 0.0, 0.0,
	0.1, 0.1, -0.1, 1.0, 0.0, 0.0, 1.0, 0.0,
	0.1, 0.1, 0.1, 1.0, 0.0, 0.0, 1.0, 1.0,
	0.1, -0.1, 0.1, 1.0, 0.0, 0.0, 0.0, 1.0,
	-0.1, -0.1, 0.1, -1.0, 0.0, 0.0, 1.0, 0.0,
	-0.1, 0.1, 0.1, -1.0, 0.0, 0.0, 0.0, 0.0,
	-0.1, 0.1, -0.1, -1.0, 0.0, 0.0, 0.0, 1.0,
	-0.1, -0.1, -0.1, -1.0, 0.0, 0.0, 1.0, 1.0,
	0.1, 0.1, -0.1, 0.0, 1.0, 0.0, 1.0, 0.0,
	-0.1, 0.1, -0.1, 0.0, 1.0, 0.0, 0.0, 0.0,
	-0.1, 0.1, 0.1, 0.0, 1.0, 0.0, 0.0, 1.0,
	0.1, 0.1, 0.1, 0.0, 1.0, 0.0, 1.0, 1.0,
	0.1, -0.1, 0.1, 0.0, -1.0, 0.0, 0.0, 0.0,
	-0.1, -0.1, 0.1, 0.0, -1.0, 0.0, 1.0, 0.0,
	-0.1, -0.1, -0.1, 0.0, -1.0, 0.0, 1.0, 1.0,
	0.1, -0.1, -0.1, 0.0, -1.0, 0.0, 0.0, 1.0
);

const uint indices[36] = uint[](
	0, 1, 2, 2, 3, 0, // front
	4, 5, 6, 6, 7, 4, // back
	8, 9, 10, 10, 11, 8, // right
	12, 13, 14, 14, 15, 12, // left
	16, 17, 18, 18, 19, 16, // top
	20, 21, 22, 22, 23, 20 // bottom
);

void main() {
	SetMeshOutputsEXT(24, 12);
	// The cube's `world_from_local` is a translation to the invocation id.
	vec3 offset = vec3(gl_GlobalInvocationID);
	for (int i = 0; i < 24; i++) {
		int o = i * 8;
		vec3 local = vec3(vertices[o], vertices[o + 1], vertices[o + 2]);
		gl_MeshVerticesEXT[i].gl_Position = params.clip_from_world * vec4(local + offset, 1.0);
		normal[i] = vec3(vertices[o + 3], vertices[o + 4], vertices[o + 5]);
		uv[i] = vec2(vertices[o + 6], vertices[o + 7]);
	}
	// A colour from the position in the whole grid of workgroups.
	vec4 mask = vec4(vec3(gl_GlobalInvocationID) / vec3(gl_NumWorkGroups), 1.0);
	// Cull primitives by time, offset by position.
	bool cull = sin(params.time.x * 10.0 + offset.x + offset.y + offset.z) > 0.8;
	for (int i = 0; i < 12; i++) {
		gl_PrimitiveTriangleIndicesEXT[i] = uvec3(indices[i * 3], indices[i * 3 + 1], indices[i * 3 + 2]);
		gl_MeshPrimitivesEXT[i].gl_CullPrimitiveEXT = cull;
		color_mask[i] = mask * payload.color_mask;
	}
}
