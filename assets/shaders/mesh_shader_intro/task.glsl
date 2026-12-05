// Task (object) shader of shader_advanced/mesh_shader_intro (Bevy's
// assets/shaders/mesh_shader_intro/task.wesl), GLSL for the native mesh
// pipeline (Phase 14 T14e).
#version 460
#extension GL_EXT_mesh_shader : require

layout(local_size_x = 1) in;

layout(std140, binding = 0) uniform Params {
	mat4 clip_from_world;
	vec4 time; // x: globals.time
} params;

struct TaskPayload {
	vec4 color_mask;
};

taskPayloadSharedEXT TaskPayload payload;

void main() {
	// This colour multiplies every cube's colour.
	payload.color_mask = vec4(1.0);
	// The number of mesh workgroups grows with time. Bevy lets it pass the
	// GPU limit, where every cube disappears; Metal rejects grids over 1024
	// workgroups, so this launches none past that, which looks the same.
	uint n = uint(params.time.x);
	if (n * n * n > 1024u) {
		n = 0u;
	}
	EmitMeshTasksEXT(n, n, n);
}
