// The standard forward vertex stage, shared by StandardMaterial and the
// materials that extend it (Bevy's default `mesh.wesl` vertex for an
// `ExtendedMaterial`): the mesh vertex, plus the mesh flags at location 8,
// which `pbr_fragment` reads (the mesh data is bound to the vertex stage only).
import pbr::render::mesh_vertex::mesh_vertex;
import pbr::render::mesh_bindings::{get_mesh, mesh_instance_index};

layout(location = 8) flat out uint standard_mesh_flags;

void standard_material_vertex() {
    mesh_vertex();
    standard_mesh_flags = get_mesh(mesh_instance_index()).flags;
}
