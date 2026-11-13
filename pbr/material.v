// Module pbr is the Phase 5 part of Bevy's `bevy_pbr`: the mesh pipeline
// (`MeshPipeline`, `MeshPipelineKey`, mesh uniforms, the mesh and view
// bindings) and custom materials (`Material`, `MaterialPlugin`,
// `MeshMaterial3d`), unlit. Lights, shadows and `StandardMaterial` are
// Phase 7.
@[has_globals]
module pbr

import volery.app
import volery.asset
import volery.ecs
import volery.image
import volery.material
import volery.mesh
import volery.render
import volery.shader
import volery.log as vlog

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
}

// PreparedMaterial is a material in the render world, type-erased (Bevy's
// `PreparedMaterial`): its uniform blocks in their slots, its textures and
// samplers as the material bind group, its pipeline key and defs.
pub struct PreparedMaterial {
pub:
	material_type u16
	uniforms      []material.UniformBlock // binding = uniform block slot
	bind_group    render.BindGroup
	key           u64
	alpha_mode    material.AlphaMode
	shader_defs   []shader.ShaderDefVal
	// vertex_attributes are the material's own vertex attributes (empty:
	// the mesh pipeline's).
	vertex_attributes []mesh.VertexAttributeDescriptor
}

// phase returns the render phase the material's meshes go to.
pub fn (p &PreparedMaterial) phase() material.RenderPhaseType {
	return p.alpha_mode.phase()
}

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
}

// material_types are the registered material types, by `material_type`.
__global material_types = []&MaterialProperties{}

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
pub struct MaterialPlugin[M] {}

// build registers `M`.
pub fn (p MaterialPlugin[M]) build(mut a app.App) {
	asset.init_asset[M](mut a)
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
	module := if fragment == '' {
		'pbr::render::mesh'
	} else {
		shader.Shader.from_glsl('', fragment).module_key() or {
			panic('pbr: material ${M.name}: malformed shader path `${fragment}`')
		}
	}
	id := u16(material_types.len)
	props := &MaterialProperties{
		material_type: id
		name:          M.name
		shader_module: module
		alpha_mode:    alpha
		component:     comp
		asset_key:     mesh_material_asset_key[M]
		pack_uniforms: pack_material_uniforms[M]
		key:           erased_material_key[M]
		prepare:       prepare_erased[M]
		get_prepared:  get_prepared_material[M]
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
	return prepare_material[M](unsafe { &M(m) }, material_type_of[M](), mut ctx)
}

fn get_prepared_material[M](key string) ?PreparedMaterial {
	s := render.render_assets[MaterialAsset[M]]()
	g := s.get_by_key(key) or { return none }
	return g.prepared
}

fn prepare_material_asset[M](m &M, mut ctx render.RenderContext) !MaterialAsset[M] {
	return MaterialAsset[M]{
		prepared: prepare_material[M](m, material_type_of[M](), mut ctx)!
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
	_, textures := material.layout_of[M]()
	spec := material_specialization(m)
	keys := texture_keys(m)
	fallback := ctx.fallback or { return render.RetryNextUpdate{} }
	images := render.render_assets[render.GpuImage]()
	mut views := []render.BindGroupView{}
	mut samplers := []render.BindGroupSampler{}
	for i, t in textures {
		key := if i < keys.len { keys[i] } else { '' }
		mut view := fallback.texture(fallback_dimension(t.dimension)).view
		mut smp := fallback.sampler.handle
		if key != '' {
			gi := images.get_by_key(key) or { return render.RetryNextUpdate{} }
			view = gi.texture.view
			smp = gi.sampler.handle
		}
		views << render.BindGroupView{
			slot: material_view_slot(t.binding)!
			view: view
		}
		if t.sampler_binding >= 0 {
			samplers << render.BindGroupSampler{
				slot:    material_sampler_slot(t.sampler_binding)!
				sampler: smp
			}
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
		material_type:     material_type
		uniforms:          uniforms
		bind_group:        render.BindGroup.new(views, samplers)
		key:               material.material_key(m)
		alpha_mode:        props.alpha_mode
		shader_defs:       spec.shader_defs
		vertex_attributes: spec.vertex_attributes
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
