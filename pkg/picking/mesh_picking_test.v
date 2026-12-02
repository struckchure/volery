module picking

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.shape
import volery.pkg.transform

// Bevy 0.20's ray cast tests (`mesh_picking/ray_cast/intersections.rs`), the
// box test, and the cast over meshes in a world.

const v0 = [f32(1), -1, 2]!
const v1 = [f32(1), 2, -1]!
const v2 = [f32(1), -1, -1]!

fn x_ray() shape.Ray3d {
	return shape.Ray3d{math.vec3(0, 0, 0), math.dir3(math.vec3(1, 0, 0)) or { panic('dir') }}
}

fn identity() math.Affine3A {
	return transform.GlobalTransform{}.affine
}

fn test_ray_cast_triangle_mt() {
	hit := ray_triangle_intersection(x_ray(), [vec3_of(v0), vec3_of(v1), vec3_of(v2)]!,
		.include) or { panic('no hit') }
	assert hit.distance - 1 <= f32_epsilon
}

fn test_ray_cast_triangle_mt_culling() {
	assert ray_triangle_intersection(x_ray(), [vec3_of(v2), vec3_of(v1), vec3_of(v0)]!,
		.cull) == none
}

fn cast(normals ?[][3]f32, indices ?[]u32) ?RayMeshHit {
	return ray_mesh_intersection(x_ray(), identity(), [v0, v1, v2], normals, indices, none,
		.cull)
}

fn test_ray_mesh_intersection_simple() {
	assert cast(none, none) != none
}

fn test_ray_mesh_intersection_indices() {
	assert cast(none, [u32(0), 1, 2]) != none
}

fn test_ray_mesh_intersection_indices_vertex_normals() {
	n := [[f32(-1), 0, 0]!, [f32(-1), 0, 0]!, [f32(-1), 0, 0]!]
	assert cast(n, [u32(0), 1, 2]) != none
}

fn test_ray_mesh_intersection_vertex_normals() {
	n := [[f32(-1), 0, 0]!, [f32(-1), 0, 0]!, [f32(-1), 0, 0]!]
	assert cast(n, none) != none
}

fn test_ray_mesh_intersection_missing_vertex_normals() {
	assert cast([][3]f32{}, none) != none
}

fn test_ray_mesh_intersection_indices_missing_vertex_normals() {
	assert cast([][3]f32{}, [u32(0), 1, 2]) != none
}

fn test_ray_mesh_intersection_not_enough_indices() {
	assert cast(none, [u32(0)]) == none
}

fn test_ray_mesh_intersection_bad_indices() {
	assert cast(none, [u32(0), 1, 3]) == none
}

fn test_hit_point_normal_and_distance_in_world_space() {
	// The triangle at x = 1, moved to x = 3 and scaled by 2 along x.
	tf := transform.GlobalTransform.from(transform.from_xyz(2, 0, 0).with_scale(math.vec3(2,
		1, 1))).affine
	hit := ray_mesh_intersection(x_ray(), tf, [v0, v1, v2], none, none, [[f32(0), 0]!, [f32(1),
		0]!, [f32(0), 1]!], .cull) or { panic('no hit') }
	assert hit.point.abs_diff_eq(math.vec3(4, 0, 0), 1e-5)
	assert hit.distance - 4 <= 1e-5
	assert hit.normal.normalize().abs_diff_eq(math.vec3(-1, 0, 0), 1e-5)
	assert hit.triangle_index or { -1 } == 0
	assert hit.uv != none
}

fn test_ray_aabb_intersection() {
	box := shape.Aabb3d{math.vec3a(-1, -1, -1), math.vec3a(1, 1, 1)}
	moved := transform.GlobalTransform.from(transform.from_xyz(5, 0, 0)).affine
	assert ray_aabb_intersection_3d(x_ray(), box, moved) or { -1 } == 4
	// Starting inside the box gives 0.
	assert ray_aabb_intersection_3d(x_ray(), box, identity()) or { -1 } == 0
	behind := transform.GlobalTransform.from(transform.from_xyz(-5, 0, 0)).affine
	assert ray_aabb_intersection_3d(x_ray(), box, behind) == none
	off := transform.GlobalTransform.from(transform.from_xyz(5, 3, 0)).affine
	assert ray_aabb_intersection_3d(x_ray(), box, off) == none
}

fn spawn_cube(mut w ecs.World, h asset.Handle[mesh.Mesh], x f32) ecs.Entity {
	e := w.spawn(mesh.Mesh3d{h})
	w.insert(e, transform.GlobalTransform.from(transform.from_xyz(x, 0, 0))) or { panic(err) }
	w.insert(e, camera.Aabb{math.vec3a(0, 0, 0), math.vec3a(0.5, 0.5, 0.5)}) or { panic(err) }
	w.insert(e, camera.view_visibility_visible) or { panic(err) }
	return e
}

fn test_mesh_ray_cast_nearest_first_and_blocking() {
	mut a := app.App.new()
	a.add_plugins(asset.AssetPlugin{})
	asset.init_asset[mesh.Mesh](mut a)
	mut w := a.world_mut()
	mut meshes := asset.Assets[mesh.Mesh]{
		store: w.resource[asset.Assets[mesh.Mesh]]().store
	}
	cube := meshes.add(mesh.cuboid(shape.Cuboid{}))
	far := spawn_cube(mut w, cube, 6)
	near := spawn_cube(mut w, cube, 3)
	hidden := spawn_cube(mut w, cube, 2)
	w.insert(hidden, camera.view_visibility_hidden) or { panic(err) }
	// Every hit ends the cast by default: only the nearest visible cube.
	hits := mesh_ray_cast(w, x_ray(), MeshRayCastSettings{})
	assert hits.map(it.entity) == [near]
	assert hits[0].hit.distance - 2.5 <= 1e-5
	// With nothing blocking, both, nearest first.
	all := mesh_ray_cast(w, x_ray(), MeshRayCastSettings{
		early_exit_test: fn (e ecs.Entity) bool {
			return false
		}
	})
	assert all.map(it.entity) == [near, far]
	// Visibility `any` includes the hidden cube.
	any := mesh_ray_cast(w, x_ray(), MeshRayCastSettings{
		visibility: .any
	})
	assert any.map(it.entity) == [hidden]
}
