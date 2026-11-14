module pbr

import volery.mesh

fn validate_material_attributes(prepared &PreparedMaterial, layout &mesh.MeshVertexBufferLayout) ! {
	for required in prepared.required_vertex_attributes {
		if !layout.contains(required) {
			return error('required vertex attribute ${u64(required)} is missing')
		}
	}
}
