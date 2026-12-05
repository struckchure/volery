module pbr

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.material
import volery.pkg.render
import volery.pkg.shader

// MaterialExtension names an extension's shaders and options (Bevy's
// `MaterialExtension` trait methods). Users write
// `@[volery.pbr.MaterialExtension(fragment: 'shaders/my_extension.glsl')]` on
// the extension struct; without it the extension draws with StandardMaterial's
// program (Bevy's default `fragment_shader`). `fragment` is a shader asset whose program uses
// `pbr::render::standard_vertex` and the `pbr_fragment` / `pbr_functions`
// functions, as Bevy's extension shaders do.
// Shadows and prepasses draw the base StandardMaterial, as Bevy's default
// prepass and shadow shaders do for an extension. An extension (or any
// material) opts out with Bevy's methods, found at compile time:
// `fn (e MyExtension) enable_prepass() bool { return false }` and
// `enable_shadows`.
@[attribute]
pub struct MaterialExtension {
pub:
	fragment string
}

// ExtendedMaterial is a base material with an extension (Bevy's
// `ExtendedMaterial<B, E>`). Volery extends `StandardMaterial`: add
// `ExtendedMaterialPlugin[E]` and use
// `MeshMaterial3d[ExtendedMaterial[StandardMaterial, E]]`.
//
// The extension's fields bind like any material's, in its own ranges, which
// follow the base's (Bevy starts extension bindings at 100):
// - `@[material.Uniform: 100]` fields form one std140 block in uniform block 5;
// - one `@[material.Texture: 100]` goes to view 15 and one
//   `@[material.Sampler: 100]` to sampler 5: the tonemapping LUT's slots,
//   unused in scene-linear 3D views and the forward shader's only free ones
//   (views 16-19 hold the mesh, joint and morph buffers, 3-13 the Phase 11
//   view inputs). Use an array texture for more images.
pub struct ExtendedMaterial[B, E] {
pub mut:
	base      B
	extension E
}

// extension_uniform_slot, extension views and sampler: see ExtendedMaterial.
pub const extension_uniform_slot = 5
pub const extension_view_first = 15
pub const extension_sampler_slot = 5
pub const extension_binding_first = 100

// ExtensionSlots is where a base material's extension binds: one uniform
// block, `view_count` consecutive views and one sampler, left free by the
// base's shader. Extension bindings 100, 101, ... map to the views in order.
pub struct ExtensionSlots {
pub:
	uniform    int
	view_first int
	view_count int
	sampler    int
}

// standard_extension_slots are StandardMaterial's (3D forward): block 5,
// view 15, sampler 5.
pub const standard_extension_slots = ExtensionSlots{
	uniform:    extension_uniform_slot
	view_first: extension_view_first
	view_count: 1
	sampler:    extension_sampler_slot
}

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
	add_extended_material[E](mut a)
}

// add_extended_material registers `ExtendedMaterial[StandardMaterial, E]`
// (the body of `ExtendedMaterialPlugin[E]`, also used by plugins that
// `PbrPlugin` itself adds, such as `ForwardDecalPlugin`).
fn add_extended_material[E](mut a app.App) {
	fragment := extension_fragment[E]()
	// No fragment shader: the base's (Bevy's `ShaderRef::Default` from
	// `MaterialExtension::fragment_shader`), as forward decals use it.
	module := if fragment == '' {
		standard_material_module
	} else {
		shader.Shader.from_glsl('', fragment).module_key() or {
			panic('pbr: extension ${E.name}: malformed shader path `${fragment}`')
		}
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
		enable_oit:    material_enable_oit[E]()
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

// extension_passes returns a material's or extension's `enable_prepass()` and
// `enable_shadows()` (Bevy's `Material` / `MaterialExtension` methods, true
// when the type does not have them), called on its zero value.
fn extension_passes[E]() (bool, bool) {
	mut prepass := true
	mut shadows := true
	e := E{}
	$for meth in E.methods {
		$if meth.name == 'enable_prepass' {
			prepass = e.$method()
		} $else $if meth.name == 'enable_shadows' {
			shadows = e.$method()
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
	ext := prepare_material_extension(&m.extension, standard_extension_slots, mut ctx)!
	mut uniforms := base.uniforms.clone()
	uniforms << ext.uniforms
	mut images := base.image_bindings.clone()
	images << ext.image_bindings
	mut defs := base.shader_defs.clone()
	defs << shader.def_bool('MATERIAL_EXTENSION', true)
	defs << ext.shader_defs
	mut raster := base.raster_state
	if r := ext.raster_state {
		if compare := r.depth_compare {
			b := raster or {
				MaterialRasterState{
					cull_mode: .back
				}
			}
			raster = MaterialRasterState{
				...b
				depth_compare: compare
			}
		}
	}
	return PreparedMaterial{
		...base
		uniforms:       uniforms
		image_bindings: images
		key:            base.key ^ (ext.key * 0x100000001b3)
		shader_defs:    defs
		raster_state:   raster
		// Extension shaders write forward output only (Bevy's deferred
		// extension path, `deferred_output`, is not ported).
		opaque_method:  .forward
	}
}

// prepare_material_extension maps an extension's attribute bindings (100 and
// up) to `slots`: one uniform block, up to three images, one sampler.
pub fn prepare_material_extension[E](e &E, slots ExtensionSlots, mut ctx render.RenderContext) !PreparedMaterial {
	_, textures := material.layout_of[E]()
	spec := material_specialization(e)
	keys := texture_keys(e)
	images := render.render_assets[render.GpuImage]()
	mut bindings := []MaterialImageBinding{}
	mut sampler_used := false
	for i, t in textures {
		view := extension_view_slot(E.name, t.binding, slots)!
		mut sampler := -1
		if t.sampler_binding >= 0 {
			if sampler_used {
				return error('pbr: extension ${E.name}: only one extension sampler fits (sampler slot ${slots.sampler}); share it')
			}
			sampler_used = true
			sampler = slots.sampler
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
		return error('pbr: extension ${E.name}: all uniform fields must share one binding (one block fits, uniform block ${slots.uniform})')
	}
	mut uniforms := []material.UniformBlock{}
	for b in blocks {
		if b.binding < extension_binding_first {
			return error('pbr: extension ${E.name}: uniform binding ${b.binding} is below ${extension_binding_first}')
		}
		uniforms << material.UniformBlock{
			binding: slots.uniform
			bytes:   b.bytes
		}
	}
	return PreparedMaterial{
		uniforms:       uniforms
		image_bindings: bindings
		key:            material.material_key(e)
		shader_defs:    spec.shader_defs
		raster_state:   spec.raster_state()
	}
}

fn extension_view_slot(name string, binding int, slots ExtensionSlots) !int {
	last := extension_binding_first + slots.view_count - 1
	if binding < extension_binding_first || binding > last {
		return error('pbr: extension ${name}: texture binding ${binding} must be within ${extension_binding_first}-${last} (${slots.view_count} extension image(s) fit, from view ${slots.view_first})')
	}
	return slots.view_first + binding - extension_binding_first
}
