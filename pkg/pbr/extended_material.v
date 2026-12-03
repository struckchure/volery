module pbr

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.material
import volery.pkg.render
import volery.pkg.shader

// MaterialExtension names an extension's shaders and options (Bevy's
// `MaterialExtension` trait methods). Users write
// `@[volery.pbr.MaterialExtension(fragment: 'shaders/my_extension.glsl')]` on
// the extension struct; `fragment` is a shader asset whose program uses
// `pbr::render::standard_vertex` and the `pbr_fragment` / `pbr_functions`
// functions, as Bevy's extension shaders do.
// Shadows and prepasses draw the base StandardMaterial, as Bevy's default
// prepass and shadow shaders do for an extension; `DisablePrepass` and
// `DisableShadows` opt out.
@[attribute]
pub struct MaterialExtension {
pub:
	fragment string
}

// DisablePrepass on an extension struct is Bevy's `enable_prepass() -> false`.
@[attribute]
pub struct DisablePrepass {}

// DisableShadows on an extension struct is Bevy's `enable_shadows() -> false`.
@[attribute]
pub struct DisableShadows {}

// ExtendedMaterial is a base material with an extension (Bevy's
// `ExtendedMaterial<B, E>`). Volery extends `StandardMaterial`: add
// `ExtendedMaterialPlugin[E]` and use
// `MeshMaterial3d[ExtendedMaterial[StandardMaterial, E]]`.
//
// The extension's fields bind like any material's, in its own ranges, which
// follow the base's (Bevy starts extension bindings at 100):
// - `@[material.Uniform: 100]` fields form one std140 block in uniform block 5;
// - `@[material.Texture: 100]`, `101`, `102` go to views 17, 18, 19;
// - one `@[material.Sampler: 100]` goes to sampler 5 (the forward shader's only
//   free sampler slot).
pub struct ExtendedMaterial[B, E] {
pub mut:
	base      B
	extension E
}

// extension_uniform_slot, extension views and sampler: see ExtendedMaterial.
pub const extension_uniform_slot = 5
pub const extension_view_first = 17
pub const extension_view_last = 19
pub const extension_sampler_slot = 5
pub const extension_binding_first = 100

// ExtendedMaterialPlugin adds `ExtendedMaterial[StandardMaterial, E]` (Bevy's
// `MaterialPlugin::<ExtendedMaterial<StandardMaterial, E>>`): the standard
// preparation and bindings, then the extension's uniforms and images, and
// the extension's fragment shader with `MATERIAL_EXTENSION` defined.
pub struct ExtendedMaterialPlugin[E] {}

// build registers the extended material with the PBR material pipeline.
pub fn (p ExtendedMaterialPlugin[E]) build(mut a app.App) {
	if !a.is_plugin_added[PbrPlugin]() {
		a.add_plugins(PbrPlugin{})
	}
	fragment := extension_fragment[E]()
	if fragment == '' {
		panic('pbr: extension ${E.name} has no MaterialExtension(fragment: ...) shader')
	}
	module := shader.Shader.from_glsl('', fragment).module_key() or {
		panic('pbr: extension ${E.name}: malformed shader path `${fragment}`')
	}
	prepass, shadows := extension_passes[E]()
	mut w := a.world_mut()
	register_prepass_material_source(w, PrepassMaterialSource{
		// Built by hand: `ExtendedMaterial[StandardMaterial, E].name` emits bad C on the pinned V.
		name:      'ExtendedMaterial[StandardMaterial, ${E.name}]'
		component: w.register_component[pbr.MeshMaterial3d[pbr.ExtendedMaterial[pbr.StandardMaterial, E]]]()
		assets:    w.register_component[asset.Assets[pbr.ExtendedMaterial[pbr.StandardMaterial, E]]]()
		read:      read_extended_base[E]
		prepass:   prepass
		shadows:   shadows
	})
	a.add_plugins(MaterialPlugin[ExtendedMaterial[StandardMaterial, E]]{
		shader_module: module
		prepare:       prepare_extended_standard[E]
		bind_view:     bind_standard_view
		bind_mesh:     bind_standard_mesh
	})
}

fn read_extended_base[E](assets voidptr, component voidptr) ?StandardMaterial {
	materials := unsafe { &asset.Assets[pbr.ExtendedMaterial[pbr.StandardMaterial, E]](assets) }
	m := materials.get(unsafe { &pbr.MeshMaterial3d[pbr.ExtendedMaterial[pbr.StandardMaterial, E]](component) }.handle.id)?
	return m.base
}

// extension_passes returns the extension's `prepass` and `shadows` options.
fn extension_passes[E]() (bool, bool) {
	mut prepass := true
	mut shadows := true
	$for at in E.attributes {
		if at.name in ['DisablePrepass', 'volery.pbr.DisablePrepass'] {
			prepass = false
		} else if at.name in ['DisableShadows', 'volery.pbr.DisableShadows'] {
			shadows = false
		}
	}
	return prepass, shadows
}

fn extension_fragment[E]() string {
	mut fragment := ''
	$for at in E.attributes {
		$if at is MaterialExtension {
			fragment = at.fragment
		}
		if at.name == 'MaterialExtension_fragment' {
			fragment = at.arg
		}
	}
	return fragment
}

// prepare_extended_standard prepares the base StandardMaterial, then adds the
// extension's uniform block, images and pipeline key.
fn prepare_extended_standard[E](m &ExtendedMaterial[StandardMaterial, E], mut ctx render.RenderContext) !PreparedMaterial {
	base := prepare_standard_material(&m.base, mut ctx)!
	ext := prepare_material_extension(&m.extension, mut ctx)!
	mut uniforms := base.uniforms.clone()
	uniforms << ext.uniforms
	mut images := base.image_bindings.clone()
	images << ext.image_bindings
	mut defs := base.shader_defs.clone()
	defs << shader.def_bool('MATERIAL_EXTENSION', true)
	defs << ext.shader_defs
	return PreparedMaterial{
		...base
		uniforms:       uniforms
		image_bindings: images
		key:            base.key ^ (ext.key * 0x100000001b3)
		shader_defs:    defs
	}
}

// prepare_material_extension maps an extension's attribute bindings (100 and
// up) to its slots: one uniform block, up to three images, one sampler.
pub fn prepare_material_extension[E](e &E, mut ctx render.RenderContext) !PreparedMaterial {
	_, textures := material.layout_of[E]()
	spec := material_specialization(e)
	keys := texture_keys(e)
	images := render.render_assets[render.GpuImage]()
	mut bindings := []MaterialImageBinding{}
	mut sampler_used := false
	for i, t in textures {
		view := extension_view_slot(E.name, t.binding)!
		mut sampler := -1
		if t.sampler_binding >= 0 {
			if sampler_used {
				return error('pbr: extension ${E.name}: only one extension sampler fits (sampler slot 5); share it')
			}
			sampler_used = true
			sampler = extension_sampler_slot
		}
		key := if i < keys.len { keys[i] } else { '' }
		if key != '' {
			_ = images.get_by_key(key) or { return render.RetryNextUpdate{} }
		}
		bindings << MaterialImageBinding{
			image_key:    key
			view_slot:    view
			sampler_slot: sampler
			dimension:    fallback_dimension(t.dimension)
		}
	}
	blocks := material.pack_uniforms(e)
	if blocks.len > 1 {
		return error('pbr: extension ${E.name}: all uniform fields must share one binding (one block fits, uniform block 5)')
	}
	mut uniforms := []material.UniformBlock{}
	for b in blocks {
		if b.binding < extension_binding_first {
			return error('pbr: extension ${E.name}: uniform binding ${b.binding} is below ${extension_binding_first}')
		}
		uniforms << material.UniformBlock{
			binding: extension_uniform_slot
			bytes:   b.bytes
		}
	}
	return PreparedMaterial{
		uniforms:       uniforms
		image_bindings: bindings
		key:            material.material_key(e)
		shader_defs:    spec.shader_defs
	}
}

fn extension_view_slot(name string, binding int) !int {
	s := extension_view_first + binding - extension_binding_first
	if binding < extension_binding_first || s > extension_view_last {
		return error('pbr: extension ${name}: texture binding ${binding} must be 100, 101 or 102 (views 17-19)')
	}
	return s
}
