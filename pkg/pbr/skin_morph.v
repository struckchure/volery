module pbr

import math as stdmath
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.transform

// Skinning and morph targets on the render side (Bevy's
// `bevy_pbr::render::skin` and `morph`, storage-buffer path): every frame
// the joint matrices of each visible skinned mesh and the weights of each
// morphed mesh go into two storage buffers (views 17 and 18); the mesh
// uniform's `current_skin_index` / `morph_descriptor_index` point into
// them, so instances of one mesh still batch. A mesh's displacements are
// its own storage buffer (`render.GpuMorphTargets`, view 19). GL 4.1 has
// no storage buffers: there the same bytes are data textures in the same
// views, read in the vertex stage through a nearest sampler in slot 3
// (SKINS_USE_UNIFORM_BUFFERS, pbr::render::deform_textures).

// no_index is u32::MAX, "no skin" / "no morph weights" in the mesh uniform.
pub const no_index = u32(0xffff_ffff)

const no_component = ecs.ComponentId(0xffff_ffff)

// SkinMorphData is the frame's joint matrices and morph weights.
@[heap]
pub struct SkinMorphData {
mut:
	skinned       ecs.ComponentId
	mesh_weights  ecs.ComponentId
	morph_weights ecs.ComponentId
	gt            ecs.ComponentId
	ready         bool
	joints        []math.Mat4
	weights       []f32
	joint_buffer  &render.StorageData = render.StorageData.new('skin_joint_matrices')
	weight_buffer &render.StorageData = render.StorageData.new('morph_weights')
	// track_previous keeps last frame's joints and weights (Bevy's previous
	// skin and morph buffers, for motion vectors) in parallel buffers at the
	// same offsets: an entity seen for the first time uses this frame's.
	track_previous     bool
	prev_joints        []math.Mat4
	prev_weights       []f32
	last_joints        map[u64][]math.Mat4
	last_weights       map[u64][]f32
	frame_joints       map[u64][]math.Mat4
	frame_weights      map[u64][]f32
	prev_joint_buffer  &render.StorageData = render.StorageData.new('skin_previous_joint_matrices')
	prev_weight_buffer &render.StorageData = render.StorageData.new('morph_previous_weights')
	// sampler reads the data textures on GL 4.1 (sampler slot 3).
	sampler ?render.Sampler
}

fn (mut d SkinMorphData) init(main &ecs.World) {
	if d.ready {
		return
	}
	d.skinned = main.component_id[mesh.SkinnedMesh]() or { no_component }
	d.gt = main.component_id[transform.GlobalTransform]() or { no_component }
	d.mesh_weights = main.component_id[mesh.MeshMorphWeights]() or { no_component }
	d.morph_weights = main.component_id[mesh.MorphWeights]() or { no_component }
	d.ready = true
}

fn (mut d SkinMorphData) clear() {
	d.joints.clear()
	d.weights.clear()
	if d.track_previous {
		d.last_joints = d.frame_joints.move()
		d.last_weights = d.frame_weights.move()
		d.prev_joints.clear()
		d.prev_weights.clear()
	}
	// The morph component ids may be registered after the first frame.
	d.ready = false
}

// extract_skin returns the offset of entity `e`'s joint matrices (Bevy's
// `extract_skins`), or `no_index` without a skin.
fn (mut d SkinMorphData) extract_skin(main &ecs.World, e ecs.Entity) u32 {
	if !d.ready || d.skinned == no_component || d.gt == no_component {
		return no_index
	}
	sp := main.get_by_id(e, d.skinned) or { return no_index }
	skin := unsafe { &mesh.SkinnedMesh(sp) }
	r := main.get_resource[asset.Assets[mesh.SkinnedMeshInverseBindposes]]() or {
		return no_index
	}
	poses := unsafe { &asset.Assets[mesh.SkinnedMeshInverseBindposes](r) }
	bindposes := poses.get(skin.inverse_bindposes.id) or { return no_index }
	mut world := []math.Mat4{cap: skin.joints.len}
	for j in skin.joints {
		gp := main.get_by_id(j, d.gt) or { return no_index }
		world << math.mat4_from_affine3a(unsafe { &transform.GlobalTransform(gp) }.affine)
	}
	offset := u32(d.joints.len)
	current := mesh.joint_matrices(world, bindposes.bindposes)
	d.joints << current
	if d.track_previous {
		key := e.to_bits()
		last := d.last_joints[key] or { current }
		d.prev_joints << if last.len == current.len { last } else { current }
		d.frame_joints[key] = current
	}
	return offset
}

// extract_morph writes entity `e`'s morph descriptor and weights (Bevy's
// `extract_morphs`) and returns its index, or `no_index`. The weights
// come from `MeshMorphWeights` (its own or the referenced entity's
// `MorphWeights`), or from a `MorphWeights` on the entity itself.
fn (mut d SkinMorphData) extract_morph(main &ecs.World, e ecs.Entity, mesh_key string) u32 {
	if !d.ready {
		return no_index
	}
	gm := render.render_assets[render.GpuMesh]().get_by_key(mesh_key) or { return no_index }
	targets := gm.morph_targets or { return no_index }
	mut weights := []f32{}
	mut found := false
	if d.mesh_weights != no_component {
		if p := main.get_by_id(e, d.mesh_weights) {
			mmw := unsafe { &mesh.MeshMorphWeights(p) }
			if r := mmw.reference {
				if d.morph_weights != no_component {
					if q := main.get_by_id(r, d.morph_weights) {
						weights = unsafe { &mesh.MorphWeights(q) }.weights
						found = true
					}
				}
			} else {
				weights = mmw.weights
				found = true
			}
		}
	}
	if !found && d.morph_weights != no_component {
		if q := main.get_by_id(e, d.morph_weights) {
			weights = unsafe { &mesh.MorphWeights(q) }.weights
			found = true
		}
	}
	if !found {
		return no_index
	}
	n := if weights.len < targets.target_count { weights.len } else { targets.target_count }
	index := u32(d.weights.len)
	header := [f32_bits(u32(n)), f32_bits(u32(gm.vertex_count)), f32(0), 0]
	d.weights << header
	d.weights << weights[..n]
	if d.track_previous {
		key := e.to_bits()
		current := weights[..n].clone()
		last := d.last_weights[key] or { current }
		d.prev_weights << header
		d.prev_weights << if last.len == current.len { last } else { current }
		d.frame_weights[key] = current
	}
	return index
}

fn f32_bits(u u32) f32 {
	return unsafe { *(&f32(&u)) }
}

// upload writes the frame's buffers. Each always holds something (an
// identity joint, an empty descriptor), so a skinned or morphed pipeline
// drawing an instance without a skin or weights this frame still has
// valid bindings; the shader then leaves the vertex as it is.
fn (mut d SkinMorphData) upload() ! {
	if !storage_dialect() && d.sampler == none {
		d.sampler = render.create_sampler(render.SamplerDescriptor{
			min_filter:    .nearest
			mag_filter:    .nearest
			mipmap_filter: .nearest
		})!
	}
	if d.joints.len == 0 {
		d.joints << math.mat4_identity
	}
	if d.weights.len == 0 {
		d.weights << [f32(0), 0, 0, 0]
	}
	d.joint_buffer.write(unsafe { (&u8(d.joints.data)).vbytes(d.joints.len * int(sizeof(math.Mat4))) })!
	d.weight_buffer.write(unsafe { (&u8(d.weights.data)).vbytes(d.weights.len * 4) })!
	if d.track_previous {
		if d.prev_joints.len == 0 {
			d.prev_joints << math.mat4_identity
		}
		if d.prev_weights.len == 0 {
			d.prev_weights << [f32(0), 0, 0, 0]
		}
		d.prev_joint_buffer.write(unsafe { (&u8(d.prev_joints.data)).vbytes(d.prev_joints.len * int(sizeof(math.Mat4))) })!
		d.prev_weight_buffer.write(unsafe { (&u8(d.prev_weights.data)).vbytes(d.prev_weights.len * 4) })!
	}
}

// bind sets views 17-19 for an instance: the joint buffer for a skinned
// layout, the weights and the mesh's displacements for a mesh with morph
// targets, or empty views, as sokol needs the bindings to match the
// pipeline exactly. On GL 4.1 they are data textures, read through the
// sampler in slot 3.
fn (d &SkinMorphData) bind(mut pass render.TrackedRenderPass, gm &render.GpuMesh) {
	mut joints := render.StorageData{}.view()
	mut weights := joints
	mut targets := joints
	skinned := skinned_layout(&gm.layout)
	if skinned {
		joints = d.joint_buffer.view()
	}
	if t := gm.morph_targets {
		weights = d.weight_buffer.view()
		targets = t.view
	}
	pass.set_view(17, joints)
	pass.set_view(18, weights)
	pass.set_view(19, targets)
	if skinned || gm.morph_targets != none {
		if s := d.sampler {
			pass.set_sampler(deform_sampler_slot, s.handle)
		}
	}
}

// bind_previous sets last frame's joints (view 16) and morph weights (view
// 15) for a motion-vector prepass draw; empty views without them.
fn (d &SkinMorphData) bind_previous(mut pass render.TrackedRenderPass, gm &render.GpuMesh) {
	mut joints := render.StorageData{}.view()
	mut weights := joints
	if d.track_previous {
		if skinned_layout(&gm.layout) {
			joints = d.prev_joint_buffer.view()
		}
		if _ := gm.morph_targets {
			weights = d.prev_weight_buffer.view()
		}
	}
	pass.set_view(16, joints)
	pass.set_view(15, weights)
}

fn (mut d SkinMorphData) release() {
	d.joint_buffer.destroy()
	d.weight_buffer.destroy()
	d.prev_joint_buffer.destroy()
	d.prev_weight_buffer.destroy()
	if s := d.sampler {
		s.destroy()
	}
	d.sampler = none
}

// skinned_layout reports whether a vertex layout has joint indices and
// weights (Bevy's `is_skinned`).
pub fn skinned_layout(layout &mesh.MeshVertexBufferLayout) bool {
	return layout.contains(mesh.attribute_joint_index.id)
		&& layout.contains(mesh.attribute_joint_weight.id)
}

// SkinnedMeshBounds are the bounds, in each joint's bind space, of the
// vertices the joint moves (Bevy 0.20's `SkinnedMeshBounds`): a skinned
// mesh's box follows its joints instead of its bind pose.
pub struct SkinnedMeshBounds {
pub:
	joints []int // joint index of each box
	boxes  []camera.Aabb
}

// skinned_mesh_bounds computes the per-joint bounds of a mesh (Bevy's
// `SkinnedMeshBounds::from_mesh`), or none without positions and joints.
pub fn skinned_mesh_bounds(m &mesh.Mesh, bindposes []math.Mat4) ?SkinnedMeshBounds {
	pos := m.attribute(mesh.attribute_position)?
	idx := m.attribute(mesh.attribute_joint_index)?
	wts := m.attribute(mesh.attribute_joint_weight)?
	positions := pos.as_float3()?
	weights := wts.as_float4()?
	if idx.format != .uint16x4 || idx.data.len < positions.len * 8 || weights.len < positions.len {
		return none
	}
	joint_of := fn [idx] (v int, k int) int {
		o := v * 8 + k * 2
		return int(u16(idx.data[o]) | (u16(idx.data[o + 1]) << 8))
	}
	mut mins := map[int]math.Vec3{}
	mut maxs := map[int]math.Vec3{}
	for v, p in positions {
		for k in 0 .. 4 {
			if weights[v][k] <= 0 {
				continue
			}
			j := joint_of(v, k)
			ib := if j < bindposes.len { bindposes[j] } else { math.mat4_identity }
			q := ib.transform_point3(math.vec3(p[0], p[1], p[2]))
			if j in mins {
				mins[j] = mins[j].min(q)
				maxs[j] = maxs[j].max(q)
			} else {
				mins[j] = q
				maxs[j] = q
			}
		}
	}
	mut keys := mins.keys()
	keys.sort()
	mut boxes := []camera.Aabb{cap: keys.len}
	for j in keys {
		boxes << camera.Aabb.from_min_max(mins[j], maxs[j])
	}
	return SkinnedMeshBounds{keys, boxes}
}

// world_bounds returns the box, in the skinned entity's local space, of
// the joint boxes moved by the joints' world matrices (Bevy's
// `update_skinned_mesh_bounds`).
pub fn (b &SkinnedMeshBounds) world_bounds(joint_world []math.Mat4, entity_world math.Mat4) ?camera.Aabb {
	inv := entity_world.inverse()
	mut lo := math.vec3_splat(f32(stdmath.inf(1)))
	mut hi := math.vec3_splat(f32(stdmath.inf(-1)))
	mut any := false
	for i, j in b.joints {
		if j >= joint_world.len {
			continue
		}
		m := inv.mul_mat4(joint_world[j])
		c := b.boxes[i].center.to_vec3()
		e := b.boxes[i].half_extents.to_vec3()
		for corner in 0 .. 8 {
			p := math.vec3(c.x + if corner & 1 != 0 { e.x } else { -e.x }, c.y + if corner & 2 != 0 {
				e.y
			} else {
				-e.y
			}, c.z + if corner & 4 != 0 { e.z } else { -e.z })
			q := m.transform_point3(p)
			lo = lo.min(q)
			hi = hi.max(q)
			any = true
		}
	}
	if !any {
		return none
	}
	return camera.Aabb.from_min_max(lo, hi)
}

// UpdateSkinnedMeshBounds refreshes the `Aabb` of skinned meshes from
// their joints every frame, after `calculate_bounds` (Bevy's
// `update_skinned_mesh_bounds`, which runs for meshes with
// `DynamicSkinnedMeshBounds`; here for every skinned mesh).
pub struct UpdateSkinnedMeshBounds {
mut:
	world ecs.WorldAccess
	cache map[string]SkinnedMeshBounds
}

fn (mut s UpdateSkinnedMeshBounds) run() ! {
	mut w := s.world.get_mut()
	skinned := w.component_id[mesh.SkinnedMesh]() or { return }
	mr := w.get_resource[asset.Assets[mesh.Mesh]]() or { return }
	meshes := unsafe { &asset.Assets[mesh.Mesh](mr) }
	br := w.get_resource[asset.Assets[mesh.SkinnedMeshInverseBindposes]]() or { return }
	poses := unsafe { &asset.Assets[mesh.SkinnedMeshInverseBindposes](br) }
	m3d := w.register_component[mesh.Mesh3d]()
	gt := w.register_component[transform.GlobalTransform]()
	aabb := w.register_component[camera.Aabb]()
	for e in w.entities_with_id(skinned) {
		mp := w.get_by_id(e, m3d) or { continue }
		handle := unsafe { &mesh.Mesh3d(mp) }.handle
		skin := unsafe { &mesh.SkinnedMesh(w.get_by_id(e, skinned) or { continue }) }
		bindposes := poses.get(skin.inverse_bindposes.id) or { continue }
		key := '${render.asset_key(handle.id)}:${meshes.revision(handle.id) or { 0 }}:${render.asset_key(skin.inverse_bindposes.id)}'
		mut bounds := s.cache[key] or {
			m := meshes.get(handle.id) or { continue }
			b := skinned_mesh_bounds(m, bindposes.bindposes) or { continue }
			s.cache[key] = b
			b
		}
		mut joint_world := []math.Mat4{cap: skin.joints.len}
		for j in skin.joints {
			p := w.get_by_id(j, gt) or { break }
			joint_world << math.mat4_from_affine3a(unsafe { &transform.GlobalTransform(p) }.affine)
		}
		ep := w.get_by_id(e, gt) or { continue }
		entity_world := math.mat4_from_affine3a(unsafe { &transform.GlobalTransform(ep) }.affine)
		box := bounds.world_bounds(joint_world, entity_world) or { continue }
		if p := w.get_mut_by_id(e, aabb) {
			unsafe {
				*(&camera.Aabb(p)) = box
			}
		} else {
			w.insert(e, box) or {}
		}
	}
}

// SkinningPlugin adds the skinned-mesh bounds system (part of Bevy's
// `SkinningPlugin`; the joint upload is in the mesh material pipeline).
pub struct SkinningPlugin {}

// build adds the system in `PostUpdate`, after `calculate_bounds`.
pub fn (p SkinningPlugin) build(mut a app.App) {
	a.add_systems(app.post_update, ecs.system(UpdateSkinnedMeshBounds{}).after(ecs.set(camera.VisibilitySystems.calculate_bounds)).before(ecs.set(camera.VisibilitySystems.check_visibility)))
}
