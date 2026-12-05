// Forward decals (Bevy's `bevy_pbr::decal::forward`, Bevy 0.20.1, T11v).
//
// A forward decal is a 1x1 quad facing +Y with a StandardMaterial extended
// by `ForwardDecalMaterialExt`. It draws with an always-passing depth test
// and reads the depth prepass to project itself onto the surface under it
// and fade with the distance (`shaders/pbr/decal/forward.glsl`), so a camera
// rendering forward decals needs `core_pipeline.DepthPrepass`.
module pbr

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.shader
import volery.pkg.shape

// default_depth_fade_factor is Bevy's default `depth_fade_factor`, in metres.
pub const default_depth_fade_factor = f32(8.0)

// ForwardDecal marks a decal drawn through a 1x1 quad mesh, smoothly
// alpha-blending with the underlying geometry towards the edges (Bevy's
// `ForwardDecal`). Put it on an entity with a
// `MeshMaterial3d[ExtendedMaterial[StandardMaterial, ForwardDecalMaterialExt]]`;
// it requires `Mesh3d` and fills a default one with the decal quad. Any
// camera rendering a forward decal needs `DepthPrepass`. Looking at a decal
// at a steep angle can distort it; pad its texture with transparent pixels.
pub struct ForwardDecal {}

// required returns the components a `ForwardDecal` requires (Bevy's
// `#[require(Mesh3d)]`).
pub fn (d ForwardDecal) required() []ecs.Required {
	return [ecs.require(mesh.Mesh3d{})]
}

// on_add gives the decal the shared quad when its `Mesh3d` is the default
// one (Bevy's `forward_decal_set_mesh` hook).
pub fn (d &ForwardDecal) on_add(mut dw ecs.DeferredWorld, ctx ecs.HookContext) {
	if !dw.contains_resource[ForwardDecalMesh]() {
		return
	}
	decal_mesh := dw.resource[ForwardDecalMesh]().handle
	mut current := asset.Handle[mesh.Mesh]{}
	if m := dw.get[mesh.Mesh3d](ctx.entity) {
		current = m.handle
	}
	if current.id == asset.Handle[mesh.Mesh]{}.id {
		mut commands := dw.commands()
		commands.entity(ctx.entity).insert(mesh.Mesh3d{
			handle: decal_mesh
		})
	}
}

// ForwardDecalMaterialExt is the material extension of a forward decal
// (Bevy's `ForwardDecalMaterialExt`); `ForwardDecalMaterial` in Bevy is
// `ExtendedMaterial[StandardMaterial, ForwardDecalMaterialExt]` here (a type
// alias of a generic instance breaks the pinned V). It draws with
// StandardMaterial's program and `FORWARD_DECAL` defined.
pub struct ForwardDecalMaterialExt {
pub mut:
	// depth_fade_factor is the distance, in metres, from the decal at which
	// a surface no longer blends with it and the decal shows at full
	// opacity; lower values blend only with close surfaces. No effect when
	// the alpha mode is opaque. Zero (the zero value) is Bevy's default,
	// `default_depth_fade_factor`. Bevy uploads its inverse; the shader
	// takes it.
	depth_fade_factor f32 @[material.Uniform: 100]
}

// enable_prepass keeps forward decals out of the prepasses: they must not
// write their own depth (Bevy's).
pub fn (e ForwardDecalMaterialExt) enable_prepass() bool {
	return false
}

// enable_shadows keeps forward decals out of the shadow passes (Bevy's).
pub fn (e ForwardDecalMaterialExt) enable_shadows() bool {
	return false
}

// enable_oit keeps forward decals out of order-independent transparency:
// they draw even where opaque surfaces occlude them (Bevy's).
pub fn (e ForwardDecalMaterialExt) enable_oit() bool {
	return false
}

// specialize draws the decal with an always-passing depth test and
// `FORWARD_DECAL` (Bevy's `MaterialExtension::specialize`).
pub fn (e ForwardDecalMaterialExt) specialize(mut s MaterialSpecialization) {
	s.depth_compare = render.CompareFunction.always
	s.shader_defs << shader.def_bool('FORWARD_DECAL', true)
}

// ForwardDecalMesh is the shared decal quad (Bevy's `ForwardDecalMesh`).
pub struct ForwardDecalMesh {
pub:
	handle asset.Handle[mesh.Mesh]
}

// forward_decal_mesh is Bevy's decal quad: a unit rectangle turned from +Z
// to +Y, with tangents.
pub fn forward_decal_mesh() !mesh.Mesh {
	mut m := mesh.rectangle(shape.rectangle_from_size(math.Vec2{1, 1}))
	m.rotate_by(math.quat_from_rotation_arc(math.vec3_z, math.vec3_y))
	m.generate_tangents()!
	return m
}

// ForwardDecalPlugin renders `ForwardDecal`s (Bevy's `ForwardDecalPlugin`;
// `PbrPlugin` adds it).
pub struct ForwardDecalPlugin {}

// build adds the decal material, and the decal quad at pre-startup.
pub fn (p ForwardDecalPlugin) build(mut a app.App) {
	a.add_systems(app.pre_startup, ecs.system(AddForwardDecalMesh{}))
	add_extended_material[ForwardDecalMaterialExt](mut a)
}

// AddForwardDecalMesh adds the decal quad and `ForwardDecalMesh` (Bevy does
// it in the plugin's build; here `Assets[Mesh]` may come later).
struct AddForwardDecalMesh {
mut:
	world ecs.WorldAccess
}

fn (mut s AddForwardDecalMesh) run() ! {
	mut w := s.world.get_mut()
	if w.contains_resource[ForwardDecalMesh]() {
		return
	}
	quad := forward_decal_mesh()!
	mut meshes := w.get_resource_mut[asset.Assets[mesh.Mesh]]() or { return }
	handle := meshes.get_mut().add(quad)
	w.insert_resource(ForwardDecalMesh{
		handle: handle
	})
}
