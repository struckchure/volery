module pbr

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.color
import volery.pkg.image
import volery.pkg.material
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.shader

@[volery.pbr.MaterialExtension(fragment: 'shaders/extended_material.glsl')]
struct TestExtension {
	quantize_steps u32                        @[material.Uniform: 100]
	tint           color.LinearRgba           @[material.Uniform: 100]
	mask           ?asset.Handle[image.Image] @[material.Texture: 100; material.Sampler: 100]
	detail         ?asset.Handle[image.Image] @[material.Texture: 101]
	mode           int                        @[material.Key]
}

struct TwoSamplerExtension {
	a ?asset.Handle[image.Image] @[material.Texture: 100; material.Sampler: 100]
	b ?asset.Handle[image.Image] @[material.Texture: 101; material.Sampler: 101]
}

struct LowBindingExtension {
	value f32 @[material.Uniform: 0]
}

fn extended_test_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(asset.AssetPlugin{})
	a.add_plugins(image.ImagePlugin{})
	a.add_plugins(mesh.MeshPlugin{})
	a.add_plugins(render.RenderPlugin{})
	a.add_plugins(ExtendedMaterialPlugin[TestExtension]{})
	return a
}

// The extension's bindings land after the base's: block 5, views 17-18,
// sampler 5, and the shader is the extension's with MATERIAL_EXTENSION.
fn test_extended_material_prepares_base_then_extension() ! {
	_ := extended_test_app()
	mut ctx := render.context()
	props := material_properties(material_type_of[ExtendedMaterial[StandardMaterial, TestExtension]]())
	assert props.shader_module == '/shaders/extended_material'
	assert props.bind_view != none && props.bind_mesh != none
	source := ExtendedMaterial[StandardMaterial, TestExtension]{
		base:      StandardMaterial{
			base_color: color.linear_rgba(1, 0, 0, 1)
		}
		extension: TestExtension{
			quantize_steps: 3
			tint:           color.LinearRgba{0.5, 0.25, 1, 1}
			mode:           2
		}
	}
	prepared := props.prepare(voidptr(&source), mut ctx)!
	assert prepared.uniforms.len == 2
	assert prepared.uniforms[0].binding == shader.ub_material_first
	assert prepared.uniforms[0].bytes.len == 656
	ext := prepared.uniforms[1]
	assert ext.binding == extension_uniform_slot
	// std140: u32 at 0, vec4 at 16.
	assert ext.bytes.len == 32
	assert unsafe { *(&u32(&ext.bytes[0])) } == 3
	assert unsafe { *(&f32(&ext.bytes[20])) } == 0.25
	ext_images := prepared.image_bindings.filter(it.view_slot < shader.view_material_first)
	assert ext_images.map(it.view_slot) == [17, 18]
	assert ext_images.map(it.sampler_slot) == [extension_sampler_slot, -1]
	assert prepared.shader_defs.any(it.name == 'MATERIAL_EXTENSION')
	// The extension's key fields change the pipeline key.
	other := ExtendedMaterial[StandardMaterial, TestExtension]{
		base:      source.base
		extension: TestExtension{
			...source.extension
			mode: 3
		}
	}
	assert props.prepare(voidptr(&other), mut ctx)!.key != prepared.key
	assert prepared.alpha_mode == material.AlphaMode.opaque
}

fn test_extension_binding_limits() {
	mut ctx := render.RenderContext{}
	if _ := prepare_material_extension(&TwoSamplerExtension{}, mut ctx) {
		assert false, 'two extension samplers do not fit'
	} else {
		assert err.msg().contains('only one extension sampler')
	}
	if _ := prepare_material_extension(&LowBindingExtension{}, mut ctx) {
		assert false, 'extension uniforms start at binding 100'
	} else {
		assert err.msg().contains('below 100')
	}
	if _ := extension_view_slot('x', 103) {
		assert false
	}
	assert extension_view_slot('x', 102)! == 19
}
