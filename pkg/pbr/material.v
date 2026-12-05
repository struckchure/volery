// Module pbr is the Phase 5 part of Bevy's `bevy_pbr`: the mesh pipeline
// (`MeshPipeline`, `MeshPipelineKey`, mesh uniforms, the mesh and view
// bindings) and custom materials (`Material`, `MaterialPlugin`,
// `MeshMaterial3d`), unlit. Lights, shadows and `StandardMaterial` are
// Phase 7 (the concrete unlit StandardMaterial adapter is additive).
@[has_globals]
module pbr

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.material
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.shader
import volery.pkg.log as vlog

const log = vlog.target('volery.pbr')

// Material gives a material type's shader and alpha mode (Bevy's
// `Material` trait's `vertex_shader`, `fragment_shader` and `alpha_mode`).
// Users write `@[volery.pbr.Material(fragment: 'shaders/x.glsl', alpha: .blend)]`
// (the pinned V wants the full module path for attribute schemas, see
// spikes/v_capabilities); `fragment` is an asset path under `assets/`
// whose compiled variants a `render.ShaderVariantsPlugin` provides. The
// file is a sokol program: its `@vs` section calls the default mesh vertex
// stage (`pbr::render::mesh_vertex::mesh_vertex`). Without `fragment` the
// engine's unlit mesh shader is used. A material may also have a method
// `specialize(mut d pbr.MaterialSpecialization)` (Bevy's
// `Material::specialize`) to add shader defs from its key fields or to
// choose the mesh vertex attributes its vertex stage reads.
@[attribute]
pub struct Material {
pub:
	fragment string
	alpha    material.AlphaMode
}

// ImageHandle classifies `asset.Handle[image.Image]` fields at comptime
// (matching the generic type directly never succeeds on the pinned V).
pub interface ImageHandle {
	id asset.AssetId[image.Image]
}

// MeshMaterial3d gives a `Mesh3d` entity its material (Bevy's
// `MeshMaterial3d<M>`).
pub struct MeshMaterial3d[M] {
pub:
	handle asset.Handle[M]
}

// mesh_material3d constructs a typed material component from its asset handle.
// Keeping the handle in this generic edge also exposes its nested type
// dependency when a concrete component's consuming systems are not emitted.
pub fn mesh_material3d[M](handle asset.Handle[M]) MeshMaterial3d[M] {
	return MeshMaterial3d[M]{ handle: handle }
}

// MaterialComponentReader attaches a domain's material component without
// assuming it has MeshMaterial3d's layout. The adapter owns the typed reader.
pub struct MaterialComponentReader {
pub:
	component ecs.ComponentId
	asset_key fn (component voidptr) string @[required]
}

// MaterialSpecialization is what a material's `specialize` method may
// change (Bevy's `Material::specialize` on the pipeline descriptor).
pub struct MaterialSpecialization {
pub mut:
	shader_defs []shader.ShaderDefVal
	// vertex_attributes, when set, replace the mesh pipeline's vertex
	// attributes (Bevy's `descriptor.vertex.buffers = vec![layout.0.get_layout(&[...])?]`):
	// the mesh attributes at the material's shader locations, which must
	// be contiguous from 0 (sokol). The mesh's VERTEX_* defs are kept.
	vertex_attributes []mesh.VertexAttributeDescriptor
	// depth_compare, when set, replaces the depth test (Bevy's
	// `descriptor.depth_stencil.depth_compare`).
	depth_compare ?render.CompareFunction
}

// PreparedMaterial is a material in the render world, type-erased (Bevy's
// `PreparedMaterial`): its uniform blocks in their slots, its textures and
// samplers as the material bind group, its pipeline key and defs.
pub struct PreparedMaterial {
pub:
	material_type  u16
	uniforms       []material.UniformBlock // binding = uniform block slot
	bind_group     render.BindGroup
	image_bindings []MaterialImageBinding
	raster_state   ?MaterialRasterState
	// opaque_method is how opaque and masked items render (deferred only
	// for StandardMaterial; other materials are forward).
	opaque_method OpaqueRendererMethod
	key           u64
	alpha_mode    material.AlphaMode
	// reads_view_transmission_texture puts the material's meshes in the
	// transmissive phase (Bevy's `Material::reads_view_transmission_texture`):
	// they sample what was drawn before them.
	reads_view_transmission_texture bool
	shader_defs                     []shader.ShaderDefVal
	// vertex_attributes are the material's own vertex attributes (empty:
	// the mesh pipeline's).
	vertex_attributes []mesh.VertexAttributeDescriptor
	// Required inputs are a subset check, never a replacement vertex layout.
	// Missing normals/UVs/tangents must not silently become shader defaults.
	required_vertex_attributes []mesh.MeshVertexAttributeId
}

// phase returns the render phase the material's meshes go to.
pub fn (p &PreparedMaterial) phase() material.RenderPhaseType {
	if p.reads_view_transmission_texture {
		return .transmissive
	}
	return p.alpha_mode.phase()
}

// MaterialViewBindFn binds already-prepared per-view resources inside the
// canonical tracked pass. It must not allocate GPU resources in the pass.
// The shared draw path invokes it after material uniforms and LUT bindings.
pub type MaterialViewBindFn = fn (view render.ViewKey, prepared &PreparedMaterial, mut pass render.TrackedRenderPass) render.DrawResult

// MaterialMeshBindFn binds entity-specific resources after view bindings. Its
// CPU metadata participates in canonical material slots so incompatible
// lightmap identities/settings cannot become one instanced draw.
pub type MaterialMeshBindFn = fn (view render.ViewKey, instance &RenderMeshInstance, prepared &PreparedMaterial, mut pass render.TrackedRenderPass) render.DrawResult

// MaterialProperties are one material type's erased data and functions
// (Bevy's `MaterialProperties` and `ErasedMaterial`), indexed by
// `material_type`. The specialise, queue and draw code is not generic: it
// reaches a material type only through these values.
@[heap]
pub struct MaterialProperties {
pub:
	material_type u16
	name          string
	// shader_module is the fragment program's module path.
	shader_module string
	alpha_mode    material.AlphaMode
	// oit is the material's `enable_oit()` (Bevy's `Material::enable_oit`):
	// its transparent items draw through order-independent transparency on
	// cameras that have it.
	oit bool
	// component is `MeshMaterial3d[M]`'s id in the main world.
	component ecs.ComponentId
	// asset_key reads the material asset key from a `&MeshMaterial3d[M]`.
	asset_key fn (component voidptr) string @[required]
	// pack_uniforms packs a `&M`'s uniform blocks (std140).
	pack_uniforms fn (m voidptr) []material.UniformBlock @[required]
	// key returns a `&M`'s pipeline key bits.
	key fn (m voidptr) u64 @[required]
	// prepare prepares a `&M` (RetryNextUpdate while its images load).
	prepare fn (m voidptr, mut ctx render.RenderContext) !PreparedMaterial @[required]
	// get_prepared returns the prepared material under an asset key.
	get_prepared fn (key string) ?PreparedMaterial @[required]
	// Typed callback holder, reached only at the generic preparation edge.
	// A pointer avoids generic captured closures on the pinned V compiler.
	custom_prepare voidptr
	// None preserves the Phase 5 draw contract. View-aware concrete
	// adapters may bind additional resources without a generic draw path.
	bind_view ?MaterialViewBindFn
	bind_mesh ?MaterialMeshBindFn
pub mut:
	// Domain attachment is independent of the one prepared asset store.
	mesh3d_enabled bool
	mesh2d         ?MaterialComponentReader
}

// material_types belong to the current canonical RenderContext, by
// material_type. Like render.context(), this supports one current render app;
// a sequential fresh App must not inherit the previous world's component ids
// or skip installing its asset stores and preparation systems.
__global material_types = []&MaterialProperties{}
__global material_types_context = unsafe { nil }
// prepass_material_sources (shadow_extract.v) belong to one main world.
__global prepass_material_sources = []PrepassMaterialSource{}
__global prepass_material_sources_world = unsafe { nil }

fn bind_material_registry() {
	current := voidptr(render.context())
	if material_types_context != current {
		material_types.clear()
		material_types_context = current
	}
}

// material_properties returns the properties of material type `id`.
pub fn material_properties(id u16) &MaterialProperties {
	return material_types[int(id)]
}

// MaterialAsset is a prepared material of type `M` (the render asset of
// `MaterialPlugin[M]`; the type parameter keeps each material type's
// store apart).
pub struct MaterialAsset[M] {
pub:
	prepared PreparedMaterial
}

// MaterialPlugin adds material type `M` (Bevy's `MaterialPlugin<M>`): the
// asset, its render asset (prepared materials, retried while images
// load), its `MaterialProperties`, and the mesh material pipeline the
// first time. It is the only generic edge of materials. Add it after
// `RenderPlugin`, `MeshPlugin` and `ImagePlugin`.
pub struct MaterialPlugin[M] {
pub:
	// Empty keeps the attribute/default mesh shader. Concrete adapters may
	// name an engine module directly, without an asset-path bridge.
	shader_module string
	// None keeps the Phase 5 attribute-driven packing. A concrete adapter
	// returns the same PreparedMaterial consumed by the shared mesh phases.
	// material_type is assigned by registration, not by the callback.
	prepare ?fn (m &M, mut ctx render.RenderContext) !PreparedMaterial
	// Optional non-generic per-view binding of prepared resources.
	bind_view ?MaterialViewBindFn
	bind_mesh ?MaterialMeshBindFn
	// Concrete 2D adapters opt out of the default 3D component and attach
	// their own reader. Existing MaterialPlugin[M] calls remain 3D.
	register_mesh3d bool = true
	mesh2d          ?MaterialComponentReader
	// enable_oit overrides the material's own `enable_oit()` method (an
	// `ExtendedMaterial` passes its extension's).
	enable_oit ?bool
}

@[heap]
struct MaterialPrepareFn[M] {
	f fn (m &M, mut ctx render.RenderContext) !PreparedMaterial @[required]
}

// is_unique allows repeated registrations to attach another domain; build validates the
// shared contract and returns without adding a second render asset plugin.
pub fn (p MaterialPlugin[M]) is_unique() bool {
	return false
}

fn (p MaterialPlugin[M]) validate_contract(existing &MaterialProperties, module string) ! {
	mut same_prepare := existing.custom_prepare == unsafe { nil } && p.prepare == none
	if custom := p.prepare {
		if existing.custom_prepare != unsafe { nil } {
			holder := unsafe { &MaterialPrepareFn[M](existing.custom_prepare) }
			same_prepare = holder.f == custom
		}
	}
	mut same_bind_view := existing.bind_view == none && p.bind_view == none
	if bind_view := p.bind_view {
		if old_bind_view := existing.bind_view {
			same_bind_view = voidptr(old_bind_view) == voidptr(bind_view)
		}
	}
	mut same_bind_mesh := existing.bind_mesh == none && p.bind_mesh == none
	if bind_mesh := p.bind_mesh {
		if old_bind_mesh := existing.bind_mesh {
			same_bind_mesh = voidptr(old_bind_mesh) == voidptr(bind_mesh)
		}
	}
	if existing.shader_module != module || !same_prepare || !same_bind_view || !same_bind_mesh {
		return error('pbr: material ${M.name}: incompatible duplicate shader/prepare/bind_view/bind_mesh contract')
	}
}

// build registers `M`.
pub fn (p MaterialPlugin[M]) build(mut a app.App) {
	bind_material_registry()
	if !a.is_plugin_added[MeshMaterialPlugin]() {
		a.add_plugins(MeshMaterialPlugin{})
	}
	mut w := a.world_mut()
	comp := w.register_component[MeshMaterial3d[M]]()
	mut fragment := ''
	mut alpha := material.AlphaMode.opaque
	$for at in M.attributes {
		$if at is Material {
			// Inside module pbr the schema applies directly.
			fragment = at.fragment
			alpha = at.alpha
		}
		if at.name == 'Material_fragment' {
			fragment = at.arg
		} else if at.name == 'Material_alpha' {
			alpha = alpha_mode_from(at.arg)
		}
	}
	module := if p.shader_module != '' {
		p.shader_module
	} else if fragment == '' {
		'pbr::render::mesh'
	} else {
		shader.Shader.from_glsl('', fragment).module_key() or {
			panic('pbr: material ${M.name}: malformed shader path `${fragment}`')
		}
	}
	// One material type means one prepare/shader contract and one render
	// asset store, even when both domains consume it. Do not silently let a
	// second domain change the ABI used by the first.
	for mut existing in material_types {
		if existing.name != M.name {
			continue
		}
		p.validate_contract(existing, module) or { panic(err) }
		if reader := p.mesh2d {
			if old := existing.mesh2d {
				if old.component != reader.component || old.asset_key != reader.asset_key {
					panic('pbr: material ${M.name}: incompatible duplicate Mesh2d component reader')
				}
			}
			existing.mesh2d = reader
		}
		existing.mesh3d_enabled = existing.mesh3d_enabled || p.register_mesh3d
		return
	}
	asset.init_asset[M](mut a)
	if p.register_mesh3d && p.prepare == none {
		// Attribute-driven materials draw in shadows and the prepass as an
		// untextured StandardMaterial of their alpha mode (Bevy's default
		// prepass and shadow shaders); `enable_prepass` / `enable_shadows` methods
		// returning false opt out, as in Bevy.
		prepass, shadows := extension_passes[M]()
		mut sw := a.world_mut()
		register_prepass_material_source(sw, PrepassMaterialSource{
			name:      M.name
			component: comp
			assets:    sw.register_component[asset.Assets[M]]()
			read:      read_custom_material_default[M]
			prepass:   prepass
			shadows:   shadows
		})
	}
	id := u16(material_types.len)
	mut custom_prepare := unsafe { nil }
	if custom := p.prepare {
		custom_prepare = voidptr(&MaterialPrepareFn[M]{
			f: custom
		})
	}
	props := &MaterialProperties{
		material_type:  id
		name:           M.name
		shader_module:  module
		alpha_mode:     alpha
		oit:            p.enable_oit or { material_enable_oit[M]() }
		component:      comp
		asset_key:      mesh_material_asset_key[M]
		pack_uniforms:  pack_material_uniforms[M]
		key:            erased_material_key[M]
		prepare:        prepare_erased[M]
		get_prepared:   get_prepared_material[M]
		custom_prepare: custom_prepare
		bind_view:      p.bind_view
		bind_mesh:      p.bind_mesh
		mesh3d_enabled: p.register_mesh3d
		mesh2d:         p.mesh2d
	}
	material_types << props
	a.add_plugins(render.RenderAssetPlugin[M, MaterialAsset[M]]{
		prepare: prepare_material_asset[M]
	})
}

fn mesh_material_asset_key[M](c voidptr) string {
	mc := unsafe { &MeshMaterial3d[M](c) }
	return render.asset_key(mc.handle.id)
}

fn pack_material_uniforms[M](m voidptr) []material.UniformBlock {
	return material.pack_uniforms(unsafe { &M(m) })
}

fn erased_material_key[M](m voidptr) u64 {
	return material.material_key(unsafe { &M(m) })
}

fn material_type_of[M]() u16 {
	for p in material_types {
		if p.name == M.name {
			return p.material_type
		}
	}
	panic('pbr: material ${M.name} has no MaterialPlugin')
}

fn prepare_erased[M](m voidptr, mut ctx render.RenderContext) !PreparedMaterial {
	id := material_type_of[M]()
	props := material_properties(id)
	if props.custom_prepare != unsafe { nil } {
		holder := unsafe { &MaterialPrepareFn[M](props.custom_prepare) }
		prepared := holder.f(unsafe { &M(m) }, mut ctx)!
		return PreparedMaterial{
			...prepared
			material_type: id
		}
	}
	return prepare_material[M](unsafe { &M(m) }, id, mut ctx)
}

fn get_prepared_material[M](key string) ?PreparedMaterial {
	s := render.render_assets[MaterialAsset[M]]()
	g := s.get_by_key(key) or { return none }
	return g.prepared
}

fn prepare_material_asset[M](m &M, mut ctx render.RenderContext) !MaterialAsset[M] {
	props := material_properties(material_type_of[M]())
	return MaterialAsset[M]{
		prepared: props.prepare(voidptr(m), mut ctx)!
	}
}

fn alpha_mode_from(s string) material.AlphaMode {
	return match s.trim_left('.') {
		'mask' { .mask }
		'blend' { .blend }
		'premultiplied' { .premultiplied }
		'add' { .add }
		'multiply' { .multiply }
		'alpha_to_coverage' { .alpha_to_coverage }
		else { .opaque }
	}
}

// image_key_opt returns the asset key of an optional image handle field.
fn image_key_opt[T](v ?T) ?string {
	x := v or { return none }
	$if T is ImageHandle {
		return render.asset_key(x.id)
	}
	return none
}

// texture_keys returns the image key of every `Texture` field of `m`, in
// field order: empty for a none handle (bound to the fallback image).
pub fn texture_keys[M](m &M) []string {
	mut out := []string{}
	$for f in M.fields {
		mut is_tex := false
		$for at in f.attributes {
			$if at.name == 'Texture' || at.name == 'material.Texture' {
				is_tex = true
			}
		}
		if is_tex {
			mut key := ''
			$if f.typ is ImageHandle {
				key = render.asset_key(m.$(f.name).id)
			} $else $if f.is_option {
				key = image_key_opt(m.$(f.name)) or { '' }
			}
			out << key
		}
	}
	return out
}

// material_specialization returns what `M`'s `specialize` method sets.
fn material_specialization[M](m &M) MaterialSpecialization {
	mut s := MaterialSpecialization{}
	$for meth in M.methods {
		$if meth.name == 'specialize' {
			m.$method(mut s)
		}
	}
	return s
}

// prepare_material prepares a material (Bevy's `PreparedMaterial::prepare`
// with `AsBindGroup::as_bind_group`): uniforms into material uniform block
// slots, textures and samplers into material view and sampler slots (none
// handles bind `FallbackImage`). An image not prepared yet retries the
// material next frame.
fn prepare_material[M](m &M, material_type u16, mut ctx render.RenderContext) !PreparedMaterial {
	props := material_properties(material_type)
	prepared := prepare_material_data(m, props.alpha_mode, mut ctx)!
	return PreparedMaterial{
		...prepared
		material_type: material_type
	}
}

// prepare_material_data is the canonical schema preparation edge shared by
// Material and Material2d. Registration assigns material_type to its result.
pub fn prepare_material_data[M](m &M, alpha material.AlphaMode, mut ctx render.RenderContext) !PreparedMaterial {
	_, textures := material.layout_of[M]()
	spec := material_specialization(m)
	keys := texture_keys(m)
	_ = ctx.fallback or { return render.RetryNextUpdate{} }
	images := render.render_assets[render.GpuImage]()
	mut bindings := []MaterialImageBinding{}
	for i, t in textures {
		key := if i < keys.len { keys[i] } else { '' }
		if key != '' {
			_ = images.get_by_key(key) or { return render.RetryNextUpdate{} }
		}
		bindings << MaterialImageBinding{
			image_key:    key
			view_slot:    material_view_slot(t.binding)!
			sampler_slot: if t.sampler_binding >= 0 {
				material_sampler_slot(t.sampler_binding)!
			} else {
				-1
			}
			dimension:    fallback_dimension(t.dimension)
		}
	}
	mut uniforms := []material.UniformBlock{}
	for b in material.pack_uniforms(m) {
		uniforms << material.UniformBlock{
			binding: material_uniform_slot(b.binding)!
			bytes:   b.bytes
		}
	}
	return PreparedMaterial{
		uniforms:          uniforms
		image_bindings:    bindings
		key:               material.material_key(m)
		alpha_mode:        alpha
		shader_defs:       spec.shader_defs
		vertex_attributes: spec.vertex_attributes
		raster_state:      spec.raster_state()
	}
}

// raster_state is the raster override a specialization asks for, if any.
fn (s &MaterialSpecialization) raster_state() ?MaterialRasterState {
	compare := s.depth_compare or { return none }
	return MaterialRasterState{
		cull_mode:     .back
		depth_compare: compare
	}
}

// fallback_dimension is the `FallbackImage` texture bound for a texture
// field's dimension: 1D textures are 2D images of height 1 and cube arrays
// 2D arrays (D14: sokol has neither), so shaders declare them as
// `texture2D` and `texture2DArray`.
fn fallback_dimension(d material.TextureDimension) render.TextureDimension {
	return match d {
		.d1, .d2 { .d2 }
		.d2_array, .cube_array { .d2_array }
		.cube { .cube }
		.d3 { .d3 }
	}
}

// Material binding n goes to the first slot of its kind in the material
// range plus n (shader/slots.v): uniform blocks 3-5, views 20-31,
// samplers 6-11.
fn material_uniform_slot(binding int) !int {
	s := shader.ub_material_first + binding
	if binding < 0 || s > shader.ub_material_last {
		return error('pbr: material uniform binding ${binding} is outside the material uniform slots')
	}
	return s
}

fn material_view_slot(binding int) !int {
	s := shader.view_material_first + binding
	if binding < 0 || s > shader.view_material_last {
		return error('pbr: material texture binding ${binding} is outside the material view slots')
	}
	return s
}

fn material_sampler_slot(binding int) !int {
	s := shader.sampler_material_first + binding
	if binding < 0 || s > shader.sampler_material_last {
		return error('pbr: material sampler binding ${binding} is outside the material sampler slots')
	}
	return s
}

// read_custom_material_default is the StandardMaterial an attribute-driven
// material casts shadows and draws its prepass with: untextured, with the
// material's alpha mode (blend modes stay out of both passes).
fn read_custom_material_default[M](assets voidptr, component voidptr) ?StandardMaterial {
	materials := unsafe { &asset.Assets[M](assets) }
	_ := materials.get(unsafe { &MeshMaterial3d[M](component) }.handle.id)?
	mut alpha := material.AlphaMode.opaque
	$for at in M.attributes {
		$if at is Material {
			alpha = at.alpha
		}
		if at.name == 'Material_alpha' {
			alpha = alpha_mode_from(at.arg)
		}
	}
	return StandardMaterial{
		alpha_mode: match alpha {
			.opaque { AlphaMode.opaque }
			.mask { .mask }
			.blend { .blend }
			.premultiplied { .premultiplied }
			.add { .add }
			.multiply { .multiply }
			.alpha_to_coverage { .alpha_to_coverage }
		}
	}
}
