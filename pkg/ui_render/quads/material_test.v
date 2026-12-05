module quads

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.math
import volery.pkg.ui

// UI material tests: registration (`UiMaterialPlugin`), extraction of a
// `MaterialNode` into a quad (Bevy's `extract_ui_material_nodes`) and batch
// breaks on material changes.

fn material_test_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(ui.UiPlugin{})
	a.add_plugins(UiExtractPlugin{})
	a.add_systems(app.post_update, ecs.system(camera.VisibilityPropagate{}).in_set(ecs.set(camera.VisibilitySystems.visibility_propagate)))
	mut w := a.world_mut()
	w.spawn(camera.Camera{
		computed: camera.ComputedCameraValues{
			target_info: camera.RenderTargetInfo{
				physical_size: math.UVec2{200, 100}
				scale_factor:  1
			}
		}
	})
	return a
}

fn test_ui_material_plugin_registers_materials() {
	mut a := app.App.new()
	a.add_plugins(UiMaterialPlugin{
		key:           'feathers::alpha_pattern'
		shader_module: 'feathers::alpha_pattern'
	})
	a.add_plugins(UiMaterialPlugin{
		key:           'feathers::color_plane_rg'
		shader_module: 'feathers::color_plane'
		defs:          ['PLANE_RG']
	})
	w := a.world_mut()
	r := w.resource_ptr[UiMaterials]()
	assert r.materials.len == 2
	m := r.get('feathers::color_plane_rg') or { panic('not registered') }
	assert m.shader_module == 'feathers::color_plane'
	assert m.defs == ['PLANE_RG']
	assert r.get('missing') == none
}

fn test_material_node_extracts_a_quad_with_key_and_params() ! {
	mut a := material_test_app()
	mut w := a.world_mut()
	e := w.spawn(ui.Node{
		width:         ui.px(80)
		height:        ui.px(40)
		border:        ui.ui_rect_all(ui.px(2))
		border_radius: ui.border_radius_all(ui.px(6))
	})
	w.insert(e, ui.BackgroundColor{color.color_black})!
	w.insert(e, MaterialNode{
		material: 'feathers::color_wheel'
		params:   [f32(120), 2, 0, 0]!
	})!
	a.update()
	nodes := w.resource_ptr[ExtractedUiNodes]().nodes
	assert nodes.len == 2
	mats := nodes.filter(it.material != '')
	assert mats.len == 1
	q := mats[0]
	assert q.material == 'feathers::color_wheel'
	assert q.params == [f32(120), 2, 0, 0]!
	assert q.z_order == z_material
	assert q.size == math.vec2(80, 40)
	assert q.border == [f32(2), 2, 2, 2]!
	assert q.radius_x == [f32(6), 6, 6, 6]!
	assert q.radius_y == [f32(6), 6, 6, 6]!
	assert q.uv_min == math.vec2(0, 0) && q.uv_max == math.vec2(1, 1)
	assert q.flags == 0 && q.image_key == ''
	// Drawn above the background, as its own batch.
	m := build_ui_mesh(nodes)
	assert m.batches.len == 2
	assert m.batches[0].material == ''
	assert m.batches[1].material == 'feathers::color_wheel'
	// The params reach the vertices (floats 28..31).
	vi := m.batches[1].index_start
	first := int(m.indices[vi]) * vertex_floats
	assert m.vertices[first + 28] == 120
	assert m.vertices[first + 29] == 2
}

fn test_material_node_requires_node_and_skips_empty_key() ! {
	mut a := material_test_app()
	mut w := a.world_mut()
	e := w.spawn(MaterialNode{})
	assert w.get[ui.Node](e) != none
	a.update()
	assert w.resource_ptr[ExtractedUiNodes]().nodes.filter(it.material != '').len == 0
}

fn test_batches_break_on_material_change() {
	mut nodes := []ExtractedUiNode{}
	keys := ['', 'a', 'a', 'b', '', '']
	for i, k in keys {
		nodes << ExtractedUiNode{
			z_order:  f32(i)
			camera:   ecs.Entity.from_bits(1)
			size:     math.vec2(10, 10)
			material: k
			params:   [f32(i), 0, 0, 0]!
		}
	}
	m := build_ui_mesh(nodes)
	assert m.batches.map(it.material) == ['', 'a', 'b', '']
	assert m.batches.map(it.index_count) == [6, 12, 6, 12]
}

// A material node with an image is batched with it, like an image node
// (Bevy's `#[texture]` material field); without one it binds nothing.
fn test_material_node_image() ! {
	mut a := material_test_app()
	mut w := a.world_mut()
	id := asset.AssetId[image.Image]{
		index: asset.AssetIndex{
			index:      3
			generation: 1
		}
	}
	e := w.spawn(ui.Node{
		width:  ui.px(60)
		height: ui.px(20)
	})
	w.insert(e, MaterialNode{
		material: 'dev_tools::frame_time_graph'
		image:    asset.Handle[image.Image]{
			id: id
		}
	})!
	a.update()
	nodes := w.resource_ptr[ExtractedUiNodes]().nodes
	mats := nodes.filter(it.material != '')
	assert mats.len == 1
	assert mats[0].image_id == id
	assert mats[0].image_key == image_key(id)
	m := build_ui_mesh(nodes)
	assert m.batches.last().image_key == image_key(id)
	assert m.batches.last().material == 'dev_tools::frame_time_graph'
}
