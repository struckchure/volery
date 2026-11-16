module sprite_render

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.material
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.shader

// Material2d uses Phase 5 Uniform/Texture/Sampler/Key field schemas and the
// same specialize(mut pbr.MaterialSpecialization) method as custom 3D materials.
// Pinned V requires both annotation fields explicitly: use fragment: '' for
// the default mesh shader or a Material2dPlugin.shader_module override.
@[attribute]
pub struct Material2d {
pub:
	fragment string
	alpha    material.AlphaMode
}

// Custom material components are typed independently of MeshMaterial3d.
// MeshMaterial2d remains the backwards-compatible ColorMaterial component.
pub struct CustomMeshMaterial2d[M] {
pub:
	handle asset.Handle[M]
}

pub struct Material2dPlugin[M] {
pub:
	// Engine-module override; empty resolves Material2d.fragment as an asset
	// path, exactly like Material.fragment. Variants must be registered.
	shader_module string
}

// build registers M's schema preparation and typed 2D component reader with
// the canonical material pipeline, resolving its generated shader module.
pub fn (p Material2dPlugin[M]) build(mut a app.App) {
	mut fragment := ''
	$for at in M.attributes {
		$if at is Material2d {
			fragment = at.fragment
		}
		if at.name == 'Material2d_fragment' {
			fragment = at.arg
		}
	}
	module_name := if p.shader_module != '' {
		p.shader_module
	} else if fragment == '' {
		'pbr::render::mesh'
	} else {
		shader.Shader.from_glsl('', fragment).module_key() or {
			panic('sprite_render: material ${M.name}: malformed shader path `${fragment}`')
		}
	}
	mut w := a.world_mut()
	component := w.register_component[CustomMeshMaterial2d[M]]()
	a.add_plugins(pbr.MaterialPlugin[M]{
		shader_module:   module_name
		prepare:         prepare_material2d[M]
		register_mesh3d: false
		mesh2d:          pbr.MaterialComponentReader{
			component: component
			asset_key: material2d_asset_key[M]
		}
	})
}

fn material2d_asset_key[M](component voidptr) string {
	c := unsafe { &CustomMeshMaterial2d[M](component) }
	return render.asset_key(c.handle.id)
}

fn prepare_material2d[M](m &M, mut ctx render.RenderContext) !pbr.PreparedMaterial {
	mut alpha := material.AlphaMode.opaque
	$for at in M.attributes {
		$if at is Material2d {
			alpha = at.alpha
		}
		if at.name == 'Material2d_alpha' {
			alpha = match at.arg.trim_left('.') {
				'mask' { .mask }
				'blend' { .blend }
				'premultiplied' { .premultiplied }
				'add' { .add }
				'multiply' { .multiply }
				'alpha_to_coverage' { .alpha_to_coverage }
				else { .opaque }
			}
		}
	}
	return pbr.prepare_material_data(m, alpha, mut ctx)
}
