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
	assert prepared.uniforms[0].bytes.len == 688
	ext := prepared.uniforms[1]
	assert ext.binding == extension_uniform_slot
	// std140: u32 at 0, vec4 at 16.
	assert ext.bytes.len == 32
	assert unsafe { *(&u32(&ext.bytes[0])) } == 3
	assert unsafe { *(&f32(&ext.bytes[20])) } == 0.25
	ext_images := prepared.image_bindings.filter(it.view_slot < shader.view_material_first)
	// View 15, not 16-19: those hold the mesh, joint and morph buffers.
	assert ext_images.map(it.view_slot) == [15]
	assert ext_images.map(it.sampler_slot) == [extension_sampler_slot]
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
	// In 3D the second image already does not fit; with 2D's three views the
	// second sampler is what fails.
	if _ := prepare_material_extension(&TwoSamplerExtension{}, standard_extension_slots, mut ctx) {
		assert false, 'two 3D extension images do not fit'
	} else {
		assert err.msg().contains('1 extension image(s) fit')
	}
	if _ := prepare_material_extension(&TwoSamplerExtension{}, ExtensionSlots{
		uniform:    4
		view_first: 21
		view_count: 3
		sampler:    7
	}, mut ctx)
	{
		assert false, 'two extension samplers do not fit'
	} else {
		assert err.msg().contains('only one extension sampler')
	}
	if _ := prepare_material_extension(&LowBindingExtension{}, standard_extension_slots, mut ctx) {
		assert false, 'extension uniforms start at binding 100'
	} else {
		assert err.msg().contains('below 100')
	}
	if _ := extension_view_slot('x', 101, standard_extension_slots) {
		assert false, 'one 3D extension image fits'
	}
	assert extension_view_slot('x', 100, standard_extension_slots)! == 15
	two_d := ExtensionSlots{
		uniform:    4
		view_first: 21
		view_count: 3
		sampler:    7
	}
	assert extension_view_slot('x', 102, two_d)! == 23
	if _ := extension_view_slot('x', 103, two_d) {
		assert false
	}
}

@[volery.pbr.MaterialExtension(fragment: 'shaders/extended_material.glsl')]
struct NoShadowExtension {
	value f32 @[material.Uniform: 100]
}

fn (e NoShadowExtension) enable_shadows() bool {
	return false
}

@[volery.pbr.MaterialExtension(fragment: 'shaders/extended_material.glsl')]
struct NoPrepassExtension {
	value f32 @[material.Uniform: 100]
}

fn (e NoPrepassExtension) enable_prepass() bool {
	return false
}

fn test_extension_pass_options() {
	p, s := extension_passes[TestExtension]()
	assert p && s
	p2, s2 := extension_passes[NoShadowExtension]()
	assert p2 && !s2
	p3, s3 := extension_passes[NoPrepassExtension]()
	assert !p3 && s3
}

// Shadows and prepasses see an extended material through its base, and
// follow the extension's options (T11e).
fn test_auxiliary_snapshot_includes_extended_materials() ! {
	mut a := extended_test_app()
	a.add_plugins(ExtendedMaterialPlugin[NoShadowExtension]{})
	mut world := a.world_mut()
	ids := register_auxiliary_mesh_ids(mut world)
	mut standards := asset.Assets.new[StandardMaterial]()
	standard := standards.add(StandardMaterial{
		alpha_mode: .mask
	})
	world.insert_resource(standards)
	mut extendeds := asset.Assets.new[ExtendedMaterial[StandardMaterial, TestExtension]]()
	extended := extendeds.add(ExtendedMaterial[StandardMaterial, TestExtension]{
		base: StandardMaterial{
			alpha_mode:   .mask
			alpha_cutoff: 0.25
		}
	})
	world.insert_resource(extendeds)
	mut no_shadows := asset.Assets.new[ExtendedMaterial[StandardMaterial, NoShadowExtension]]()
	no_shadow := no_shadows.add(ExtendedMaterial[StandardMaterial, NoShadowExtension]{})
	world.insert_resource(no_shadows)
	e_standard := world.spawn(mesh.Mesh3d{})
	world.insert(e_standard, MeshMaterial3d[StandardMaterial]{standard})!
	e_extended := world.spawn(mesh.Mesh3d{})
	world.insert(e_extended, MeshMaterial3d[ExtendedMaterial[StandardMaterial, TestExtension]]{extended})!
	e_no_shadow := world.spawn(mesh.Mesh3d{})
	world.insert(e_no_shadow, MeshMaterial3d[ExtendedMaterial[StandardMaterial, NoShadowExtension]]{no_shadow})!
	result := snapshot_auxiliary_meshes(world, ids)
	assert result.len == 3
	for item in result {
		if item.entity == e_extended {
			assert item.material.alpha_cutoff == 0.25
			assert item.casts_shadows && item.prepass
		} else if item.entity == e_no_shadow {
			assert !item.casts_shadows && item.prepass
		} else {
			assert item.entity == e_standard
			assert item.casts_shadows
		}
	}
}
