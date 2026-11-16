module pbr

import volery.pkg.mesh

fn test_required_attributes_validate_subset_without_replacing_available_layout() ! {
	prepared := PreparedMaterial{
		required_vertex_attributes: [mesh.attribute_normal.id, mesh.attribute_uv_0.id]
	}
	full := mesh.MeshVertexBufferLayout{
		attribute_ids: [mesh.attribute_position.id, mesh.attribute_normal.id, mesh.attribute_uv_0.id,
			mesh.attribute_color.id]
	}
	validate_material_attributes(&prepared, &full)!
	assert prepared.vertex_attributes.len == 0
	missing := mesh.MeshVertexBufferLayout{
		attribute_ids: [mesh.attribute_position.id, mesh.attribute_normal.id]
	}
	if _ := validate_material_attributes(&prepared, &missing) {
		assert false
	} else {
		assert err.msg().contains('required vertex attribute')
	}
}
