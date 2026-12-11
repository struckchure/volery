module solari

import math as stdmath
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.light
import volery.pkg.log as vlog
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.transform

const logger = vlog.target('volery.solari')

const texture_none = u32(0xFFFFFFFF)

// Bevy's default `DirectionalLight::sun_disk_angular_size` (the sun's).
const sun_disk_angular_size = f32(0.00930842)

// --- Main-world snapshot ----------------------------------------------------

struct MeshSnap {
	positions []math.Vec3
	packed    []f32 // 12 floats per vertex: position, normal, uv, tangent
	indices   []u32
}

struct MaterialSnap {
	base_color           math.Vec3
	emissive             math.Vec3
	perceptual_roughness f32
	metallic             f32
	reflectance          f32
	// image keys, '' for none
	base_color_texture         string
	emissive_texture           string
	metallic_roughness_texture string
	normal_map_texture         string
	revision                   u64 // the material asset's revision
	// pending is set while a texture the material names is not loaded:
	// the material is snapshotted again until it is.
	pending bool
}

struct InstanceSnap {
	mesh         u64
	material     u64
	material_rev u64
	rows         [12]f32 // the affine transform's 3x4 rows
}

struct DirectionalSnap {
	direction_to_light math.Vec3
	luminance          math.Vec3
	cos_theta_max      f32
	inverse_pdf        f32
}

// SceneSnapshot is the main world's raytracing scene for the render side
// (written in `Last`, read at the start of the render schedule).
struct SceneSnapshot {
mut:
	instances   []InstanceSnap
	meshes      map[u64]MeshSnap
	materials   map[u64]MaterialSnap
	uuid_keys   map[string]u64  // keys of UUID asset ids
	images      map[string][]u8 // rgba8 at texture_size², by image key
	directional []DirectionalSnap
	cameras     map[u64]bool // pathtracer cameras by entity bits: reset requested
	geometry    int          // bumps when the mesh set changes
	textures    int          // bumps when the image set changes
	size        int          // texture layer size
	// version bumps when anything the render side uploads changed; a
	// still scene is built once, not every frame.
	version int
}

fn asset_key[A](id asset.AssetId[A]) string {
	return '${id.index}/${id.uuid}'
}

// id_key is an asset id as a map key without formatting a string each
// frame: generation and index, or a number handed out per UUID (top bit
// set, so the two never meet).
fn id_key[A](id asset.AssetId[A], mut uuid_keys map[string]u64) u64 {
	if !id.is_uuid() {
		return (u64(id.index.generation) << 32) | u64(id.index.index)
	}
	if k := uuid_keys[id.uuid] {
		return k
	}
	k := (u64(1) << 63) | u64(uuid_keys.len)
	uuid_keys[id.uuid] = k
	return k
}

struct RtItem {
	entity   ecs.Entity
	rt       &RaytracingMesh3d
	material &pbr.MeshMaterial3d[pbr.StandardMaterial]
	xf       &transform.GlobalTransform
}

struct DirItem {
	dir &light.DirectionalLight
	xf  &transform.GlobalTransform
}

struct PtItem {
	entity ecs.Entity
	pt     ecs.Mut[Pathtracer]
}

struct SnapshotScene {
	state voidptr
mut:
	items     ecs.Query[RtItem]
	dirs      ecs.Query[DirItem]
	cams      ecs.Query[PtItem]
	meshes    ecs.Res[asset.Assets[mesh.Mesh]]
	materials ecs.Res[asset.Assets[pbr.StandardMaterial]]
	images    ecs.Res[asset.Assets[image.Image]]
}

// run compares the scene with last frame's snapshot instance by instance
// and bumps `version` only on a difference: Bevy rebuilds its TLAS and
// binding buffers each frame on the GPU, but here a TLAS build waits for the
// GPU and packing 8,000 instances costs milliseconds, so a still scene
// skips both.
fn (mut s SnapshotScene) run() ! {
	mut snap := unsafe { &SceneSnapshot(s.state) }
	meshes := s.meshes.get()
	materials := s.materials.get()
	images := s.images.get()
	mut changed := false
	mut n := 0
	for item in s.items.iter() {
		mkey := id_key(item.rt.mesh.id, mut snap.uuid_keys)
		if mkey !in snap.meshes {
			m := meshes.get(item.rt.mesh.id) or { continue } // not loaded yet
			snap.meshes[mkey] = snapshot_mesh(m) or {
				logger.warn_once('RaytracingMesh3d mesh ${asset_key(item.rt.mesh.id)} skipped: ${err.msg()}')
				continue
			}
			snap.geometry++
		}
		matkey := id_key(item.material.handle.id, mut snap.uuid_keys)
		rev := materials.revision(item.material.handle.id) or { continue }
		a := item.xf.affine
		inst := InstanceSnap{
			mesh:         mkey
			material:     matkey
			material_rev: rev
			rows:         [a.matrix3.x_axis.x, a.matrix3.y_axis.x, a.matrix3.z_axis.x, a.translation.x,
				a.matrix3.x_axis.y, a.matrix3.y_axis.y, a.matrix3.z_axis.y, a.translation.y,
				a.matrix3.x_axis.z, a.matrix3.y_axis.z, a.matrix3.z_axis.z, a.translation.z]!
		}
		had := matkey in snap.materials
		old := snap.materials[matkey] or { MaterialSnap{} }
		if n < snap.instances.len && same_instance(snap.instances[n], inst) && !old.pending {
			n++
			continue
		}
		if !had || old.revision != rev || old.pending {
			mat := materials.get(item.material.handle.id) or { continue }
			snap.materials[matkey] = MaterialSnap{
				...snap.snapshot_material(mat, images)
				revision: rev
			}
		}
		if had && n < snap.instances.len && same_instance(snap.instances[n], inst)
			&& snap.materials[matkey] == old {
			// Still waiting for a texture: nothing to upload yet.
			n++
			continue
		}
		if n < snap.instances.len {
			snap.instances[n] = inst
		} else {
			snap.instances << inst
		}
		n++
		changed = true
	}
	if n != snap.instances.len {
		snap.instances.trim(n)
		changed = true
	}
	old_dirs := snap.directional.clone()
	snap.directional.clear()
	for d in s.dirs.iter() {
		cos_theta_max := f32(stdmath.cos(sun_disk_angular_size / 2.0))
		solid_angle := f32(2.0 * stdmath.pi) * (1.0 - cos_theta_max)
		c := d.dir.color.to_linear().to_vec3()
		back := d.xf.forward().mul_scalar(-1)
		snap.directional << DirectionalSnap{
			direction_to_light: back
			luminance:          c.mul_scalar(d.dir.illuminance / solid_angle)
			cos_theta_max:      cos_theta_max
			inverse_pdf:        solid_angle
		}
	}
	if old_dirs != snap.directional {
		changed = true
	}
	if changed {
		snap.version++
	}
	snap.cameras.clear()
	for mut c in s.cams.iter_mut() {
		mut pt := c.pt.get_mut()
		snap.cameras[c.entity.to_bits()] = pt.reset
		pt.reset = false
	}
}

fn same_instance(a &InstanceSnap, b &InstanceSnap) bool {
	if a.mesh != b.mesh || a.material != b.material || a.material_rev != b.material_rev {
		return false
	}
	for i in 0 .. 12 {
		if a.rows[i] != b.rows[i] {
			return false
		}
	}
	return true
}

// snapshot_mesh packs a triangle-list mesh: positions, normals, UVs and
// tangents (zero without them; normal maps then do nothing useful).
fn snapshot_mesh(m &mesh.Mesh) !MeshSnap {
	if m.primitive_topology != .triangle_list {
		return error('not a triangle list')
	}
	pos := (m.attribute(mesh.attribute_position) or { return error('no positions') }).as_float3() or {
		return error('positions are not float3')
	}
	nrm := if v := m.attribute(mesh.attribute_normal) {
		v.as_float3() or { [][3]f32{} }
	} else {
		[][3]f32{}
	}
	uvs := if v := m.attribute(mesh.attribute_uv_0) {
		v.as_float2() or { [][2]f32{} }
	} else {
		[][2]f32{}
	}
	tan := if v := m.attribute(mesh.attribute_tangent) {
		v.as_float4() or { [][4]f32{} }
	} else {
		[][4]f32{}
	}
	mut positions := []math.Vec3{cap: pos.len}
	mut packed := []f32{cap: pos.len * 12}
	for i, p in pos {
		positions << math.Vec3{p[0], p[1], p[2]}
		n := if i < nrm.len { nrm[i] } else { [f32(0), 1, 0]! }
		uv := if i < uvs.len { uvs[i] } else { [f32(0), 0]! }
		t := if i < tan.len { tan[i] } else { [f32(1), 0, 0, 1]! }
		packed << [p[0], p[1], p[2], n[0], n[1], n[2], uv[0], uv[1], t[0], t[1], t[2], t[3]]
	}
	indices := if ix := m.indices() {
		ix.to_u32()
	} else {
		mut seq := []u32{len: pos.len}
		for i in 0 .. pos.len {
			seq[i] = u32(i)
		}
		seq
	}
	if indices.len < 3 || indices.len % 3 != 0 {
		return error('${indices.len} indices are not whole triangles')
	}
	return MeshSnap{positions, packed, indices}
}

fn (mut snap SceneSnapshot) snapshot_material(m &pbr.StandardMaterial, images &asset.Assets[image.Image]) MaterialSnap {
	base := m.base_color.to_linear().to_vec3()
	base_color_texture := snap.snapshot_image(m.base_color_texture, images)
	emissive_texture := snap.snapshot_image(m.emissive_texture, images)
	metallic_roughness_texture := snap.snapshot_image(m.metallic_roughness_texture, images)
	normal_map_texture := snap.snapshot_image(m.normal_map_texture, images)
	return MaterialSnap{
		base_color:                 base
		emissive:                   m.emissive.to_vec3()
		perceptual_roughness:       m.perceptual_roughness
		metallic:                   m.metallic
		reflectance:                m.reflectance
		base_color_texture:         base_color_texture
		emissive_texture:           emissive_texture
		metallic_roughness_texture: metallic_roughness_texture
		normal_map_texture:         normal_map_texture
		pending:                    texture_pending(m.base_color_texture, base_color_texture)
			|| texture_pending(m.emissive_texture, emissive_texture)
			|| texture_pending(m.metallic_roughness_texture, metallic_roughness_texture)
			|| texture_pending(m.normal_map_texture, normal_map_texture)
	}
}

// texture_pending reports whether a material names a texture whose snapshot
// is not there yet ('' while the image is not loaded).
fn texture_pending(t ?pbr.MaterialTexture, key string) bool {
	if _ := t {
		return key == ''
	}
	return false
}

// snapshot_image resamples a material texture to one layer (nearest texel,
// raw bytes: sRGB stays sRGB, decoded in the shader) the first time it is
// seen; '' when there is none or it is not loaded.
fn (mut snap SceneSnapshot) snapshot_image(t ?pbr.MaterialTexture, images &asset.Assets[image.Image]) string {
	tex := t or { return '' }
	key := asset_key(tex.handle.id)
	if key in snap.images {
		return key
	}
	img := images.get(tex.handle.id) or { return '' }
	n := snap.size
	mut out := []u8{len: n * n * 4}
	for y in 0 .. n {
		sy := u32(y * int(img.height) / n)
		for x in 0 .. n {
			px := img.pixel_rgba8(u32(x * int(img.width) / n), sy)
			o := (y * n + x) * 4
			out[o] = px[0]
			out[o + 1] = px[1]
			out[o + 2] = px[2]
			out[o + 3] = px[3]
		}
	}
	snap.images[key] = out
	snap.textures++
	return key
}

// --- Render side ------------------------------------------------------------

struct MeshRange {
	vertex_offset  u32
	index_offset   u32
	triangle_count u32
}

// RaytracingScene is the render side (Bevy's `BlasManager` and
// `RaytracingSceneBindings`): BLASes by mesh, this frame's TLAS, and the
// buffers and texture the shaders read.
struct RaytracingScene {
mut:
	snap     &SceneSnapshot
	disabled bool
	blas     map[u64]render.NativeBlas
	ranges   map[u64]MeshRange
	geometry int = -1
	version  int = -1 // the snapshot version the TLAS and buffers hold
	textures int = -1
	layers   map[string]int
	tlas     ?render.NativeTlas
	vertices ?render.NativeBuffer
	indices  ?render.NativeBuffer
	// per-frame buffers, grown as needed
	materials   ?render.NativeBuffer
	transforms  ?render.NativeBuffer
	instances   ?render.NativeBuffer
	lights      ?render.NativeBuffer
	directional ?render.NativeBuffer
	texture     ?render.Texture
	light_count int
	ready       bool // a TLAS and buffers exist this frame
}

fn (p RaytracingScenePlugin) build(mut a app.App) {
	size := if p.texture_size > 0 { p.texture_size } else { 1024 }
	snap := &SceneSnapshot{
		size: size
	}
	scene := &RaytracingScene{
		snap: snap
	}
	a.add_systems(app.last, ecs.system(SnapshotScene{
		state: snap
	}))
	mut sub := a.sub_app_mut(render.render_app)
	sub.add_systems(render.render_schedule, ecs.system(BuildRaytracingScene{
		scene: scene
	}).in_set(ecs.set(render.RenderSystems.extract_commands)))
	mut reg := unsafe { registry }
	reg.scene = scene
}

struct Registry {
mut:
	scene &RaytracingScene = unsafe { nil }
}

// registry lets the pathtracer find the scene its plugin built.
const registry = &Registry{}

// BuildRaytracingScene updates the GPU scene at the start of the render
// schedule: acceleration-structure builds wait for the GPU, which must
// happen before the frame's first pass is enqueued.
struct BuildRaytracingScene {
	scene voidptr
mut:
	main ecs.MainThread
}

fn (mut s BuildRaytracingScene) run() ! {
	mut scene := unsafe { &RaytracingScene(s.scene) }
	scene.update() or {
		logger.error('raytracing scene: ${err.msg()}')
		scene.ready = false
	}
}

fn (mut sc RaytracingScene) update() ! {
	sc.ready = false
	if sc.disabled || sc.snap.instances.len == 0 {
		return
	}
	// The device is set up with the first window's frame; until then there
	// are no native features to ask about.
	if !render.context().device.ready {
		return
	}
	if !render.native_supports(.ray_query) {
		logger.warn('RaytracingScenePlugin: this device has no ray tracing (native `ray_query`); the scene stays empty')
		sc.disabled = true
		return
	}
	snap := sc.snap
	if sc.version == snap.version && sc.tlas != none {
		sc.ready = true
		return
	}
	if sc.geometry != snap.geometry {
		sc.rebuild_geometry()!
		sc.geometry = snap.geometry
	}
	if sc.textures != snap.textures {
		sc.rebuild_textures()!
		sc.textures = snap.textures
	}
	// Materials, in the snapshot's key order.
	mut mat_ids := map[u64]u32{}
	mut mats := []u8{}
	mut keys := snap.materials.keys()
	keys.sort()
	for k in keys {
		m := snap.materials[k]
		mat_ids[k] = u32(mat_ids.len)
		put_u32s(mut mats, [sc.layer(m.normal_map_texture), sc.layer(m.base_color_texture),
			sc.layer(m.emissive_texture), sc.layer(m.metallic_roughness_texture)])
		put_f32s(mut mats, [m.base_color.x, m.base_color.y, m.base_color.z, m.perceptual_roughness,
			m.emissive.x, m.emissive.y, m.emissive.z, m.metallic, m.reflectance, 0, 0, 0])
	}
	// Instances, transforms, emissive lights; the TLAS.
	mut tlas_instances := []render.NativeTlasInstance{cap: snap.instances.len}
	mut rows := []u8{}
	mut geom := []u8{}
	mut lights := []u8{}
	mut light_count := 0
	for i, inst in snap.instances {
		r := sc.ranges[inst.mesh] or { continue }
		blas := unsafe { &sc.blas[inst.mesh] }
		mut affine := math.Affine3{}
		affine.matrix3.x_axis = math.Vec3{inst.rows[0], inst.rows[4], inst.rows[8]}
		affine.matrix3.y_axis = math.Vec3{inst.rows[1], inst.rows[5], inst.rows[9]}
		affine.matrix3.z_axis = math.Vec3{inst.rows[2], inst.rows[6], inst.rows[10]}
		affine.translation = math.Vec3{inst.rows[3], inst.rows[7], inst.rows[11]}
		tlas_instances << render.NativeTlasInstance{
			blas:      blas
			transform: affine
			user_id:   u32(i)
		}
		put_f32s(mut rows, inst.rows[..])
		mid := mat_ids[inst.material] or { 0 }
		put_u32s(mut geom, [r.vertex_offset, r.index_offset, r.triangle_count, mid])
		m := snap.materials[inst.material] or { MaterialSnap{} }
		if m.emissive.x > 0 || m.emissive.y > 0 || m.emissive.z > 0 {
			if r.triangle_count > 65535 {
				logger.warn_once('emissive mesh with more than 65535 triangles is not a light (Bevy panics)')
			} else {
				put_u32s(mut lights, [r.triangle_count << 1, u32(i), 0, 0])
				light_count++
			}
		}
	}
	mut dirs := []u8{}
	for i, d in snap.directional {
		put_u32s(mut lights, [u32(1), u32(i), 0, 0])
		light_count++
		put_f32s(mut dirs, [d.direction_to_light.x, d.direction_to_light.y, d.direction_to_light.z,
			d.cos_theta_max, d.luminance.x, d.luminance.y, d.luminance.z, d.inverse_pdf])
	}
	if tlas_instances.len == 0 {
		return
	}
	if old := sc.tlas {
		old.release()
	}
	sc.tlas = render.NativeTlas.build(tlas_instances)!
	sc.materials = upload(sc.materials, mats)!
	sc.transforms = upload(sc.transforms, rows)!
	sc.instances = upload(sc.instances, geom)!
	sc.lights = upload(sc.lights, lights)!
	sc.directional = upload(sc.directional, dirs)!
	sc.light_count = light_count
	sc.ready = true
	sc.version = snap.version
}

// rebuild_geometry concatenates every mesh into the vertex and index
// buffers and builds the BLASes of new meshes.
fn (mut sc RaytracingScene) rebuild_geometry() ! {
	mut verts := []u8{}
	mut idx := []u8{}
	mut keys := sc.snap.meshes.keys()
	keys.sort()
	mut vcount := u32(0)
	mut icount := u32(0)
	for k in keys {
		m := sc.snap.meshes[k]
		if k !in sc.blas {
			sc.blas[k] = render.NativeBlas.build(m.positions, m.indices)!
		}
		sc.ranges[k] = MeshRange{vcount, icount, u32(m.indices.len / 3)}
		put_f32s(mut verts, m.packed)
		put_u32s(mut idx, m.indices)
		vcount += u32(m.positions.len)
		icount += u32(m.indices.len)
	}
	if v := sc.vertices {
		v.release()
	}
	if i := sc.indices {
		i.release()
	}
	sc.vertices = render.NativeBuffer.new(0, verts)!
	sc.indices = render.NativeBuffer.new(0, idx)!
}

// rebuild_textures lays every material image into one rgba8 array texture.
fn (mut sc RaytracingScene) rebuild_textures() ! {
	mut keys := sc.snap.images.keys()
	keys.sort()
	sc.layers.clear()
	n := sc.snap.size
	mut data := []u8{cap: n * n * 4 * (keys.len + 1)}
	for i, k in keys {
		sc.layers[k] = i
		data << sc.snap.images[k]
	}
	if keys.len == 0 {
		data = []u8{len: 4 * n * n, init: 255}
	}
	if t := sc.texture {
		t.destroy()
	}
	sc.texture = render.create_texture(render.TextureDescriptor{
		label:     'solari material textures'
		width:     n
		height:    n
		layers:    if keys.len > 0 { keys.len } else { 1 }
		format:    .rgba8_unorm
		dimension: .d2_array
	}, data)!
}

fn (sc &RaytracingScene) layer(key string) u32 {
	if key == '' {
		return texture_none
	}
	return u32(sc.layers[key] or { return texture_none })
}

// upload writes `data` into `buf`, replacing it when it is too small (or
// absent). Empty data gets a 16-byte buffer, so every binding is valid.
fn upload(buf ?render.NativeBuffer, data []u8) !render.NativeBuffer {
	payload := if data.len > 0 { data } else { []u8{len: 16} }
	if b := buf {
		if b.size >= payload.len {
			b.write(payload, 0)!
			return b
		}
		b.release()
	}
	return render.NativeBuffer.new(0, payload)!
}

// put_f32s appends `v` little-endian (every target Volery runs on is
// little-endian, so the bytes are copied as they are).
fn put_f32s(mut out []u8, v []f32) {
	if v.len > 0 {
		out << unsafe { (&u8(v.data)).vbytes(v.len * 4) }
	}
}

// put_u32s appends `v` little-endian, as put_f32s.
fn put_u32s(mut out []u8, v []u32) {
	if v.len > 0 {
		out << unsafe { (&u8(v.data)).vbytes(v.len * 4) }
	}
}
