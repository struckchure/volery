module compile

import os

const ray_query_src = '#version 460
#extension GL_EXT_ray_query : require
layout(local_size_x = 1) in;
layout(binding = 0) uniform accelerationStructureEXT scene;
layout(std430, binding = 1) buffer Hits {
	float t[];
};
void main() {
	rayQueryEXT q;
	rayQueryInitializeEXT(q, scene, gl_RayFlagsOpaqueEXT, 0xff, vec3(0.0), 0.0, vec3(0.0, 0.0, 1.0), 100.0);
	while (rayQueryProceedEXT(q)) {
	}
	t[gl_GlobalInvocationID.x] = rayQueryGetIntersectionTypeEXT(q, true) == gl_RayQueryCommittedIntersectionTriangleEXT
		? rayQueryGetIntersectionTEXT(q, true) : -1.0;
}
'

const mesh_src = '#version 460
#extension GL_EXT_mesh_shader : require
layout(local_size_x = 1) in;
layout(triangles, max_vertices = 3, max_primitives = 1) out;
layout(location = 0) out vec3 colour[];
void main() {
	SetMeshOutputsEXT(3, 1);
	gl_MeshVerticesEXT[0].gl_Position = vec4(-1.0, -1.0, 0.0, 1.0);
	gl_MeshVerticesEXT[1].gl_Position = vec4(3.0, -1.0, 0.0, 1.0);
	gl_MeshVerticesEXT[2].gl_Position = vec4(-1.0, 3.0, 0.0, 1.0);
	colour[0] = vec3(1.0, 0.0, 0.0);
	colour[1] = vec3(0.0, 1.0, 0.0);
	colour[2] = vec3(0.0, 0.0, 1.0);
	gl_PrimitiveTriangleIndicesEXT[0] = uvec3(0, 1, 2);
}
'

const compute_src = '#version 460
layout(local_size_x = 64) in;
layout(std430, binding = 0) buffer Data {
	uint v[];
};
void main() {
	v[gl_GlobalInvocationID.x] = gl_GlobalInvocationID.x * 3u + 1u;
}
'

fn test_native_compute_keeps_bindings() {
	s := native_msl(compute_src, .compute, 'compute')!
	assert s.entry == 'main0'
	assert s.msl.contains('kernel void main0(')
	assert s.msl.contains('[[buffer(0)]]')
}

fn test_native_ray_query_to_msl() {
	s := native_msl(ray_query_src, .compute, 'ray_query')!
	assert s.msl.contains('intersection_query')
	assert s.msl.contains('acceleration_structure<raytracing::instancing> scene [[buffer(0)]]')
	assert s.msl.contains('[[buffer(1)]]')
}

fn test_native_mesh_shader_to_msl() {
	s := native_msl(mesh_src, .mesh, 'mesh')!
	assert s.msl.contains('[[mesh]]')
	assert s.msl.contains('mesh<')
}

fn test_native_reports_errors() {
	native_msl('#version 460\nvoid main() { nope(); }\n', .compute, 'bad') or {
		assert err.msg().starts_with('bad (compute): ')
		return
	}
	assert false
}

// The mesh_shader_intro example's task, mesh and fragment shaders reach MSL
// as object, mesh and fragment functions.
fn test_native_mesh_shader_intro_stages() {
	dir := os.join_path(os.dir(@FILE), '..', '..', '..', 'assets', 'shaders', 'mesh_shader_intro')
	task := native_msl(os.read_file(os.join_path(dir, 'task.glsl'))!, .task, 'task')!
	assert task.msl.contains('[[object]]')
	mesh := native_msl(os.read_file(os.join_path(dir, 'mesh.glsl'))!, .mesh, 'mesh')!
	assert mesh.msl.contains('[[mesh]]')
	frag := native_msl(os.read_file(os.join_path(dir, 'fragment.glsl'))!, .fragment, 'fragment')!
	assert frag.msl.contains('fragment ')
}
