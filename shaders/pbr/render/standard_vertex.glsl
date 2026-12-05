// The standard forward vertex stage, shared by StandardMaterial and the
// materials that extend it (Bevy's default `mesh.wesl` vertex for an
// `ExtendedMaterial`): the mesh vertex, plus the mesh flags at location 8,
// which `pbr_fragment` reads (the mesh data is bound to the vertex stage only).
import pbr::render::mesh_vertex::mesh_vertex;
import pbr::render::mesh_bindings::{get_mesh, mesh_instance_index};

import pbr::render::mesh_functions::get_world_from_local;

layout(location = 8) flat out uint standard_mesh_flags;
// The mesh's linear transform, for Bevy's thickness scaling of transmissive
// materials (`transpose(world_from_local) * N` in `pbr_fragment`) and the
// forward decal's tangent scale (`get_world_from_local` in its fragment), which
// reads the mesh data in the fragment stage; Volery binds it to the vertex
// stage only, so the rows travel as flat outputs.
@if(STANDARD_MATERIAL_DIFFUSE_OR_SPECULAR_TRANSMISSION || FORWARD_DECAL) {
layout(location = 9) flat out vec3 standard_world_from_local_x;
layout(location = 10) flat out vec3 standard_world_from_local_y;
layout(location = 11) flat out vec3 standard_world_from_local_z;
}

void standard_material_vertex() {
    mesh_vertex();
    standard_mesh_flags = get_mesh(mesh_instance_index()).flags;
@if(STANDARD_MATERIAL_DIFFUSE_OR_SPECULAR_TRANSMISSION || FORWARD_DECAL) {
    mat4 world_from_local = get_world_from_local(mesh_instance_index());
    standard_world_from_local_x = world_from_local[0].xyz;
    standard_world_from_local_y = world_from_local[1].xyz;
    standard_world_from_local_z = world_from_local[2].xyz;
}
}
