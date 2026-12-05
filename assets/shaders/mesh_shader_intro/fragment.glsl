// Fragment shader of shader_advanced/mesh_shader_intro (Bevy's
// assets/shaders/mesh_shader_intro/fragment.wesl), GLSL for the native mesh
// pipeline (Phase 14 T14e).
#version 460
#extension GL_EXT_mesh_shader : require

layout(location = 0) in vec2 uv;
layout(location = 1) in vec3 normal;
layout(location = 3) perprimitiveEXT in vec4 color_mask;

layout(location = 0) out vec4 color;

void main() {
	// color = vec4(uv, 0.0, 1.0);
	// color = vec4(normal, 1.0);
	color = color_mask;
}
