module picking

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.shape
import volery.pkg.transform

// Mesh picking, ported from Bevy 0.20 `bevy_picking/src/mesh_picking` (opt-in
// there with the `mesh_picking` feature and `MeshPickingPlugin`). Rays from
// `RayMap` are tested against each mesh's world bounding box, then, nearest box
// first, against its triangles.

// MeshPickingCamera marks a camera whose meshes are pickable when
// `MeshPickingSettings.require_markers` is set (Bevy's `MeshPickingCamera`).
pub struct MeshPickingCamera {}

// RayCastVisibility is which meshes a ray cast considers (Bevy's
// `RayCastVisibility`).
pub enum RayCastVisibility {
	any
	visible
	visible_in_view
}

// MeshPickingSettings (Bevy's `MeshPickingSettings`).
pub struct MeshPickingSettings {
pub mut:
	require_markers     bool
	ray_cast_visibility RayCastVisibility = .visible_in_view
}

// MeshPickingPlugin adds the mesh backend (Bevy's `MeshPickingPlugin`).
pub struct MeshPickingPlugin {}

// build adds the settings and the backend system.
pub fn (p MeshPickingPlugin) build(mut a app.App) {
	a.init_resource[MeshPickingSettings]()
	a.add_systems(app.pre_update, ecs.system(MeshPickingSystem{}).in_set(pset(.backend)))
}

// Backfaces says whether a ray hits triangles from behind (Bevy's `Backfaces`).
pub enum Backfaces {
	cull
	include
}

// RayCastBackfaces makes ray casts hit a mesh's back faces (Bevy's
// `RayCastBackfaces`).
pub struct RayCastBackfaces {}

// SimplifiedMesh is a cheaper mesh to ray cast instead of the rendered one
// (Bevy's `SimplifiedMesh`).
pub struct SimplifiedMesh {
pub:
	handle asset.Handle[mesh.Mesh]
}

// RayMeshHit is where a ray hit a mesh (Bevy's `RayMeshHit`), in world space.
pub struct RayMeshHit {
pub:
	point              math.Vec3
	normal             math.Vec3
	barycentric_coords math.Vec3
	distance           f32
	triangle           ?[3]math.Vec3
	uv                 ?math.Vec2
	triangle_index     ?int
}

// RayTriangleHit is a ray's hit on one triangle (Bevy's `RayTriangleHit`).
pub struct RayTriangleHit {
pub:
	distance f32
	u        f32
	v        f32
}

// MeshRayCastSettings (Bevy's `MeshRayCastSettings`): which meshes to test and
// which hits end the cast. Bevy's borrowed closures are optional functions.
pub struct MeshRayCastSettings {
pub mut:
	visibility      RayCastVisibility = .visible_in_view
	filter          ?fn (e ecs.Entity) bool
	early_exit_test ?fn (e ecs.Entity) bool // none: every hit ends the cast
mut:
	// The picking backend's filter and early exit as one struct, used
	// instead of `filter` and `early_exit_test` when set: the backend casts
	// every frame, and closures are never freed (on wasm32 each holds a slot
	// of a fixed pool).
	picking ?&PickingFilter
}

// PickingFilter is the mesh picking backend's filter (`Pickable`, render
// layers) and early exit (`should_block_lower`) for one camera.
struct PickingFilter {
	w               &ecs.World
	require_markers bool
	pick_cid        ?ecs.ComponentId
	cam_layers      camera.RenderLayers
}

fn (f &PickingFilter) keep(e ecs.Entity) bool {
	mut pk := ?&Pickable(none)
	if pc := f.pick_cid {
		if p := f.w.get_by_id(e, pc) {
			pk = unsafe { &Pickable(p) }
		}
	}
	if f.require_markers && pk == none {
		return false
	}
	layers := if l := f.w.get[camera.RenderLayers](e) { *l } else { camera.RenderLayers{} }
	if !f.cam_layers.intersects(&layers) {
		return false
	}
	if p := pk {
		return p.is_hoverable
	}
	return true
}

fn (f &PickingFilter) blocks(e ecs.Entity) bool {
	pc := f.pick_cid or { return false }
	p := f.w.get_by_id(e, pc) or { return false }
	return unsafe { &Pickable(p) }.should_block_lower
}

// EntityRayHit is an entity and where the ray hit it.
pub struct EntityRayHit {
pub:
	entity ecs.Entity
	hit    RayMeshHit
}

// MeshPickingSystem is Bevy's `mesh_picking::update_hits`.
pub struct MeshPickingSystem {
mut:
	world ecs.WorldAccess
}

fn (mut s MeshPickingSystem) run() ! {
	mut w := s.world.get_mut()
	for h in mesh_picking(w) {
		w.write_message(h)
	}
}

// mesh_picking returns the meshes' `PointerHits` for this frame.
pub fn mesh_picking(w &ecs.World) []PointerHits {
	settings := w.get_resource[MeshPickingSettings]() or { return [] }
	require_markers := settings.require_markers
	ray_map := w.get_resource[RayMap]() or { return [] }
	pick_cid := w.component_id[Pickable]()
	mut out := []PointerHits{}
	for entry in ray_map.map {
		cam_e := entry.id.camera
		cam := w.get[camera.Camera](cam_e) or { continue }
		if require_markers && w.get[MeshPickingCamera](cam_e) == none {
			continue
		}
		cam_layers := if l := w.get[camera.RenderLayers](cam_e) {
			*l
		} else {
			camera.RenderLayers{}
		}
		hits := mesh_ray_cast(w, entry.ray, MeshRayCastSettings{
			visibility: settings.ray_cast_visibility
			picking:    &PickingFilter{
				w:               w
				require_markers: require_markers
				pick_cid:        pick_cid
				cam_layers:      cam_layers
			}
		})
		if hits.len == 0 {
			continue
		}
		out << PointerHits{
			pointer: entry.id.pointer
			picks:   hits.map(EntityHit{it.entity, hit_data(cam_e, it.hit.distance, it.hit.point,
				it.hit.normal)})
			order:   f32(cam.order)
		}
	}
	return out
}

struct CulledMesh {
	near   f32
	entity ecs.Entity
}

// mesh_ray_cast casts `ray` against the meshes (`Mesh3d`, `Mesh2d` or
// `SimplifiedMesh`) and returns the hits nearest first, up to and including the
// nearest one that `early_exit_test` accepts (Bevy's `MeshRayCast::cast_ray`).
pub fn mesh_ray_cast(w &ecs.World, ray shape.Ray3d, settings MeshRayCastSettings) []EntityRayHit {
	meshes := w.get_resource[asset.Assets[mesh.Mesh]]() or { return [] }
	aabb_cid := w.component_id[camera.Aabb]() or { return [] }
	m3_cid := w.component_id[mesh.Mesh3d]()
	m2_cid := w.component_id[mesh.Mesh2d]()
	simple_cid := w.component_id[SimplifiedMesh]()
	mut culled := []CulledMesh{}
	for e in w.entities_with_id(aabb_cid) {
		mut is_mesh := false
		for cid in [m3_cid, m2_cid, simple_cid] {
			if c := cid {
				if w.get_by_id(e, c) != none {
					is_mesh = true
				}
			}
		}
		if !is_mesh {
			continue
		}
		should := match settings.visibility {
			.any {
				true
			}
			.visible {
				if v := w.get[camera.InheritedVisibility](e) { v.get() } else { false }
			}
			.visible_in_view {
				if v := w.get[camera.ViewVisibility](e) { v.get() } else { false }
			}
		}
		if !should {
			continue
		}
		aabb := w.get[camera.Aabb](e) or { continue }
		tf := w.get[transform.GlobalTransform](e) or { continue }
		box := shape.Aabb3d{aabb.center - aabb.half_extents, aabb.center + aabb.half_extents}
		if d := ray_aabb_intersection_3d(ray, box, tf.affine) {
			culled << CulledMesh{d, e}
		}
	}
	culled.sort_with_compare(fn (a &CulledMesh, b &CulledMesh) int {
		return if a.near < b.near {
			-1
		} else if a.near > b.near {
			1
		} else {
			0
		}
	})
	mut nearest_blocking := math.f32_infinity
	mut hits := []EntityRayHit{}
	for c in culled {
		if pf := settings.picking {
			if !pf.keep(c.entity) {
				continue
			}
		} else if f := settings.filter {
			if !f(c.entity) {
				continue
			}
		}
		mut handle := ?asset.Handle[mesh.Mesh](none)
		mut is_2d := false
		if s := w.get[SimplifiedMesh](c.entity) {
			handle = s.handle
		} else if m := w.get[mesh.Mesh3d](c.entity) {
			handle = m.handle
		} else if m := w.get[mesh.Mesh2d](c.entity) {
			handle = m.handle
			is_2d = true
		}
		if w.get[mesh.Mesh2d](c.entity) != none {
			is_2d = true
		}
		h := handle or { continue }
		if c.near > nearest_blocking {
			continue
		}
		m := meshes.get_handle(h) or { continue }
		tf := w.get[transform.GlobalTransform](c.entity) or { continue }
		backfaces := if w.get[RayCastBackfaces](c.entity) != none || is_2d {
			Backfaces.include
		} else {
			Backfaces.cull
		}
		hit := ray_intersection_over_mesh(m, tf.affine, ray, backfaces) or { continue }
		exits := if pf := settings.picking {
			pf.blocks(c.entity)
		} else if t := settings.early_exit_test {
			t(c.entity)
		} else {
			true
		}
		if exits && hit.distance < nearest_blocking {
			nearest_blocking = hit.distance
		}
		hits << EntityRayHit{c.entity, hit}
	}
	mut kept := hits.filter(it.hit.distance <= nearest_blocking)
	kept.sort_with_compare(fn (a &EntityRayHit, b &EntityRayHit) int {
		return if a.hit.distance < b.hit.distance {
			-1
		} else if a.hit.distance > b.hit.distance {
			1
		} else {
			0
		}
	})
	return kept
}

// ray_intersection_over_mesh casts a world ray against a triangle-list mesh
// drawn with `tf` (Bevy's `ray_intersection_over_mesh`).
pub fn ray_intersection_over_mesh(m &mesh.Mesh, tf math.Affine3A, ray shape.Ray3d, cull Backfaces) ?RayMeshHit {
	if m.primitive_topology != .triangle_list {
		return none
	}
	pv := m.attribute(mesh.attribute_position)?
	positions := pv.as_float3()?
	mut normals := ?[][3]f32(none)
	if nv := m.attribute(mesh.attribute_normal) {
		normals = nv.as_float3()
	}
	mut uvs := ?[][2]f32(none)
	if uv := m.attribute(mesh.attribute_uv_0) {
		uvs = uv.as_float2()
	}
	mut indices := ?[]u32(none)
	if ix := m.indices() {
		indices = if ix.format == .uint16 { ix.u16s.map(u32(it)) } else { ix.u32s }
	}
	return ray_mesh_intersection(ray, tf, positions, normals, indices, uvs, cull)
}

fn vec3_of(a [3]f32) math.Vec3 {
	return math.vec3(a[0], a[1], a[2])
}

// ray_mesh_intersection is Bevy's `ray_mesh_intersection`: the nearest
// triangle the ray hits, in world space.
pub fn ray_mesh_intersection(world_ray shape.Ray3d, mesh_transform math.Affine3A, positions [][3]f32, vertex_normals ?[][3]f32, indices ?[]u32, uvs ?[][2]f32, backface_culling Backfaces) ?RayMeshHit {
	world_to_mesh := mesh_transform.inverse()
	dir := math.dir3(world_to_mesh.transform_vector3(world_ray.direction.as_vec3())) or { return none }
	ray := shape.Ray3d{world_to_mesh.transform_point3(world_ray.origin), dir}
	mut closest := math.f32_max
	mut best_tri := -1
	mut best := RayTriangleHit{}
	mut tri_count := 0
	if idx := indices {
		if idx.len % 3 != 0 {
			return none
		}
		tri_count = idx.len / 3
	} else {
		tri_count = positions.len / 3
	}
	for t in 0 .. tri_count {
		ia, ib, ic := tri_corners(indices, t)
		if ia >= positions.len || ib >= positions.len || ic >= positions.len {
			continue
		}
		tri := [vec3_of(positions[ia]), vec3_of(positions[ib]), vec3_of(positions[ic])]!
		hit := ray_triangle_intersection(ray, tri, backface_culling) or { continue }
		if hit.distance >= 0 && hit.distance < closest {
			closest = hit.distance
			best_tri = t
			best = hit
		}
	}
	if best_tri < 0 {
		return none
	}
	ia, ib, ic := tri_corners(indices, best_tri)
	tri := [vec3_of(positions[ia]), vec3_of(positions[ib]), vec3_of(positions[ic])]!
	point := ray.get_point(best.distance)
	u := best.u
	v := best.v
	bw := 1 - u - v
	barycentric := math.vec3(bw, u, v)
	mut normal := (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalize()
	if ns := vertex_normals {
		if ia < ns.len && ib < ns.len && ic < ns.len {
			normal = vec3_of(ns[ib]).mul_scalar(u) + vec3_of(ns[ic]).mul_scalar(v) +
				vec3_of(ns[ia]).mul_scalar(bw)
		}
	}
	mut uv := ?math.Vec2(none)
	if us := uvs {
		if ia < us.len && ib < us.len && ic < us.len {
			uv = math.vec2(us[ia][0], us[ia][1]).mul_scalar(bw) + math.vec2(us[ib][0], us[ib][1]).mul_scalar(u) +
				math.vec2(us[ic][0], us[ic][1]).mul_scalar(v)
		}
	}
	return RayMeshHit{
		point:              mesh_transform.transform_point3(point)
		normal:             mesh_transform.transform_vector3(normal)
		uv:                 uv
		barycentric_coords: barycentric
		distance:           mesh_transform.transform_vector3(ray.direction.as_vec3().mul_scalar(best.distance)).length()
		triangle:           [mesh_transform.transform_point3(tri[0]),
			mesh_transform.transform_point3(tri[1]), mesh_transform.transform_point3(tri[2])]!
		triangle_index:     best_tri
	}
}

fn tri_corners(indices ?[]u32, t int) (int, int, int) {
	if idx := indices {
		return int(idx[t * 3]), int(idx[t * 3 + 1]), int(idx[t * 3 + 2])
	}
	return t * 3, t * 3 + 1, t * 3 + 2
}

// ray_triangle_intersection is Möller–Trumbore (Bevy's
// `ray_triangle_intersection`).
pub fn ray_triangle_intersection(ray shape.Ray3d, triangle [3]math.Vec3, backface_culling Backfaces) ?RayTriangleHit {
	v0_v1 := triangle[1] - triangle[0]
	v0_v2 := triangle[2] - triangle[0]
	d := ray.direction.as_vec3()
	p_vec := d.cross(v0_v2)
	det := v0_v1.dot(p_vec)
	match backface_culling {
		.cull {
			if det < f32_epsilon {
				return none
			}
		}
		.include {
			abs_det := if det < 0 { -det } else { det }
			if abs_det < f32_epsilon {
				return none
			}
		}
	}
	inv := 1 / det
	t_vec := ray.origin - triangle[0]
	u := t_vec.dot(p_vec) * inv
	if u < 0 || u > 1 {
		return none
	}
	q_vec := t_vec.cross(v0_v1)
	v := d.dot(q_vec) * inv
	if v < 0 || u + v > 1 {
		return none
	}
	return RayTriangleHit{
		distance: v0_v2.dot(q_vec) * inv
		u:        u
		v:        v
	}
}

// ray_aabb_intersection_3d returns the distance along `ray` to the box drawn
// with `model_to_world`, or none if it misses (Bevy's
// `ray_aabb_intersection_3d`).
pub fn ray_aabb_intersection_3d(ray shape.Ray3d, aabb shape.Aabb3d, model_to_world math.Affine3A) ?f32 {
	world_to_model := model_to_world.inverse()
	dv := ray.direction.as_vec3()
	d := world_to_model.transform_vector3(dv)
	o := world_to_model.transform_point3(ray.origin)
	r := d.recip()
	mn := aabb.min.to_vec3()
	mx := aabb.max.to_vec3()
	// glam's `signum` is 1 for +0.0, so +0.0 counts as positive.
	px, py, pz := sign_positive(d.x), sign_positive(d.y), sign_positive(d.z)
	lo := math.vec3(if px { mn.x } else { mx.x }, if py { mn.y } else { mx.y }, if pz {
		mn.z
	} else {
		mx.z
	})
	hi := math.vec3(if px { mx.x } else { mn.x }, if py { mx.y } else { mn.y }, if pz {
		mx.z
	} else {
		mn.z
	})
	tmin_v := (lo - o) * r
	tmax_v := (hi - o) * r
	mut tmin := tmin_v.max_element()
	if tmin < 0 {
		tmin = 0
	}
	tmax := tmax_v.min_element()
	if tmin <= tmax {
		return tmin
	}
	return none
}

fn sign_positive(x f32) bool {
	bits := unsafe { *(&u32(&x)) }
	return bits >> 31 == 0
}

// f32_epsilon is Rust's `f32::EPSILON`.
const f32_epsilon = f32(1.1920929e-07)
