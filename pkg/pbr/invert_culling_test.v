module pbr

import volery.pkg.app
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.shape

// A camera's `invert_culling` reaches the mesh pipeline as Bevy's
// INVERT_CULLING view bit, which swaps the front faces.
fn test_invert_culling_view_swaps_front_faces() ! {
	mut a := app.App.new()
	a.add_plugins(render.RenderPlugin{})
	inverted := mesh_view_key(&render.ExtractedView{
		invert_culling: true
	})
	plain_key := mesh_view_key(&render.ExtractedView{})
	assert inverted & mesh_key_invert_culling != mesh_key_none
	assert plain_key & mesh_key_invert_culling == mesh_key_none
	layout := mesh.cuboid(shape.Cuboid{}).get_mesh_vertex_buffer_layout()
	topology := u64(key_from_primitive_topology_and_index(.triangle_list, mesh.IndexFormat.uint16))
	swapped := MeshPipeline{}.specialize(u64(inverted) | topology, &layout)!
	plain := MeshPipeline{}.specialize(u64(plain_key) | topology, &layout)!
	assert swapped.primitive.front_face == .cw
	assert plain.primitive.front_face == .ccw
	assert swapped.primitive.cull_mode == plain.primitive.cull_mode
}
